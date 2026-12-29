<?php
/**
 * Gullify API v2 — DrumiFY, les notes de batterie (src/Batterie.php)
 *
 *   GET  ?action=liste                    → { moteur: bool, chansons: [{id, titre, artiste, duree, image, chemin, etat, reste, notes}] }
 *        etat : file | calcul | prete | vide (pas de batterie) | echec ; reste : secondes avant la fin, à peu près
 *   POST ?action=demander {id}            → la même liste ; erreurs : introuvable, sans_moteur, trop_longue, pleine
 *   GET  ?action=partie&id=N              → { bpm, duree, temps: [s…], notes: [[s, élément, main, force]…] }
 *   GET  ?action=son&id=N&piste=sans|batteur  → le mp3 (sans enveloppe)
 */
declare(strict_types=1);

require_once __DIR__ . '/_v2.php';
require_once __DIR__ . '/../../../src/Batterie.php';

$user   = (string)v2_auth()['user']['username'];
$db     = AppConfig::getDB();
Batterie::assurerTable($db);
$action = (string)($_GET['action'] ?? '');
$id     = (int)($_GET['id'] ?? 0);
$liste  = fn() => ['moteur' => Batterie::moteur(), 'chansons' => Batterie::liste($db, $user)];

switch ($action) {
    case 'liste':
        v2_ok($liste());

    case 'demander':
        if ($_SERVER['REQUEST_METHOD'] !== 'POST') v2_fail('methode', 'POST attendu', 405);
        $refus = Batterie::demander($db, $user, (int)(v2_body()['id'] ?? 0));
        if ($refus) v2_fail(...$refus);
        v2_ok($liste());

    case 'partie':
        $f = Batterie::resultat($db, $user, $id, 'partie');
        if (!$f) v2_fail('pas_prete', 'Les notes de cette chanson ne sont pas prêtes.', 404);
        v2_ok(json_decode((string)file_get_contents($f), true));

    case 'son':
        $f = Batterie::resultat($db, $user, $id, in_array($_GET['piste'] ?? '', ['sans', 'batteur'], true) ? $_GET['piste'] : '');
        if (!$f) v2_fail('pas_prete', 'Ce son n’existe pas.', 404);
        header('Content-Type: audio/mpeg');
        header('Content-Length: ' . filesize($f));
        header('Cache-Control: private, max-age=86400');
        readfile($f);
        exit;
}
v2_fail('action', 'Action inconnue');
