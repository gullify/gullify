#!/usr/bin/env php
<?php
/**
 * Télécharge un livre LibriVox dans « Livres audio » de la personne (serveur 1.26.0).
 * Lancé en arrière-plan par Librivox::telecharger ; l'état est dans
 * DATA/cache/librivox/travaux/<md5(user)>-<id>.json (lu par l'app).
 *
 *   php scripts/livre-librivox.php <user> <id_librivox>
 *
 * Les sections déjà là (relance après une coupure) ne sont pas retéléchargées.
 * Annulé : si le dossier a été créé par ce téléchargement, il est retiré.
 */

declare(strict_types=1);

if (PHP_SAPI !== 'cli') exit("CLI seulement\n");

require_once __DIR__ . '/../src/AppConfig.php';
require_once __DIR__ . '/../src/Storage/StorageFactory.php';
require_once __DIR__ . '/../src/Livres.php';
require_once __DIR__ . '/../src/Librivox.php';

setlocale(LC_ALL, 'C.UTF-8');
if (getenv('LIBRIVOX_API')) Librivox::$api = getenv('LIBRIVOX_API');

$user = (string)($argv[1] ?? '');
$id = (int)($argv[2] ?? 0);
if ($user === '' || $id <= 0) exit("Usage : livre-librivox.php <user> <id>\n");

$etat = Librivox::etat($user, $id) ?? ['id' => $id, 'debut' => time()];
$maj = function (array $changes) use (&$etat, $user, $id): void {
    $etat = array_merge($etat, $changes);
    Librivox::ecrireEtat($user, $id, $etat);
};
$annule = function () use ($user, $id): bool {
    return (Librivox::etat($user, $id)['etat'] ?? '') === 'annule';
};

/** Un fichier HTTP vers un fichier local ; trois essais. */
function telechargerVers(string $url, string $dest): bool
{
    for ($essai = 1; $essai <= 3; $essai++) {
        $fp = fopen($dest, 'wb');
        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_FILE => $fp, CURLOPT_FOLLOWLOCATION => true, CURLOPT_MAXREDIRS => 8,
            CURLOPT_CONNECTTIMEOUT => 20, CURLOPT_TIMEOUT => 1800, CURLOPT_FAILONERROR => true,
            CURLOPT_USERAGENT => 'GulliFY (lecteur de musique auto-hébergé)',
        ]);
        $ok = curl_exec($ch);
        fclose($fp);
        if ($ok && filesize($dest) > 0) return true;
        sleep(3 * $essai);
    }
    @unlink($dest);
    return false;
}

$creeParMoi = false;
$dossier = null;
$storage = null;
try {
    if ($annule()) throw new RuntimeException('annule');
    $fiche = Librivox::livre($id);
    if ($fiche === null || !$fiche['liste']) throw new RuntimeException('Livre introuvable sur LibriVox');
    $maj(['titre' => $fiche['titre'], 'auteur' => $fiche['auteur'], 'couverture' => $fiche['couverture'],
          'total' => count($fiche['liste']), 'etat' => 'en_cours']);

    $storage = StorageFactory::forUser($user);
    $racine = rtrim($storage->getMusicRoot(), '/');
    if ($storage->getType() === 'local') $racine = realpath($racine) ?: $racine;
    $dossier = $racine . '/' . Livres::DOSSIER . '/' . Librivox::nomDossier($fiche);
    $creeParMoi = !$storage->isDir($dossier);
    if (!$storage->makeDir($dossier)) throw new RuntimeException("Impossible de créer « $dossier »");

    $tmpDir = Librivox::dossier() . '/tmp';
    @mkdir($tmpDir, 0775, true);
    $tmp = $tmpDir . '/' . md5($user . $id) . '.part';
    $largeur = max(2, strlen((string)count($fiche['liste'])));

    $titres = [];
    foreach ($fiche['liste'] as $i => $s) {
        if ($annule()) throw new RuntimeException('annule');
        $nom = sprintf('%0' . $largeur . 'd', $i + 1) . ' - ' . Librivox::nomFichier($s['titre'], 100) . '.mp3';
        $titres[] = $s['titre'];
        $dest = $dossier . '/' . $nom;
        if (!($storage->isFile($dest) && ($storage->stat($dest)['size'] ?? 0) > 0)) {
            if (!telechargerVers($s['url'], $tmp)) throw new RuntimeException("Section " . ($i + 1) . " introuvable");
            if (!$storage->writeFile($dest, $tmp)) throw new RuntimeException("Écriture impossible : $nom");
            @unlink($tmp);
        }
        $maj(['fait' => $i + 1]);
    }

    if ($fiche['couverture'] && !$storage->isFile($dossier . '/cover.jpg')) {
        if (telechargerVers($fiche['couverture'], $tmp)) $storage->writeFile($dossier . '/cover.jpg', $tmp);
        @unlink($tmp);
    }

    $json = [
        'titre' => $fiche['titre'], 'auteur' => $fiche['auteur'], 'lecteurs' => $fiche['lecteurs'],
        'description' => $fiche['description'], 'langue' => $fiche['langue'], 'annee' => $fiche['annee'],
        'source' => 'librivox', 'source_id' => (string)$id, 'url' => $fiche['url'], 'pistes' => $titres,
    ];
    file_put_contents($tmp, json_encode($json, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT));
    $storage->writeFile($dossier . '/livre.json', $tmp);
    @unlink($tmp);

    Livres::scanner($user);
    $q = AppConfig::getDB()->prepare("SELECT id FROM livres WHERE user = ? AND source = 'librivox' AND source_id = ? LIMIT 1");
    $q->execute([$user, (string)$id]);
    $livreId = $q->fetchColumn();
    $maj(['etat' => 'fini', 'livre_id' => $livreId === false ? null : (int)$livreId, 'fin' => time()]);
    echo date('c') . " LibriVox $id ({$fiche['titre']}) pour $user : fini\n";
} catch (Throwable $e) {
    if ($e->getMessage() === 'annule') {
        if ($creeParMoi && $storage && $dossier) {
            foreach ($storage->listDir($dossier) as $item) {
                if (!$item['is_dir']) $storage->deleteFile($dossier . '/' . $item['name']);
            }
            $storage->deleteDir($dossier);
        }
        @unlink(Librivox::fichierTravail($user, $id));
        echo date('c') . " LibriVox $id pour $user : annulé\n";
    } else {
        $maj(['etat' => 'erreur', 'erreur' => $e->getMessage()]);
        echo date('c') . " LibriVox $id pour $user : " . $e->getMessage() . "\n";
    }
    if (isset($tmp)) @unlink($tmp);
}
