<?php
/**
 * Essais des livres audio (src/Livres.php, src/Librivox.php, api/v2/livres.php,
 * stream.php) — sur une base MySQL JETABLE où setup/schema.sql a été chargé.
 *
 * Il faut MYSQL_* vers cette base, MUSIC_BASE_PATH et DATA_PATH vers des
 * dossiers d'essai VIDES (il y fabrique des fichiers avec ffmpeg), et
 * TEST_JETABLE=oui. Il lance `php -S` sur public/ (8096), un faux LibriVox (8097) et un
 * faux Radio-Canada OHdio (8098).
 *
 *   TEST_JETABLE=oui php scripts/test-livres.php
 */

if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
if (getenv('TEST_JETABLE') !== 'oui') {
    fwrite(STDERR, "Refusé : TEST_JETABLE=oui exigé (base jetable seulement).\n");
    exit(2);
}
error_reporting(E_ALL & ~E_DEPRECATED); // getID3 (vendor) emploie encore l'opérateur ` : déprécié en PHP 8.5
set_error_handler(function ($no, $msg, $file, $line) {
    if (!(error_reporting() & $no)) return false;
    throw new ErrorException($msg, 0, $no, $file, $line);
});

require_once __DIR__ . '/../src/AppConfig.php';
require_once __DIR__ . '/../src/Scanner.php';
require_once __DIR__ . '/../src/Livres.php';
require_once __DIR__ . '/../src/Librivox.php';
require_once __DIR__ . '/../src/Ohdio.php';

$echecs = 0;
$total = 0;
function ok(bool $cond, string $quoi): void
{
    global $echecs, $total;
    $total++;
    if ($cond) { echo "  ok    $quoi\n"; return; }
    $echecs++;
    echo "  ÉCHEC $quoi\n";
}

function sh(string $cmd): void
{
    exec($cmd . ' 2>&1', $sortie, $code);
    if ($code !== 0) throw new RuntimeException("$cmd\n" . implode("\n", $sortie));
}

$racine = dirname(__DIR__);
$musique = rtrim((string)getenv('MUSIC_BASE_PATH'), '/');
$U = 'essai_livres';
$moi = "$musique/$U";
$livresDir = "$moi/" . Livres::DOSSIER;
if (is_dir($moi)) sh('rm -rf ' . escapeshellarg($moi));
sh('rm -rf ' . escapeshellarg(Librivox::dossier()) . ' ' . escapeshellarg(Ohdio::dossier()));

// ── Fichiers d'essai ─────────────────────────────────────────────────────────
echo "Fichiers d'essai\n";
$tmp = sys_get_temp_dir() . '/essai-livres-' . getmypid();
@mkdir($tmp, 0777, true);
sh("ffmpeg -v error -y -f lavfi -i color=c=red:s=64x64 -frames:v 1 $tmp/cover.jpg");
$son = fn(string $dest, string $tags = '', int $d = 3) =>
    sh("ffmpeg -v error -y -f lavfi -i sine=f=440:d=$d -c:a libmp3lame -b:a 32k $tags " . escapeshellarg($dest));
@mkdir("$moi/Artiste Essai/Album Essai", 0777, true);
$son("$moi/Artiste Essai/Album Essai/01 - Chanson.mp3", '-metadata title=Chanson -metadata artist="Artiste Essai" -metadata album="Album Essai"');

// Un livre en fichiers numérotés (ordre naturel : 2 avant 10), pochette du dossier.
$strogoff = "$livresDir/Jules Verne - Michel Strogoff";
@mkdir($strogoff, 0777, true);
foreach (['1', '2', '10'] as $n) $son("$strogoff/$n - Partie $n.mp3");
copy("$tmp/cover.jpg", "$strogoff/cover.jpg");

