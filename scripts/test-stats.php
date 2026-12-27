<?php
/**
 * Essais des statistiques par période (public/get_stats.php, `depuis`) — sur
 * une base MySQL JETABLE où setup/schema.sql a été chargé. Lance `php -S` sur
 * public/ (port 8099) et passe par l'API v2, comme l'app. Le compte d'essai
 * est effacé à la fin.
 *
 *   TEST_JETABLE=oui php scripts/test-stats.php
 */

if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
if (getenv('TEST_JETABLE') !== 'oui') {
    fwrite(STDERR, "Refusé : TEST_JETABLE=oui exigé (base jetable seulement).\n");
    exit(2);
}
require_once __DIR__ . '/../src/AppConfig.php';
require_once __DIR__ . '/../src/Auth.php';

$echecs = 0;
$total = 0;
function ok(bool $cond, string $quoi): void
{
    global $echecs, $total;
    $total++;
    if (!$cond) $echecs++;
    echo $cond ? "  ok    $quoi\n" : "  ÉCHEC $quoi\n";
}

$db = AppConfig::getDB();
$comptes = ['essai_stats', 'essai_stats_autre'];
$effacer = function () use ($db, $comptes) {
    foreach ($comptes as $u) {
        $db->prepare('DELETE FROM play_history WHERE user = ?')->execute([$u]);
        $db->prepare('DELETE FROM artists WHERE user = ?')->execute([$u]);
        $db->prepare('DELETE FROM users WHERE username = ?')->execute([$u]);
    }
};
$effacer();

$ids = [];
foreach ($comptes as $u) {
    $db->prepare('INSERT INTO users (username, password_hash, full_name, is_admin, music_directory) VALUES (?, ?, ?, 0, ?)')
       ->execute([$u, password_hash('x', PASSWORD_BCRYPT), 'Essai', $u]);
    $ids[$u] = (int)$db->lastInsertId();
}
$U = $comptes[0];
$jeton = bin2hex(random_bytes(32));
(new Auth())->createSession($jeton, $ids[$U], '127.0.0.1', 'essai');

$titres = [];
foreach (['Ancien', 'Recent'] as $nom) {
    $db->prepare('INSERT INTO artists (name, user) VALUES (?, ?)')->execute(["Artiste $nom", $U]);
    $a = (int)$db->lastInsertId();
    $db->prepare('INSERT INTO albums (artist_id, name) VALUES (?, ?)')->execute([$a, "Album $nom"]);
    $al = (int)$db->lastInsertId();
    $db->prepare('INSERT INTO songs (album_id, title, file_path) VALUES (?, ?, ?)')->execute([$al, "Titre $nom", "$U/$nom.mp3"]);
    $titres[$nom] = (int)$db->lastInsertId();
}
$ecoute = fn(string $titre, int $quand, string $user, int $fini = 1) =>
    $db->prepare('INSERT INTO play_history (song_id, user, played_at, play_duration, completed) VALUES (?, ?, FROM_UNIXTIME(?), 60, ?)')
       ->execute([$titres[$titre], $user, $quand, $fini]);
// « Ancien » gagne depuis toujours (5 contre 3), « Recent » gagne la période.
$debut = time() - 5 * 86400;
for ($i = 1; $i <= 4; $i++) $ecoute('Ancien', $debut - $i * 86400, $U);
$ecoute('Ancien', $debut - 1, $U);        // une seconde trop tôt
$ecoute('Recent', $debut, $U);            // pile au début : compte
$ecoute('Recent', $debut + 3600, $U);
$ecoute('Recent', $debut + 7200, $U, 0);  // pas finie
$ecoute('Ancien', $debut + 60, $comptes[1]); // quelqu'un d'autre : jamais

$serveur = proc_open(['php', '-S', '127.0.0.1:8099', '-t', dirname(__DIR__) . '/public'],
    [1 => ['file', '/dev/null', 'w'], 2 => ['file', '/dev/null', 'w']], $tubes);
$lire = function (string $q) use ($jeton): array {
    $ctx = stream_context_create(['http' => ['header' => "Authorization: Bearer $jeton", 'ignore_errors' => true, 'timeout' => 10]]);
    for ($i = 0; $i < 50; $i++) {
        $r = @file_get_contents("http://127.0.0.1:8099/api/v2/stats.php$q", false, $ctx);
        if ($r !== false) return json_decode($r, true) ?? ['brut' => $r];
        usleep(100000);
    }
    return [];
};

try {
    echo "Depuis toujours (sans depuis)\n";
    $d = $lire('')['data'] ?? [];
    ok(($d['general']['totalPlays'] ?? null) === 8, 'les 8 écoutes');
    ok(($d['topSongs'][0]['title'] ?? null) === 'Titre Ancien' && $d['topSongs'][0]['play_count'] === 5, '« Ancien » en tête');
    ok(!array_key_exists('depuis', $d), 'réponse sans depuis');
    ok(array_keys($d) === ['general', 'topSongs', 'topArtists', 'topAlbums', 'dailyPlaysChart', 'hourlyChart', 'weekdayChart',
        'libraryGrowth', 'genreChart', 'genreCoverage', 'insights', 'recentPlays'], 'mêmes parties qu’avant');
    ok(count($d['recentPlays'] ?? []) === 8, 'historique récent entier');

    echo "Une période\n";
    $p = $lire("?depuis=$debut&user={$comptes[1]}")['data'] ?? [];
    ok(($p['depuis'] ?? null) === $debut, 'la réponse répète depuis');
    ok(($p['general']['totalPlays'] ?? null) === 3, '3 écoutes, borne comprise, sans celle d’avant ni celle d’un autre');
    ok(($p['general']['totalListenTime'] ?? null) === 180 && $p['general']['uniqueSongsPlayed'] === 1, 'temps et titres uniques');
    ok((int)($p['general']['completionRate'] ?? -1) === 67, 'complétion de la période');
    foreach (['topSongs' => ['title', 'Titre'], 'topArtists' => ['name', 'Artiste'], 'topAlbums' => ['name', 'Album']] as $cle => [$champ, $mot]) {
        ok(count($p[$cle] ?? []) === 1 && $p[$cle][0][$champ] === "$mot Recent" && $p[$cle][0]['play_count'] === 3, "$cle : « Recent » seul");
    }

    echo "Bords\n";
    $v = $lire('?depuis=' . (time() + 3600))['data'] ?? [];
    ok(($v['general']['totalPlays'] ?? null) === 0 && ($v['topSongs'] ?? null) === [], 'période vide');
    foreach (['demain', '-5', '1%20OR%201', '', '99999999999'] as $faux) {
        ok(($lire("?depuis=$faux")['success'] ?? null) === false, "depuis=« $faux » refusé");
    }
    ok(($lire('?depuis[]=1')['success'] ?? null) === false, 'depuis[] refusé');
} finally {
    proc_terminate($serveur);
    $effacer();
}

echo "\n" . ($total - $echecs) . "/$total\n";
exit($echecs ? 1 : 0);
