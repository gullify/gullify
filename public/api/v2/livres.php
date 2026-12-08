<?php
/**
 * Gullify API v2 — Livres audio (serveur 1.26.0)
 *
 *   GET  ?action=lister                      → [livre]   (en cours d'abord)
 *   GET  ?action=en_cours&max=5              → [livre]   (commencés, pas finis)
 *   GET  ?action=detail&id=…                 → livre + {description, pistes[], chapitres[]}
 *   POST ?action=progression {id, piste, position, vitesse, termine}
 *   POST ?action=oublier {id}                → la progression effacée (« recommencer »)
 *   GET  ?action=couverture&k=…              → l'image
 *   POST ?action=scanner                     → {livres, ajoutes, retires}
 *   POST ?action=supprimer {id}              → livre LibriVox retiré (fichiers compris), livre OHdio retiré de la liste
 *
 *   GET  ?action=librivox_chercher&q=…&langue=fr|toutes&offset=0 → {livres, total, catalogue}
 *   GET  ?action=librivox_livre&id=…         → fiche + liste des sections
 *   POST ?action=librivox_telecharger {id}   → état du téléchargement
 *   GET  ?action=librivox_etat&id=…          → état (ou null)
 *   GET  ?action=librivox_travaux            → [état]
 *   POST ?action=librivox_annuler {id}
 *
 *   GET  ?action=ohdio_chercher&q=…&offset=0&max=40 → {livres, total, disponible}   (Radio-Canada OHdio, 1.27.0)
 *   GET  ?action=ohdio_livre&id=…            → fiche + parties (titre, duree) + livre_id
 *   POST ?action=ohdio_ajouter {id}          → {livre_id}   (écoute en ligne seulement)
 *
 * Un livre : {id, titre, auteur, lecteur, langue, duree, nb_chapitres, nb_pistes,
 *   source, source_id, couverture (relative au serveur), progression|null}.
 * Une piste se lit par stream.php?path=<chemin> comme un titre ; une piste OHdio porte
 * `url` (HLS) et `url_web` (AAC entier, ou HLS) dans `detail`.
 */
declare(strict_types=1);

require_once __DIR__ . '/_v2.php';
require_once __DIR__ . '/../../../src/Livres.php';
require_once __DIR__ . '/../../../src/Librivox.php';
require_once __DIR__ . '/../../../src/Ohdio.php';

// La pochette s'affiche aussi là où l'on ne choisit pas les en-têtes (Android
// Auto, notification) : le jeton peut venir dans l'adresse, comme pour stream.php.
if (($_GET['action'] ?? '') === 'couverture' && !empty($_GET['token']) && v2_bearer() === null) {
    $_SERVER['HTTP_AUTHORIZATION'] = 'Bearer ' . (string) $_GET['token'];
}
$ctx    = v2_auth();
$user   = (string) $ctx['user']['username'];
$action = $_GET['action'] ?? $_POST['action'] ?? 'lister';
$body   = v2_body();

if (getenv('LIBRIVOX_API') && getenv('TEST_JETABLE') === 'oui') Librivox::$api = getenv('LIBRIVOX_API');
if (getenv('OHDIO_SITE') && getenv('TEST_JETABLE') === 'oui') {
    Ohdio::$site = getenv('OHDIO_SITE');
    Ohdio::$validation = getenv('OHDIO_SITE') . '/validation';
}

function livre_id(array $body): int
{
    $id = (int) ($body['id'] ?? $_GET['id'] ?? 0);
    if ($id <= 0) v2_fail('invalid_request', 'Livre manquant');
    return $id;
}

/** Marque les résultats LibriVox déjà dans la bibliothèque, ou en téléchargement. */
function livres_marquer(array $livres, string $user): array
{
    $q = AppConfig::getDB()->prepare("SELECT source_id, id FROM livres WHERE user = ? AND source = 'librivox'");
    $q->execute([$user]);
    $miens = $q->fetchAll(PDO::FETCH_KEY_PAIR);
    $travaux = [];
    foreach (Librivox::travaux($user) as $t) $travaux[(int) $t['id']] = $t['etat'];
    foreach ($livres as &$l) {
        $l['livre_id'] = isset($miens[(string) $l['id']]) ? (int) $miens[(string) $l['id']] : null;
        $l['telechargement'] = $travaux[$l['id']] ?? null;
    }
    return $livres;
}