// Un livre en deux disques, rangé Auteur/Titre, nommé par ses tags.
foreach (['CD 1', 'CD 2'] as $cd) {
    @mkdir("$livresDir/Victor Hugo/Les Miserables/$cd", 0777, true);
    $son("$livresDir/Victor Hugo/Les Miserables/$cd/01 - Piste.mp3",
        '-metadata album="Les Misérables" -metadata artist="Victor Hugo" -metadata title="' . $cd . '"');
}

// Un M4B seul, à la racine : chapitres et pochette intégrés.
file_put_contents("$tmp/meta.txt", ";FFMETADATA1\ntitle=Le Petit Chaperon rouge\nalbum=Le Petit Chaperon rouge\nartist=Charles Perrault\n"
    . "[CHAPTER]\nTIMEBASE=1/1000\nSTART=0\nEND=2000\ntitle=Il était une fois\n"
    . "[CHAPTER]\nTIMEBASE=1/1000\nSTART=2000\nEND=4000\ntitle=Le loup\n"
    . "[CHAPTER]\nTIMEBASE=1/1000\nSTART=4000\nEND=6000\ntitle=La fin\n");
sh("ffmpeg -v error -y -f lavfi -i sine=d=6 -i $tmp/cover.jpg -i $tmp/meta.txt -map 0:a -map 1:v -map_metadata 2 -map_chapters 2 "
    . "-c:a aac -b:a 32k -c:v mjpeg -disposition:v attached_pic -f mp4 " . escapeshellarg("$livresDir/Chaperon.m4b"));

// ── Base ─────────────────────────────────────────────────────────────────────
$db = AppConfig::getDB();
Livres::assurerTables($db);
foreach (['track_artist VARCHAR(255) NULL', 'artist_id INT NULL'] as $col) {
    try { $db->exec("ALTER TABLE songs ADD COLUMN $col"); } catch (PDOException $e) { /* déjà là */ }
}
$db->prepare('DELETE FROM users WHERE username = ?')->execute([$U]);
$db->prepare('DELETE FROM livres WHERE user = ?')->execute([$U]);
$db->prepare('DELETE FROM artists WHERE user = ?')->execute([$U]);
$db->prepare('INSERT INTO users (username, password_hash, full_name, is_admin, music_directory) VALUES (?, ?, ?, 0, ?)')
    ->execute([$U, password_hash('x', PASSWORD_BCRYPT), 'Essai', $U]);
$uid = (int)$db->lastInsertId();

// ── Fonctions pures ──────────────────────────────────────────────────────────
echo "Noms\n";
ok(Livres::titreDuNom('03 - Le départ.mp3') === 'Le départ', 'titre : numéro et extension retirés');
ok(Livres::titreDuNom('1984.mp3') === '1984', 'titre : un nombre seul reste');
ok(Livres::auteurTitreDuNom('Jules Verne - Michel Strogoff') === ['Jules Verne', 'Michel Strogoff'], 'auteur - titre');
ok(Livres::nettoyerTitre('01 - Dans lequel Phileas Fogg') === 'Dans lequel Phileas Fogg', 'titre LibriVox nettoyé');
ok(Librivox::nomFichier('Verne: «Tour» / 80 jours?') === 'Verne «Tour» 80 jours', 'nom de fichier sûr');
ok(Librivox::norm('Kéraban-le-Têtu') === 'keraban le tetu', 'recherche : accents et ponctuation');

// ── Scan de la musique : le dossier des livres est sauté ────────────────────
echo "Scan\n";
ob_start();
(new Scanner(true))->scanUserIncremental($U);
$journal = ob_get_clean();
$chemins = $db->query("SELECT s.file_path FROM songs s JOIN albums al ON al.id = s.album_id JOIN artists ar ON ar.id = al.artist_id WHERE ar.user = '$U'")
    ->fetchAll(PDO::FETCH_COLUMN);
ok(count($chemins) === 1 && str_contains($chemins[0], 'Chanson'), 'la musique seule est indexée (' . count($chemins) . ' titre)');
ok(!array_filter($chemins, fn($c) => str_contains($c, Livres::DOSSIER)), 'aucun livre dans les titres');
ok(str_contains($journal, 'Livres audio : 3'), 'le scan indexe aussi les livres');

