<?php
/**
 * Essais de PianiFY, les chansons sur tous les appareils (src/Chansons.php, api/v2/chansons.php) — base MySQL JETABLE avec setup/schema.sql.
 *   TEST_JETABLE=oui php scripts/test-chansons.php
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
if (getenv('TEST_JETABLE') !== 'oui') { fwrite(STDERR, "Refusé : TEST_JETABLE=oui exigé (base jetable seulement).\n"); exit(2); }
require_once __DIR__ . '/../src/Chansons.php';
require_once __DIR__ . '/../src/Auth.php';
$echecs = $total = 0;
function ok(bool $c, string $quoi): void { global $echecs, $total; $total++; if (!$c) $echecs++; echo $c ? "  ok    $quoi\n" : "  ÉCHEC $quoi\n"; }
$db = AppConfig::getDB(); $db->exec('DROP TABLE IF EXISTS pianify_chansons'); Chansons::assurerTable($db);
$jetons = [];
foreach (['essai_pia', 'essai_pia2'] as $u) {
    $db->prepare('DELETE FROM users WHERE username = ?')->execute([$u]);
    $db->prepare('INSERT INTO users (username, password_hash, full_name, is_admin, music_directory) VALUES (?, ?, ?, 0, ?)')->execute([$u, password_hash('x', PASSWORD_BCRYPT), 'Essai', $u]);
    $jetons[$u] = bin2hex(random_bytes(32)); (new Auth())->createSession($jetons[$u], (int)$db->lastInsertId(), '127.0.0.1', 'essai');
}
$srv = proc_open(['php', '-S', '127.0.0.1:8097', '-t', dirname(__DIR__) . '/public'], [1 => ['file', '/dev/null', 'w'], 2 => ['file', '/dev/null', 'w']], $t);
$app = function (string $q, ?string $corps = null, string $u = 'essai_pia', bool $brut = false) use ($jetons) {
    $o = ['header' => 'Authorization: Bearer ' . ($jetons[$u] ?? 'faux') . "\r\nContent-Type: application/octet-stream", 'ignore_errors' => true, 'timeout' => 20]; if ($corps !== null) $o += ['method' => 'POST', 'content' => $corps];
    for ($i = 0; $i < 50; $i++) { $r = @file_get_contents("http://127.0.0.1:8097/api/v2/chansons.php?action=$q", false, stream_context_create(['http' => $o])); if ($r !== false) return $brut ? $r : (json_decode($r, true) ?? ['brut' => $r]); usleep(100000); } return [];
};
$err = fn(array $r) => $r['error']['code'] ?? '';
$liste = fn(string $u = 'essai_pia') => $app('liste', null, $u)['data'] ?? null;
$midi = "MThd\0\0\0\6" . random_bytes(3000);
try {
    ok($liste() === ['chansons' => [], 'retirees' => []], 'au départ : rien');
    ok($err($app('liste', null, 'personne')) === 'unauthenticated' && $err($app('ajouter&id=c1234&nom=x', $midi, 'personne')) === 'unauthenticated', 'sans connexion : refusé');
    ok($app('ajouter&id=cabc1&ajout=1000&nom=' . rawurlencode("Été, l'album.mid"), $midi)['success'] === true, 'une chanson se range');
    $app('ajouter&id=cabc2&ajout=2000&pdf=1&nom=b.mxl', 'PKx');
    ok($liste()['chansons'] === [['id' => 'cabc2', 'nom' => 'b.mxl', 'pdf' => true, 'ajout' => 2000], ['id' => 'cabc1', 'nom' => "Été, l'album.mid", 'pdf' => false, 'ajout' => 1000]], 'la liste, la dernière ajoutée en premier');
    ok($app('fichier&id=cabc1', null, 'essai_pia', true) === $midi, 'le fichier revient intact');
    ok($app('ajouter&id=cabc1&nom=autre', 'autre')['success'] === true && $app('fichier&id=cabc1', null, 'essai_pia', true) === $midi, 'renvoyée : rien ne change');
    ok($liste('essai_pia2')['chansons'] === [] && $err($app('fichier&id=cabc1', null, 'essai_pia2')) === 'absente', 'une autre personne ne la voit pas');
    $app('retirer', json_encode(['id' => 'cabc1']), 'essai_pia2'); ok(count($liste()['chansons']) === 2, 'une autre personne ne peut pas la retirer');
    $app('retirer', json_encode(['id' => 'cabc1'])); ok(array_column($liste()['chansons'], 'id') === ['cabc2'] && $liste()['retirees'] === ['cabc1'] && $err($app('fichier&id=cabc1')) === 'absente', 'retirée : les autres appareils l’apprennent');
    $r = $db->query("SELECT nom, contenu FROM pianify_chansons WHERE id = 'cabc1'")->fetch(PDO::FETCH_ASSOC); ok($r === ['nom' => '', 'contenu' => null], 'et rien de la chanson ne reste');
    $app('ajouter&id=cabc1&nom=x', $midi); ok($liste()['retirees'] === ['cabc1'], 'un vieil appareil ne la ramène pas');
    ok($err($app('ajouter&id=..%2Fx&nom=x', $midi)) === 'id' && $err($app('ajouter&nom=x', $midi)) === 'id', 'identifiant inventé : refusé');
    ok($err($app('ajouter&id=cvide&nom=x', '')) === 'vide' && $err($app('ajouter&id=cgros&nom=x', str_repeat('x', Chansons::MAX_OCTETS + 1))) === 'trop_gros' && $app('ajouter&id=cjuste&nom=x', str_repeat('x', Chansons::MAX_OCTETS))['success'], 'vide ou trop grosse : refusée ; juste assez grosse : gardée');
    ok($err($app('ajouter&id=cabc9')) === 'methode' && $err($app('retirer')) === 'methode', 'changer en GET : refusé');
    for ($i = count($liste()['chansons']); $i < Chansons::MAX_PERSONNE; $i++) $db->exec("INSERT INTO pianify_chansons (user, id, nom, ajout, contenu) VALUES ('essai_pia', 'cz$i', 'x', 1, 'x')");
    ok($err($app('ajouter&id=ctrop&nom=x', $midi)) === 'pleine' && !$err($app('ajouter&id=ctrop&nom=x', $midi, 'essai_pia2')), 'l’étagère d’une personne se remplit, pas celle des autres');
} finally { proc_terminate($srv); foreach (['essai_pia', 'essai_pia2'] as $u) $db->prepare('DELETE FROM users WHERE username = ?')->execute([$u]); $db->exec('DROP TABLE IF EXISTS pianify_chansons'); }
echo "\n" . ($total - $echecs) . "/$total\n"; exit($echecs ? 1 : 0);
