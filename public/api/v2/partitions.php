<?php
/**
 * Gullify API v2 — PianiFY, les partitions en PDF (src/Partitions.php)
 *
 *   GET  ?action=liste                  → { moteur: bool, partitions: [{cle, nom, etat, morceaux, mot}] }
 *        etat : file | calcul | prete | echec ; mot (échec) : illisible | long | coupe | copie | panne
 *   POST ?action=demander&nom=…  (le PDF tel quel dans le corps)  → { cle } ; erreurs : sans_moteur, pas_pdf, trop_gros, pleine
 *   GET  ?action=mxl&cle=…&n=1          → le morceau n, en MusicXML compressé (sans enveloppe)
 *   POST ?action=retirer {cle}          → la liste
 */
declare(strict_types=1);

require_once __DIR__ . '/_v2.php';
require_once __DIR__ . '/../../../src/Partitions.php';

$user   = (string)v2_auth()['user']['username'];
$db     = AppConfig::getDB();
Partitions::assurerTable($db);
$action = (string)($_GET['action'] ?? '');
$liste  = fn() => ['moteur' => Partitions::moteur(), 'partitions' => Partitions::liste($db, $user)];
if (in_array($action, ['demander', 'retirer'], true) && $_SERVER['REQUEST_METHOD'] !== 'POST') v2_fail('methode', 'POST attendu', 405);

switch ($action) {
    case 'liste':
        v2_ok($liste());

    case 'demander':
        if ((int)($_SERVER['CONTENT_LENGTH'] ?? 0) > Partitions::MAX_OCTETS) v2_fail('trop_gros', 'Ce PDF est trop gros (20 Mo au plus).', 413);
        $r = Partitions::demander($db, $user, (string)($_GET['nom'] ?? ''), 'php://input');
        if (is_array($r)) v2_fail(...$r);
        v2_ok(['cle' => $r]);

    case 'mxl':
        $f = Partitions::resultat($db, $user, (string)($_GET['cle'] ?? ''), (int)($_GET['n'] ?? 1));
        if (!$f) v2_fail('pas_prete', 'Cette partition n’est pas prête.', 404);
        header('Content-Type: application/vnd.recordare.musicxml');
        header('Content-Length: ' . filesize($f));
        header('Cache-Control: no-store');
        readfile($f);
        exit;

    case 'retirer':
        Partitions::retirer($db, $user, (string)(v2_body()['cle'] ?? ''));
        v2_ok($liste());
}
v2_fail('action', 'Action inconnue');