$livres = Livres::lister($U);
$parTitre = array_column($livres, null, 'titre');
ok(count($livres) === 3, '3 livres (' . implode(', ', array_keys($parTitre)) . ')');

$s = $parTitre['Michel Strogoff'] ?? null;
ok($s && $s['auteur'] === 'Jules Verne' && $s['nb_pistes'] === 3, 'Strogoff : auteur du dossier, 3 pistes');
$d = $s ? Livres::detail($U, $s['id']) : null;
ok($d && array_column($d['pistes'], 'titre') === ['Partie 1', 'Partie 2', 'Partie 10'], 'ordre naturel des pistes');
ok($d && count($d['chapitres']) === 3 && $d['chapitres'][2]['piste'] === 2, 'un chapitre par fichier');
ok($s && $s['duree'] >= 8 && $s['duree'] <= 10, 'durée totale (' . ($s['duree'] ?? '?') . ' s)');
ok($s && str_contains((string)$s['couverture'], 'action=couverture'), 'pochette du dossier');
ok($db->query('SELECT chemin FROM livres WHERE id = ' . (int)$s['id'])->fetchColumn() === "$U/Livres audio/Jules Verne - Michel Strogoff",
    'chemin du livre relatif (comme songs.file_path)');

$m = $parTitre['Les Misérables'] ?? null;
ok($m && $m['auteur'] === 'Victor Hugo' && $m['nb_pistes'] === 2, 'Misérables : deux disques, tags');
$dm = $m ? Livres::detail($U, $m['id']) : null;
ok($dm && str_contains($dm['pistes'][0]['chemin'], 'CD 1') && str_contains($dm['pistes'][1]['chemin'], 'CD 2'), 'disques dans l\'ordre');

$c = $parTitre['Le Petit Chaperon rouge'] ?? null;
$dc = $c ? Livres::detail($U, $c['id']) : null;
ok($c && $c['auteur'] === 'Charles Perrault' && $c['nb_pistes'] === 1, 'M4B seul : tags');
ok($dc && array_column($dc['chapitres'], 'titre') === ['Il était une fois', 'Le loup', 'La fin'], 'chapitres du M4B');
ok($dc && abs($dc['chapitres'][1]['debut'] - 2.0) < 0.01 && $dc['chapitres'][1]['piste'] === 0, 'début des chapitres');
$cle = $db->query("SELECT cle FROM livres WHERE id = " . (int)($c['id'] ?? 0))->fetchColumn();
ok($cle && is_file(Livres::cacheCouverture($cle)), 'pochette intégrée extraite dans le cache');
ok(Livres::proprietaire($dc['pistes'][0]['chemin'] ?? '') === $U, 'stream : le propriétaire d\'une piste');
ok(Livres::proprietaire('rien/du/tout.mp3') === null, 'stream : chemin inconnu');

// Rien de changé : rien de relu. Un fichier ajouté : ce livre seul.
$r = Livres::scanner($U);
ok($r === ['livres' => 3, 'ajoutes' => 0, 'retires' => 0], 'second scan : rien de relu');
$son("$strogoff/11 - Partie 11.mp3");
$r = Livres::scanner($U);
ok($r['ajoutes'] === 1 && Livres::detail($U, $s['id'])['nb_pistes'] === 4, 'piste ajoutée : livre relu, même id');

