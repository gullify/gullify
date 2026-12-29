<?php
/**
 * Gullify API v2 — PianiFY, les chansons d'une personne sur tous ses appareils (src/Chansons.php)
 *
 *   GET  ?action=liste                                   → { chansons: [{id, nom, pdf, ajout}], retirees: [id] }
 *   POST ?action=ajouter&id=…&nom=…&pdf=0|1&ajout=<ms>   (le fichier tel quel dans le corps) → null ; erreurs : id, vide, trop_gros, pleine
 *   GET  ?action=fichier&id=…                            → le fichier d'origine (sans enveloppe)
 *   POST ?action=retirer {id}                            → null
 */
declare(strict_types=1);

require_once __DIR__ . '/_v2.php';
require_once __DIR__ . '/../../../src/Chansons.php';

$user   = (string)v2_auth()['user']['username'];
$db     = AppConfig::getDB();
Chansons::assurerTable($db);
$action = (string)($_GET['action'] ?? '');
if (in_array($action, ['ajouter', 'retirer'], true) && $_SERVER['REQUEST_METHOD'] !== 'POST') v2_fail('methode', 'POST attendu', 405);

switch ($action) {
    case 'liste':
        v2_ok(Chansons::liste($db, $user));

    case 'ajouter':
        $corps = (string)stream_get_contents(fopen('php://input', 'rb'), Chansons::MAX_OCTETS + 1);
        $r = Chansons::ajouter($db, $user, (string)($_GET['id'] ?? ''), (string)($_GET['nom'] ?? ''), !empty($_GET['pdf']), (int)($_GET['ajout'] ?? 0), $corps);
        if ($r) v2_fail(...$r);
        v2_ok();

    case 'fichier':
        $c = Chansons::fichier($db, $user, (string)($_GET['id'] ?? ''));
        if ($c === null) v2_fail('absente', 'Cette chanson n’est plus là.', 404);
        header('Content-Type: application/octet-stream');
        header('X-Content-Type-Options: nosniff');
        header('Content-Length: ' . strlen($c));
        header('Cache-Control: no-store');
        echo $c;
        exit;

    case 'retirer':
        Chansons::retirer($db, $user, (string)(v2_body()['id'] ?? ''));
        v2_ok();
}
v2_fail('action', 'Action inconnue');
