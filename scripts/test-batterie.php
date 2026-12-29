<?php
/**
 * Essais de DrumiFY (src/Batterie.php, api/v2/batterie.php, batterie-file.php) — base MySQL JETABLE avec
 * setup/schema.sql, et un dossier de données jetable (DATA_PATH). Sans calcul : le service est imité.
 *   TEST_JETABLE=oui php scripts/test-batterie.php
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
if (getenv('TEST_JETABLE') !== 'oui') { fwrite(STDERR, "Refusé : TEST_JETABLE=oui exigé (base jetable seulement).\n"); exit(2); }
require_once __DIR__ . '/../src/Batterie.php';
require_once __DIR__ . '/../src/Auth.php';
$echecs = $total = 0;
function ok(bool $c, string $quoi): void { global $echecs, $total; $total++; if (!$c) $echecs++; echo $c ? "  ok    $quoi\n" : "  ÉCHEC $quoi\n"; }
$db = AppConfig::getDB(); $db->exec('DROP TABLE IF EXISTS batterie_notes'); Batterie::assurerTable($db);
$racine = rtrim((string)AppConfig::get('music.base_path', '/music'), '/');
$jetons = $ids = [];
foreach (['essai_bat', 'essai_bat2'] as $u) {
    foreach (['artists WHERE user', 'users WHERE username'] as $w) $db->prepare("DELETE FROM $w = ?")->execute([$u]);
    $db->prepare('INSERT INTO users (username, password_hash, full_name, is_admin, music_directory) VALUES (?, ?, ?, 0, ?)')->execute([$u, password_hash('x', PASSWORD_BCRYPT), 'Essai', $u === 'essai_bat' ? $u : 'autre']);
    $jetons[$u] = bin2hex(random_bytes(32)); (new Auth())->createSession($jetons[$u], (int)$db->lastInsertId(), '127.0.0.1', 'essai');
}
$base = StorageFactory::forUser('essai_bat')->getPathBase(); @mkdir("$base/Été, l'album", 0777, true);
$db->prepare('INSERT INTO artists (name, user) VALUES (?, ?)')->execute(['Les Essais', 'essai_bat']); $a = (int)$db->lastInsertId();
$db->prepare('INSERT INTO albums (artist_id, name) VALUES (?, ?)')->execute([$a, 'Album']); $al = (int)$db->lastInsertId();
foreach (['Une' => 100, 'Deux' => 200, 'Trois' => 60, 'Longue' => 5000, 'Absente' => 90] as $n => $d) { $c = "Été, l'album/$n.mp3"; if ($n !== 'Absente') file_put_contents("$base/$c", $n); $db->prepare('INSERT INTO songs (album_id, title, duration, file_path) VALUES (?, ?, ?, ?)')->execute([$al, $n, $d, $c]); $ids[$n] = (int)$db->lastInsertId(); }
$srv = proc_open(['php', '-S', '127.0.0.1:8098', '-t', dirname(__DIR__) . '/public'], [1 => ['file', '/dev/null', 'w'], 2 => ['file', '/dev/null', 'w']], $t);
$app = function (string $q, ?array $corps = null, string $u = 'essai_bat', bool $brut = false) use ($jetons) {
    $o = ['header' => 'Authorization: Bearer ' . ($jetons[$u] ?? 'faux') . "\r\nContent-Type: application/json", 'ignore_errors' => true, 'timeout' => 10]; if ($corps !== null) $o += ['method' => 'POST', 'content' => json_encode($corps)];
    for ($i = 0; $i < 50; $i++) { $r = @file_get_contents("http://127.0.0.1:8098/api/v2/batterie.php?action=$q", false, stream_context_create(['http' => $o])); if ($r !== false) return $brut ? $r : (json_decode($r, true) ?? ['brut' => $r]); usleep(100000); } return [];
};
$cli = fn(string ...$x) => trim((string)shell_exec('php ' . escapeshellarg(__DIR__ . '/batterie-file.php') . ' ' . implode(' ', array_map('escapeshellarg', $x))));
$etat = fn(string $n) => array_column($app('liste')['data']['chansons'] ?? [], 'etat', 'titre')[$n] ?? null;
$depot = sys_get_temp_dir() . '/depot-essai'; @mkdir($depot); $deposer = function (int $n, bool $sons = true) use ($depot) { array_map('unlink', glob("$depot/*")); file_put_contents("$depot/partie.json", json_encode(['bpm' => 120, 'duree' => 100, 'temps' => [0, .5], 'notes' => array_fill(0, $n, [1, 'caisse', 'g', .8])])); if ($sons) foreach (['sans', 'batteur'] as $x) file_put_contents("$depot/$x.mp3", "son $x"); };
try {
    @unlink(Batterie::dir() . '/moteur');
    ok(($app('liste')['data'] ?? null) === ['moteur' => false, 'chansons' => []], 'sans service : pas de moteur');
    ok(($app('demander', ['id' => $ids['Une']])['error']['code'] ?? '') === 'sans_moteur', 'et aucune demande acceptée');
    ok(($app('liste', null, 'personne')['error']['code'] ?? '') === 'unauthenticated', 'sans connexion : refusé');
    ok($cli('attendre', '0') === '' && $app('liste')['data']['moteur'] === true, 'le service donne signe de vie');
    $app('demander', ['id' => $ids['Une']]); $app('demander', ['id' => $ids['Une']]); $r = $app('demander', ['id' => $ids['Deux']]);
    ok(count($r['data']['chansons']) === 2 && $r['data']['chansons'][0]['reste'] === 160 && $r['data']['chansons'][1]['reste'] === 470, 'deux demandes, pas de doublon, le temps s’additionne');
    ok($r['data']['chansons'][0]['chemin'] === "Été, l'album/Une.mp3" && $r['data']['chansons'][0]['artiste'] === 'Les Essais', 'titre, artiste et chemin');
    foreach (['Longue' => 'trop_longue', 'Absente' => 'introuvable'] as $n => $c) ok(($app('demander', ['id' => $ids[$n]])['error']['code'] ?? '') === $c, "$n : $c");
    ok(($app('demander', ['id' => $ids['Une']], 'essai_bat2')['error']['code'] ?? '') === 'introuvable' && $app('liste', null, 'essai_bat2')['data']['chansons'] === [], 'la chanson d’un autre : ni demandée, ni listée');
    ok(($app('demander')['error']['code'] ?? '') === 'methode', 'demander en GET : refusé');
    [$cle, $f] = explode("\t", $cli('attendre', '0')); ok($f === realpath("$base/Été, l'album/Une.mp3") && $etat('Une') === 'calcul' && $etat('Deux') === 'file', 'le service reçoit la première');
    ok(($app('partie&id=' . $ids['Une'])['error']['code'] ?? '') === 'pas_prete', 'pas encore de notes');
    $deposer(50); ok($cli('finir', $cle, $depot) === 'prete' && $etat('Une') === 'prete', 'finie');
    ok(count($app('partie&id=' . $ids['Une'])['data']['notes'] ?? []) === 50, 'les notes arrivent'); ok($app('son&piste=sans&id=' . $ids['Une'], null, 'essai_bat', true) === 'son sans' && $app('son&piste=batteur&id=' . $ids['Une'], null, 'essai_bat', true) === 'son batteur', 'et les deux sons');
    ok(($app('son&piste=../../x&id=' . $ids['Une'])['error']['code'] ?? '') === 'pas_prete' && ($app('partie&id=' . $ids['Une'], null, 'essai_bat2')['error']['code'] ?? '') === 'pas_prete', 'piste inventée ou autre personne : refusé');
    $cli('attendre', '0'); $r = $cli('attendre', '0'); ok(str_contains($r, 'Deux.mp3'), 'service coupé : la chanson est reprise'); $cli('attendre', '0'); ok($etat('Deux') === 'echec', 'coupé deux fois : échec');
    $app('demander', ['id' => $ids['Deux']]); [$cle] = explode("\t", $cli('attendre', '0')); $deposer(3, false); ok($cli('finir', $cle, $depot) === 'vide' && $etat('Deux') === 'vide', 'redemandée, et sans batterie');
    $app('demander', ['id' => $ids['Trois']]); [$cle] = explode("\t", $cli('attendre', '0')); $deposer(50, false); ok($cli('finir', $cle, $depot) === 'echec', 'un son manque : échec'); $app('demander', ['id' => $ids['Trois']]); $cli('attendre', '0'); file_put_contents("$depot/partie.json", 'x'); ok($cli('finir', $cle, $depot) === 'echec', 'notes illisibles : échec');
    ok($cli('ajouter', (string)$ids['Trois'], 'essai_bat') === 'dans la file', 'ajouter à la main');
} finally { proc_terminate($srv); foreach (['essai_bat', 'essai_bat2'] as $u) { $db->prepare('DELETE FROM artists WHERE user = ?')->execute([$u]); $db->prepare('DELETE FROM users WHERE username = ?')->execute([$u]); } }
echo "\n" . ($total - $echecs) . "/$total\n"; exit($echecs ? 1 : 0);
