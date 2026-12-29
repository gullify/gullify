<?php
/**
 * Essais de PianiFY (src/Partitions.php, api/v2/partitions.php, partitions-file.php) — base MySQL JETABLE avec
 * setup/schema.sql, et un dossier de données jetable (DATA_PATH). Sans conversion : le service est imité.
 *   TEST_JETABLE=oui php scripts/test-partitions.php
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
if (getenv('TEST_JETABLE') !== 'oui') { fwrite(STDERR, "Refusé : TEST_JETABLE=oui exigé (base jetable seulement).\n"); exit(2); }
require_once __DIR__ . '/../src/Partitions.php';
require_once __DIR__ . '/../src/Auth.php';
$echecs = $total = 0;
function ok(bool $c, string $quoi): void { global $echecs, $total; $total++; if (!$c) $echecs++; echo $c ? "  ok    $quoi\n" : "  ÉCHEC $quoi\n"; }
$db = AppConfig::getDB(); $db->exec('DROP TABLE IF EXISTS partitions_pdf'); Partitions::assurerTable($db);
$jetons = [];
foreach (['essai_pia', 'essai_pia2'] as $u) {
    $db->prepare('DELETE FROM users WHERE username = ?')->execute([$u]);
    $db->prepare('INSERT INTO users (username, password_hash, full_name, is_admin, music_directory) VALUES (?, ?, ?, 0, ?)')->execute([$u, password_hash('x', PASSWORD_BCRYPT), 'Essai', $u]);
    $jetons[$u] = bin2hex(random_bytes(32)); (new Auth())->createSession($jetons[$u], (int)$db->lastInsertId(), '127.0.0.1', 'essai');
}
$srv = proc_open(['php', '-S', '127.0.0.1:8097', '-t', dirname(__DIR__) . '/public'], [1 => ['file', '/dev/null', 'w'], 2 => ['file', '/dev/null', 'w']], $t);
$app = function (string $q, ?string $corps = null, string $u = 'essai_pia', bool $brut = false) use ($jetons) {
    $o = ['header' => 'Authorization: Bearer ' . ($jetons[$u] ?? 'faux') . "\r\nContent-Type: application/pdf", 'ignore_errors' => true, 'timeout' => 20]; if ($corps !== null) $o += ['method' => 'POST', 'content' => $corps];
    for ($i = 0; $i < 50; $i++) { $r = @file_get_contents("http://127.0.0.1:8097/api/v2/partitions.php?action=$q", false, stream_context_create(['http' => $o])); if ($r !== false) return $brut ? $r : (json_decode($r, true) ?? ['brut' => $r]); usleep(100000); } return [];
};
$cli = fn(string ...$x) => trim((string)shell_exec('php ' . escapeshellarg(__DIR__ . '/partitions-file.php') . ' ' . implode(' ', array_map('escapeshellarg', $x))));
$err = fn(array $r) => $r['error']['code'] ?? '';
$etat = fn(string $cle) => array_column($app('liste')['data']['partitions'] ?? [], 'etat', 'cle')[$cle] ?? null;
$pdf = "%PDF-1.4\nessai"; $depot = sys_get_temp_dir() . '/depot-partitions'; @mkdir($depot);
$deposer = function (array $l) use ($depot) { array_map('unlink', glob("$depot/*")); foreach ($l as $n => $c) file_put_contents("$depot/$n", $c); };
try {
    @unlink(Partitions::dir() . '/moteur');
    ok(($app('liste')['data'] ?? null) === ['moteur' => false, 'partitions' => []], 'sans service : pas de moteur');
    ok($err($app('demander&nom=x', $pdf)) === 'sans_moteur', 'et aucun PDF accepté');
    ok($err($app('liste', null, 'personne')) === 'unauthenticated' && $err($app('demander', $pdf, 'personne')) === 'unauthenticated', 'sans connexion : refusé');
    ok($cli('attendre', '0') === '' && $app('liste')['data']['moteur'] === true, 'le service donne signe de vie');
    ok($err($app('demander&nom=x', 'GIF89a')) === 'pas_pdf' && $err($app('demander&nom=x', '')) === 'pas_pdf', 'pas un PDF : refusé');
    ok($err($app('demander&nom=x', $pdf . str_repeat('x', Partitions::MAX_OCTETS))) === 'trop_gros', 'trop gros : refusé');
    ok($err($app('demander')) === 'methode', 'demander en GET : refusé');
    ok(glob(Partitions::dir() . '/*', GLOB_ONLYDIR) === [], 'un refus ne laisse rien sur le disque');
    $a = $app('demander&nom=' . rawurlencode("Été, l'album.pdf"), $pdf)['data']['cle'] ?? ''; $b = $app('demander&nom=b.pdf', $pdf)['data']['cle'] ?? '';
    $l = $app('liste')['data']['partitions']; ok(count($l) === 2 && $l[0] === ['morceaux' => 0, 'cle' => $a, 'nom' => "Été, l'album.pdf", 'etat' => 'file', 'mot' => null], 'deux demandes, dans l’ordre, le nom gardé');
    ok($app('liste', null, 'essai_pia2')['data']['partitions'] === [], 'une autre personne ne les voit pas');
    [$cle, $f] = explode("\t", $cli('attendre', '0')); ok($cle === $a && file_get_contents($f) === $pdf && $etat($a) === 'calcul' && $etat($b) === 'file', 'le service reçoit la première, intacte');
    ok($err($app("mxl&cle=$a&n=1")) === 'pas_prete', 'pas encore prête');
    $deposer(['p.mvt10.mxl' => 'PKdix', 'p.mvt2.mxl' => 'PKdeux', 'p.omr' => 'PK', 'faux.mxl' => 'non']); ok($cli('finir', $a, $depot) === 'prete' && $etat($a) === 'prete' && !is_file($f), 'finie, et le PDF est effacé');
    ok($app('liste')['data']['partitions'][0]['morceaux'] === 2 && $app("mxl&cle=$a&n=1", null, 'essai_pia', true) === 'PKdeux' && $app("mxl&cle=$a&n=2", null, 'essai_pia', true) === 'PKdix', 'deux morceaux, dans l’ordre');
    ok($err($app("mxl&cle=$a&n=3")) === 'pas_prete' && $err($app("mxl&cle=$a&n=1", null, 'essai_pia2')) === 'pas_prete' && $err($app('mxl&n=1&cle=..%2F..%2Fx')) === 'pas_prete', 'autre morceau, autre personne, clé inventée : refusé');
    $app('retirer', json_encode(['cle' => $a]), 'essai_pia2'); ok($etat($a) === 'prete', 'une autre personne ne peut pas la retirer');
    $app('retirer', json_encode(['cle' => $a])); ok($etat($a) === null && !is_dir(Partitions::dossier($a)), 'retirée : plus rien sur le disque');
    $cli('attendre', '0'); ok(str_starts_with($cli('attendre', '0'), $b), 'service coupé : la partition est reprise'); $cli('attendre', '0'); ok($etat($b) === 'echec', 'coupé deux fois : échec');
    $c = $app('demander&nom=c.pdf', $pdf)['data']['cle']; $cli('attendre', '0'); $deposer(['p.omr' => 'x']); ok($cli('finir', $c, $depot) === 'echec' && $app('liste')['data']['partitions'][1]['mot'] === 'illisible', 'aucune musique : échec, et on dit pourquoi');
    $c = $app('demander&nom=c.pdf', $pdf)['data']['cle']; $cli('attendre', '0'); $app('retirer', json_encode(['cle' => $c])); $deposer(['p.mxl' => 'PK']); ok($cli('finir', $c, $depot) === 'retiree' && !is_dir(Partitions::dossier($c)), 'retirée pendant la conversion : rien ne reste');
    for ($i = 0; $i < Partitions::MAX_PERSONNE; $i++) $app('demander&nom=x', $pdf); ok($err($app('demander&nom=x', $pdf)) === 'pleine' && !$err($app('demander&nom=x', $pdf, 'essai_pia2')), 'la file d’une personne se remplit, pas celle des autres');
    $db->exec("UPDATE partitions_pdf SET demande_le = NOW() - INTERVAL 40 DAY WHERE cle = '$b'"); $db->exec("DELETE FROM partitions_pdf WHERE user = 'essai_pia2'"); foreach (glob(Partitions::dir() . '/*', GLOB_ONLYDIR) as $d) touch($d, time() - 7200);
    $cli('attendre', '0'); ok($etat($b) === null && count(glob(Partitions::dir() . '/*', GLOB_ONLYDIR)) === Partitions::MAX_PERSONNE, 'les oubliées et les dossiers sans demande partent, le reste non');
} finally { proc_terminate($srv); foreach (['essai_pia', 'essai_pia2'] as $u) $db->prepare('DELETE FROM users WHERE username = ?')->execute([$u]); }
echo "\n" . ($total - $echecs) . "/$total\n"; exit($echecs ? 1 : 0);