// ── Progression ──────────────────────────────────────────────────────────────
echo "Progression\n";
ok(Livres::sauverProgression($U, $s['id'], 1, 1.5, 1.25, false), 'progression enregistrée');
$l = Livres::detail($U, $s['id'])['progression'];
ok($l['piste'] === 1 && $l['position'] === 1.5 && $l['vitesse'] === 1.25, 'relue telle quelle');
ok($l['lu'] >= 4 && $l['lu'] <= 5 && $l['pourcent'] > 30 && $l['pourcent'] < 50, "pourcentage lu ({$l['pourcent']} %)");
Livres::sauverProgression($U, $s['id'], 99, 0, 9, false);
$l = Livres::detail($U, $s['id'])['progression'];
ok($l['piste'] === 3 && $l['vitesse'] === 3.0, 'piste et vitesse bornées');
ok(!Livres::sauverProgression('quelquun', $s['id'], 0, 0, 1, false), 'le livre d\'un autre : refusé');
Livres::sauverProgression($U, $c['id'], 0, 2, 1, true);
$en = Livres::enCours($U);
ok(count($en) === 1 && $en[0]['id'] === $s['id'], 'en cours : sans le livre fini');
ok(Livres::lister($U)[0]['id'] === $s['id'], 'lister : en cours en tête');
ok(Livres::detail($U, $c['id'])['progression']['pourcent'] === 100, 'fini = 100 %');
Livres::oublierProgression($U, $c['id']);
ok(Livres::detail($U, $c['id'])['progression'] === null, 'recommencer');

// Livre retiré du disque : index et progression partent.
sh('rm -rf ' . escapeshellarg($strogoff));
$r = Livres::scanner($U);
ok($r['retires'] === 1 && (int)$db->query("SELECT COUNT(*) FROM livre_progression WHERE livre_id = {$s['id']}")->fetchColumn() === 0,
    'dossier retiré : livre et progression oubliés');

// ── HTTP : API, pochettes, flux ──────────────────────────────────────────────
echo "HTTP\n";
$fauxMp3 = "$tmp/faux.mp3";
$son($fauxMp3, '-metadata title="Titre du MP3"', 2);
putenv("FAUX_MP3=$fauxMp3");
putenv("FAUX_JPG=$tmp/cover.jpg");
putenv('LIBRIVOX_API=http://127.0.0.1:8097/api/feed/audiobooks');
putenv('OHDIO_SITE=http://127.0.0.1:8098');
$serveur = proc_open(['php', '-S', '127.0.0.1:8096', '-t', "$racine/public"], [1 => ['file', '/dev/null', 'w'], 2 => ['file', "$tmp/php-s.log", 'w']], $p1);
$faux = proc_open(['php', '-S', '127.0.0.1:8097', __DIR__ . '/test-librivox-faux.php'], [1 => ['file', '/dev/null', 'w'], 2 => ['file', '/dev/null', 'w']], $p2);
$fauxOhdio = proc_open(['php', '-S', '127.0.0.1:8098', __DIR__ . '/test-ohdio-faux.php'], [1 => ['file', '/dev/null', 'w'], 2 => ['file', '/dev/null', 'w']], $p3);
usleep(700000);

$jeton = bin2hex(random_bytes(32));
$db->prepare('INSERT INTO sessions (id, user_id) VALUES (?, ?)')->execute([$jeton, $uid]);
function api(string $q, ?array $corps = null, ?array &$entetes = null): array
{
    global $jeton;
    $ch = curl_init("http://127.0.0.1:8096/$q");
    $entetes = [];
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true, CURLOPT_HTTPHEADER => ["Authorization: Bearer $jeton", 'Content-Type: application/json'],
        CURLOPT_HEADERFUNCTION => function ($ch, $h) use (&$entetes) {
            if (str_contains($h, ':')) { [$k, $v] = explode(':', $h, 2); $entetes[strtolower(trim($k))] = trim($v); }
            return strlen($h);
        },
    ]);
    if ($corps !== null) {
        curl_setopt($ch, CURLOPT_POST, true);
        curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($corps));
    }
    $brut = (string)curl_exec($ch);
    $code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    return [$code, json_decode($brut, true), $brut];
}

