<?php
/**
 * Faux LibriVox pour scripts/test-livres.php (routeur de `php -S`).
 *   /api/feed/audiobooks?…   le catalogue : 150 livres (dont 2 en français)
 *   /mp3/<id>/<n>.mp3        un MP3 d'essai (FAUX_MP3)
 *   /img/<identifiant>       une image d'essai (FAUX_JPG)
 */

$chemin = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
$hote = 'http://' . $_SERVER['HTTP_HOST'];

if (str_starts_with($chemin, '/mp3/')) {
    header('Content-Type: audio/mpeg');
    readfile(getenv('FAUX_MP3'));
    exit;
}
if (str_starts_with($chemin, '/img/')) {
    header('Content-Type: image/jpeg');
    readfile(getenv('FAUX_JPG'));
    exit;
}

function livre(int $id, string $hote, bool $etendu): array
{
    $fr = [
        486 => ['Tour du monde en quatre-vingts jours', 'Jules', 'Verne', 'tour_du_monde_en_80_jours_librivox'],
        487 => ['Contes du lundi', 'Alphonse', 'Daudet', 'contes_lundi_librivox'],
    ];
    if (isset($fr[$id])) {
        [$titre, $prenom, $nom, $ia] = $fr[$id];
        $langue = 'French';
    } else {
        [$titre, $prenom, $nom, $ia] = ["Book number $id", 'Some', 'Author', "book_$id"];
        $langue = 'English';
    }
    $b = [
        'id' => (string)$id, 'title' => $titre, 'description' => '<p>Un <i>beau</i> livre.</p>',
        'language' => $langue, 'copyright_year' => '1872', 'num_sections' => '3',
        'url_zip_file' => "https://archive.org/compress/$ia/formats=64KBPS MP3",
        'url_librivox' => "https://librivox.org/livre-$id/",
        'totaltimesecs' => 9, 'authors' => [['first_name' => $prenom, 'last_name' => $nom]],
    ];
    if ($etendu) {
        $b['url_iarchive'] = "https://www.archive.org/details/$ia";
        $b['sections'] = [];
        foreach ([1, 2, 3] as $n) {
            $b['sections'][] = [
                'section_number' => (string)$n, 'title' => sprintf('%02d - Chapitre %d', $n, $n),
                'listen_url' => "$hote/mp3/$id/$n.mp3", 'playtime' => '3',
                'readers' => [['display_name' => $n === 3 ? 'Bernard' : 'Faris']],
            ];
        }
    }
    return $b;
}

header('Content-Type: application/json');
$ids = isset($_GET['id']) ? [(int)$_GET['id']] : array_merge([486, 487], range(1000, 1147));
$livres = array_map(fn($id) => livre($id, $hote, !empty($_GET['extended'])), $ids);
if (isset($_GET['title'])) {
    $t = mb_strtolower(ltrim($_GET['title'], '^'));
    $livres = array_values(array_filter($livres, fn($b) => str_starts_with(mb_strtolower($b['title']), $t)));
}
if (isset($_GET['author'])) {
    $a = mb_strtolower($_GET['author']);
    $livres = array_values(array_filter($livres, fn($b) => str_contains(mb_strtolower($b['authors'][0]['last_name']), $a)));
}
$livres = array_slice($livres, (int)($_GET['offset'] ?? 0), (int)($_GET['limit'] ?? 50));
if (!$livres) {
    http_response_code(404);
    echo json_encode(['error' => 'Audiobooks could not be found']);
    exit;
}
echo json_encode(['books' => $livres]);