try {
    Livres::assurerTables();
    switch ($action) {
        case 'lister':
            v2_ok(Livres::lister($user));

        case 'en_cours':
            v2_ok(Livres::enCours($user, max(1, min(20, (int) ($_GET['max'] ?? 5)))));

        case 'detail': {
            $livre = Livres::detail($user, livre_id($body));
            if ($livre === null) v2_fail('not_found', 'Livre introuvable', 404);
            v2_ok($livre);
        }

        case 'progression': {
            $ok = Livres::sauverProgression(
                $user,
                livre_id($body),
                (int) ($body['piste'] ?? 0),
                (float) ($body['position'] ?? 0),
                (float) ($body['vitesse'] ?? 1),
                !empty($body['termine'])
            );
            if (!$ok) v2_fail('not_found', 'Livre introuvable', 404);
            v2_ok(['ok' => true]);
        }

        case 'oublier':
            Livres::oublierProgression($user, livre_id($body));
            v2_ok(['ok' => true]);

        case 'couverture': {
            $f = Livres::fichierCouverture($user, (string) ($_GET['k'] ?? ''));
            if ($f === null) { http_response_code(404); exit; }
            [$chemin, $type, $storage] = $f;
            $donnees = $storage === null ? @file_get_contents($chemin) : $storage->readFile($chemin);
            if ($donnees === false || $donnees === '') { http_response_code(404); exit; }
            header_remove('Content-Type');
            header('Content-Type: ' . $type);
            header('Cache-Control: private, max-age=604800');
            header('Content-Length: ' . strlen($donnees));
            echo $donnees;
            exit;
        }

        case 'scanner':
            set_time_limit(600);
            v2_ok(Livres::scanner($user));

        case 'supprimer':
            if (!Livres::supprimerTelecharge($user, livre_id($body))) {
                v2_fail('not_found', 'Seuls les livres de LibriVox et d’OHdio se retirent d’ici', 404);
            }
            v2_ok(['ok' => true]);

        case 'librivox_chercher': {
            $langue = ($_GET['langue'] ?? 'fr') === 'toutes' ? 'toutes' : 'fr';
            $r = Librivox::chercher((string) ($_GET['q'] ?? ''), $langue, max(0, (int) ($_GET['offset'] ?? 0)));
            $r['livres'] = livres_marquer($r['livres'], $user);
            v2_ok($r);
        }

        case 'librivox_livre': {
            $fiche = Librivox::livre(livre_id($body));
            if ($fiche === null) v2_fail('not_found', 'Livre introuvable sur LibriVox', 404);
            // Les adresses des sections restent au serveur : l'app n'en a pas besoin.
            $fiche['liste'] = array_map(fn($s) => ['rang' => $s['rang'], 'titre' => $s['titre'], 'duree' => $s['duree']], $fiche['liste']);
            v2_ok(livres_marquer([$fiche], $user)[0]);
        }

        case 'librivox_telecharger':
            v2_ok(Librivox::telecharger($user, livre_id($body)));

        case 'librivox_etat':
            v2_ok(Librivox::etat($user, livre_id($body)));

        case 'librivox_travaux':
            v2_ok(Librivox::travaux($user));

        case 'librivox_annuler':
            Librivox::annuler($user, livre_id($body));
            v2_ok(['ok' => true]);

        case 'ohdio_chercher': {
            $r = Ohdio::chercher((string) ($_GET['q'] ?? ''), max(0, (int) ($_GET['offset'] ?? 0)), (int) ($_GET['max'] ?? 40));
            $q = AppConfig::getDB()->prepare("SELECT source_id, id FROM livres WHERE user = ? AND source = 'ohdio'");
            $q->execute([$user]);
            $miens = $q->fetchAll(PDO::FETCH_KEY_PAIR);
            foreach ($r['livres'] as &$l) $l['livre_id'] = isset($miens[(string) $l['id']]) ? (int) $miens[(string) $l['id']] : null;
            unset($l);
            v2_ok($r);
        }

        case 'ohdio_livre': {
            $id = livre_id($body);
            $fiche = Ohdio::livre($id);
            if ($fiche === null) v2_fail('not_found', 'Livre introuvable sur OHdio', 404);
            // Les identifiants de média restent au serveur : l'app passe par « ajouter ».
            $fiche['parties'] = array_map(fn($p) => ['rang' => $p['rang'], 'titre' => $p['titre'], 'duree' => $p['duree']], $fiche['parties']);
            $fiche['livre_id'] = Ohdio::livreId($user, $id);
            v2_ok($fiche);
        }

        case 'ohdio_ajouter': {
            $id = Ohdio::ajouter($user, livre_id($body));
            if ($id === null) v2_fail('not_found', 'Livre introuvable sur OHdio', 404);
            v2_ok(['livre_id' => $id]);
        }

        default:
            v2_fail('invalid_request', 'Action inconnue');
    }
} catch (Throwable $e) {
    error_log('livres.php : ' . $e->getMessage());
    v2_fail('server_error', $e instanceof RuntimeException ? $e->getMessage() : 'Erreur serveur', 500);
}