try {
    [$code, $j] = api('api/v2/livres.php?action=lister');
    ok($code === 200 && count($j['data'] ?? []) === 2, 'lister (HTTP)');
    [$code, $j] = api('api/v2/livres.php?action=detail&id=' . $c['id']);
    ok($code === 200 && count($j['data']['chapitres'] ?? []) === 3, 'détail (HTTP)');
    [$code, $j] = api('api/v2/livres.php?action=progression', ['id' => $c['id'], 'piste' => 0, 'position' => 3.2, 'vitesse' => 1.5]);
    ok($code === 200 && Livres::detail($U, $c['id'])['progression']['position'] === 3.2, 'progression (HTTP)');
    [$code, , $brut] = api(ltrim(Livres::detail($U, $c['id'])['couverture'], '/'), null, $h);
    ok($code === 200 && ($h['content-type'] ?? '') === 'image/jpeg' && str_starts_with($brut, "\xFF\xD8"), 'pochette intégrée servie');
    [$code, , $brut] = api('api/v2/livres.php?action=couverture&k=' . str_repeat('0', 32));
    ok($code === 404, 'pochette inconnue : 404');
    [$code, , $brut] = api('stream.php?path=' . rawurlencode($dc['pistes'][0]['chemin']), null, $h);
    ok($code === 200 && ($h['content-type'] ?? '') === 'audio/mp4' && strlen($brut) > 1000, 'piste M4B en flux (audio/mp4)');
    [$code, , $brut] = api('stream.php?path=' . rawurlencode($dm['pistes'][1]['chemin']), null, $h);
    ok($code === 200 && ($h['content-type'] ?? '') === 'audio/mpeg', 'piste MP3 en flux');

    // ── LibriVox ─────────────────────────────────────────────────────────────
    echo "LibriVox\n";
    Librivox::$api = getenv('LIBRIVOX_API');
    @unlink(Librivox::dossier() . '/catalogue.json');
    [$code, $j] = api('api/v2/livres.php?action=librivox_chercher&q=' . rawurlencode('le tour du monde'));
    ok($code === 200 && ($j['data']['catalogue'] ?? null) === false && ($j['data']['livres'][0]['id'] ?? 0) === 486,
        'sans catalogue : recherche en direct');
    ok(Librivox::rafraichir() === 150, 'catalogue refait (150 livres)');
    $r = Librivox::chercher('');
    ok($r['total'] === 2 && $r['catalogue'] === true, 'sans mots : les livres en français');
    ok(Librivox::chercher('', 'toutes')['total'] === 150, 'toutes les langues');
    ok(Librivox::chercher('daudet')['livres'][0]['id'] === 487, 'par auteur');
    ok(Librivox::chercher('quatre vingts')['livres'][0]['titre'] === 'Tour du monde en quatre-vingts jours', 'par mots du titre');
    ok(Librivox::chercher('verne lundi')['total'] === 0, 'tous les mots exigés');
    [$code, $j] = api('api/v2/livres.php?action=librivox_livre&id=486');
    ok($code === 200 && count($j['data']['liste'] ?? []) === 3 && !isset($j['data']['liste'][0]['url'])
        && $j['data']['lecteurs'] === 'Faris, Bernard' && $j['data']['description'] === 'Un beau livre.', 'fiche LibriVox');

    $e = Librivox::telecharger($U, 486);
    ok($e['etat'] === 'en_cours' && $e['total'] === 3, 'téléchargement préparé');
    sh('LIBRIVOX_API=' . escapeshellarg(getenv('LIBRIVOX_API')) . ' php ' . escapeshellarg(__DIR__ . '/livre-librivox.php') . " $U 486");
    $e = Librivox::etat($U, 486);
    ok($e['etat'] === 'fini' && $e['fait'] === 3 && $e['livre_id'] > 0, 'téléchargé et indexé');
    $dossier = "$livresDir/Jules Verne - Tour du monde en quatre-vingts jours";
    ok(is_file("$dossier/01 - Chapitre 1.mp3") && is_file("$dossier/cover.jpg") && is_file("$dossier/livre.json"), 'fichiers rangés');
    $lv = Livres::detail($U, (int)$e['livre_id']);
    ok($lv['source'] === 'librivox' && $lv['source_id'] === '486' && $lv['lecteur'] === 'Faris, Bernard', 'livre.json lu');
    ok(array_column($lv['pistes'], 'titre') === ['Chapitre 1', 'Chapitre 2', 'Chapitre 3'], 'titres des sections');
    [$code, $j] = api('api/v2/livres.php?action=librivox_chercher&q=tour');
    ok(($j['data']['livres'][0]['livre_id'] ?? null) === (int)$e['livre_id'], 'recherche : déjà dans la bibliothèque');
    [$code, $j] = api('api/v2/livres.php?action=librivox_travaux');
    ok(count($j['data'] ?? []) === 1 && $j['data'][0]['etat'] === 'fini', 'liste des téléchargements');

    [$code, $j] = api('api/v2/livres.php?action=supprimer', ['id' => $m['id']]);
    ok($code === 404 && is_dir("$livresDir/Victor Hugo"), 'un livre posé à la main ne s\'efface pas d\'ici');
    [$code, $j] = api('api/v2/livres.php?action=supprimer', ['id' => $e['livre_id']]);
    ok($code === 200 && !is_dir($dossier) && Livres::detail($U, (int)$e['livre_id']) === null, 'livre LibriVox retiré');

    // Annulé avant la première section : le dossier créé repart.
    Librivox::telecharger($U, 487);
    Librivox::annuler($U, 487);
    sh('LIBRIVOX_API=' . escapeshellarg(getenv('LIBRIVOX_API')) . ' php ' . escapeshellarg(__DIR__ . '/livre-librivox.php') . " $U 487");
    ok(!is_dir("$livresDir/Alphonse Daudet - Contes du lundi") && Librivox::etat($U, 487) === null, 'annulé : rien ne reste');

    // ── Radio-Canada OHdio (écoute en ligne seulement) ──────────────────────
    echo "OHdio\n";
    Ohdio::$site = getenv('OHDIO_SITE');
    Ohdio::$validation = getenv('OHDIO_SITE') . '/validation';
    ok(Ohdio::duree('PT4H22M50S') === 15770 && Ohdio::duree('PT45M') === 2700 && Ohdio::duree('x') === 0, 'durées ISO');
    [$code, $j] = api('api/v2/livres.php?action=ohdio_chercher');
    ok($code === 200 && $j['data']['total'] === 6 && $j['data']['disponible'] === true, 'catalogue : 6 livres');
    ok(array_column(array_slice($j['data']['livres'], 0, 3), 'id') === [104, 102, 101]
        && $j['data']['livres'][0]['vedette'] === true && $j['data']['livres'][2]['vedette'] === false, 'en vedette d\'abord, dans leur ordre');
    $l = $j['data']['livres'][0];
    ok($l['titre'] === 'Bonheur d’occasion' && $l['auteur'] === 'Gabrielle Roy' && $l['genre'] === 'Roman'
        && str_ends_with($l['couverture'], '/2x3/bonheur-doccasion.jpg') && $l['livre_id'] === null, 'carte lue');
    ok(Ohdio::chercher('hebert')['livres'][0]['id'] === 102, 'recherche sans accents (auteur)');
    ok(Ohdio::chercher('soeurs')['livres'][0]['id'] === 101 && Ohdio::chercher('poesie')['livres'][0]['id'] === 106, 'par titre, par genre');
    ok(Ohdio::chercher('roy kamouraska')['total'] === 0, 'tous les mots exigés');
    [$code, $j] = api('api/v2/livres.php?action=ohdio_livre&id=102');
    $f = $j['data'] ?? [];
    ok($code === 200 && $f['auteur'] === 'Anne Hébert' && $f['lecteur'] === 'Une comédienne' && $f['duree'] === 6423
        && str_contains($f['couverture'], '/q_auto,w_600/') && $f['livre_id'] === null, 'fiche OHdio');
    ok(array_column($f['parties'], 'titre') === ['Introduction et partie 1', 'Partie 2'] && !isset($f['parties'][0]['media']),
        'parties dans l\'ordre, médias gardés au serveur');
    [$code, $j] = api('api/v2/livres.php?action=ohdio_livre&id=999');
    ok($code === 404, 'livre inconnu : 404');

    [$code, $j] = api('api/v2/livres.php?action=ohdio_ajouter', ['id' => 102]);
    $oid = (int)($j['data']['livre_id'] ?? 0);
    ok($code === 200 && $oid > 0, 'ajouté à mes livres');
    [$code, $j] = api('api/v2/livres.php?action=detail&id=' . $oid);
    $d = $j['data'] ?? [];
    ok($d['source'] === 'ohdio' && $d['source_id'] === '102' && str_starts_with($d['couverture'], 'https://images.radio-canada.ca/'),
        'livre OHdio : source, pochette de Radio-Canada');
    ok(count($d['chapitres']) === 2 && $d['pistes'][0]['chemin'] === 'ohdio:501' && (int)$d['pistes'][1]['duree'] === 3723, 'pistes et chapitres');
    ok($d['pistes'][0]['url'] === 'http://127.0.0.1:8098/hls/501/master.m3u8'
        && $d['pistes'][0]['url_web'] === 'http://127.0.0.1:8098/hls/501/livre_128.aac', 'AAC entier : HLS + fichier pour le web');
    ok($d['pistes'][1]['url'] === 'http://127.0.0.1:8098/hls/502/master.m3u8' && $d['pistes'][1]['url_web'] === null, 'segments .ts : HLS seulement');
    ok(is_file(Ohdio::dossier() . '/flux/501.json'), 'flux gardés en cache');
    api('api/v2/livres.php?action=progression', ['id' => $oid, 'piste' => 1, 'position' => 60, 'vitesse' => 1.25]);
    [$code, $j] = api('api/v2/livres.php?action=ohdio_ajouter', ['id' => 102]);
    ok(($j['data']['livre_id'] ?? 0) === $oid && Livres::detail($U, $oid)['progression']['position'] === 60.0, 'rajouté : même livre, progression gardée');
    [$code, $j] = api('api/v2/livres.php?action=ohdio_chercher&q=kamouraska');
    ok(($j['data']['livres'][0]['livre_id'] ?? null) === $oid, 'recherche : déjà dans mes livres');
    Livres::scanner($U);
    ok(Livres::detail($U, $oid) !== null, 'un scan ne retire pas un livre OHdio');
    ok(count(array_filter(Livres::lister($U), fn($x) => $x['source'] === 'ohdio')) === 1, 'listé avec les autres');
    [$code] = api('api/v2/livres.php?action=supprimer', ['id' => $oid]);
    ok($code === 200 && Livres::detail($U, $oid) === null, 'retiré de mes livres');

    $db->prepare('DELETE FROM sessions WHERE id = ?')->execute([$jeton]);
    [$code] = api('api/v2/livres.php?action=lister');
    ok($code === 401, 'sans session : 401');
} finally {
    proc_terminate($serveur);
    proc_terminate($faux);
    proc_terminate($fauxOhdio);
    $log = (string)@file_get_contents("$tmp/php-s.log");
    if (preg_match('/(Warning|Notice|Deprecated|Fatal)/', $log)) {
        ok(false, "avertissements PHP côté serveur :\n" . $log);
    }
}

// ── Ménage ───────────────────────────────────────────────────────────────────
$db->prepare('DELETE FROM livres WHERE user = ?')->execute([$U]);
$db->prepare('DELETE FROM artists WHERE user = ?')->execute([$U]);
$db->prepare('DELETE FROM users WHERE username = ?')->execute([$U]);
sh('rm -rf ' . escapeshellarg($moi) . ' ' . escapeshellarg($tmp));

echo "\n" . ($total - $echecs) . "/$total réussis\n";
exit($echecs ? 1 : 0);
