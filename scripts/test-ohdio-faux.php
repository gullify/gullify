<?php
/**
 * Faux Radio-Canada OHdio pour scripts/test-livres.php (routeur de `php -S`).
 *   /ohdio/categories/1003063/…   « Tous les livres » : 6 cartes (comme la vraie page)
 *   /ohdio/categories/1011881/…   « En vedette » : 2 cartes
 *   /ohdio/livres-audio/<id>/…    la page d'un livre (JSON-LD Audiobook)
 *   /validation?idMedia=…         l'API de validation des médias
 *   /hls/<media>/…                listes HLS : 501 = un fichier AAC par octets, 502 = segments .ts
 */

$chemin = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
$hote = 'http://' . $_SERVER['HTTP_HOST'];

$livres = [
    101 => ['Les belles-sœurs', 'Michel Tremblay', 'Théâtre', 'les-belles-soeurs'],
    102 => ['Kamouraska', 'Anne Hébert', 'Roman', 'kamouraska'],
    103 => ['Le Survenant', 'Germaine Guèvremont', 'Roman', 'le-survenant'],
    104 => ['Bonheur d’occasion', 'Gabrielle Roy', 'Roman', 'bonheur-doccasion'],
    105 => ['Contes pour enfants', 'Fred Pellerin', '0-5 ans', 'contes-pour-enfants'],
    106 => ['Poèmes choisis', 'Émile Nelligan', 'Poésie', 'poemes-choisis'],
];

function carte(int $id, array $l): string
{
    [$titre, $auteur, $genre, $slug] = $l;
    $t = htmlspecialchars($titre);
    return <<<HTML
<li class=_indexGridItem_p1bgv_9><div class="card-view group relative flex w-full flex-row xsToSm:gap-4 md:flex-col rounded-lg"><a aria-hidden=true tabindex=-1 class="absolute z-3 block size-full select-none" href=/ohdio/livres-audio/$id/$slug title="(Photo: X)"></a><div class=relative><div class="w-26 rounded-lg"><picture class="relative block"><source media="(min-width: 0px)" srcSet=https://images.radio-canada.ca/q_auto,w_380/v1/audio/livre-audio/2x3/$slug.jpg><img alt="" class="block size-full" loading=lazy src=https://images.radio-canada.ca/q_auto,w_380/v1/audio/livre-audio/2x3/$slug.jpg></picture></div></div><div class="flex flex-col gap-4"><div class="flex flex-col gap-[2px]"><span class="block truncate uppercase fonts-kicker text-[--oh-txt-secondary]">Livre audio • $genre</span><h2 class="inline-block fonts-heading4 !m-0"><a aria-label="$t. $genre. Écrit par $auteur." class="decoration-[0.02em]" href=/ohdio/livres-audio/$id/$slug><span><span>$t</span></span></a></h2><span class="line-clamp-2 fonts-footnote text-[--oh-txt-tertiary]">$auteur</span></div></div></div></li>
HTML;
}

if (preg_match('#^/ohdio/categories/(\d+)/#', $chemin, $m)) {
    $ids = $m[1] === '1011881' ? [104, 102] : array_keys($livres);
    echo '<html><body><ol>';
    foreach ($ids as $id) echo carte($id, $livres[$id]);
    echo '</ol></body></html>';
    exit;
}

if (preg_match('#^/ohdio/livres-audio/(\d+)/#', $chemin, $m) && isset($livres[(int)$m[1]])) {
    $id = (int)$m[1];
    [$titre, $auteur, , $slug] = $livres[$id];
    $parties = [
        ['@type' => 'AudioObject', 'name' => 'Partie 2', 'position' => 2, 'url' => "https://ici.radio-canada.ca/ohdio/livres-audio/$id/$slug/502-0", 'duration' => 'PT1H2M3S'],
        ['@type' => 'AudioObject', 'name' => 'Introduction et partie 1', 'position' => 1, 'url' => "https://ici.radio-canada.ca/ohdio/livres-audio/$id/$slug/501-0", 'duration' => 'PT45M'],
    ];
    $ld = [
        '@context' => 'https://schema.org', '@type' => 'Audiobook', 'name' => $titre,
        'description' => "Un grand livre.\nRéalisation : X",
        'image' => ['@type' => 'ImageObject', 'url' => "https://images.radio-canada.ca/q_auto,w_2400/v1/audio/livre-audio/1x1/$slug.jpg"],
        'author' => ['@type' => 'Person', 'name' => $auteur],
        'readBy' => ['@type' => 'Person', 'name' => 'Une comédienne'],
        'inLanguage' => 'fr-CA', 'isAccessibleForFree' => true, 'duration' => 'PT1H47M3S', 'hasPart' => $parties,
    ];
    echo '<html><head><script id=JSONLDCONTENT type=application/ld+json>'
        . json_encode($ld, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES) . '</script></head><body></body></html>';
    exit;
}

if ($chemin === '/validation') {
    header('Content-Type: application/json');
    $media = (string)($_GET['idMedia'] ?? '');
    if (!in_array($media, ['501', '502'], true) || ($_GET['appCode'] ?? '') !== 'medianet') {
        echo json_encode(['url' => null, 'errorCode' => 1]);
        exit;
    }
    echo json_encode(['url' => "$hote/hls/$media/master.m3u8", 'errorCode' => 0]);
    exit;
}

if (preg_match('#^/hls/(50[12])/(.+)$#', $chemin, $m)) {
    header('Content-Type: application/vnd.apple.mpegurl');
    if ($m[2] === 'master.m3u8') {
        echo "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=61160,CODECS=\"mp4a.40.2\"\nindex_64.m3u8\n"
            . "#EXT-X-STREAM-INF:BANDWIDTH=124530,CODECS=\"mp4a.40.2\"\nindex_128.m3u8\n";
    } elseif ($m[2] === 'index_128.m3u8' && $m[1] === '501') {
        echo "#EXTM3U\n#EXT-X-VERSION:4\n#EXT-X-PLAYLIST-TYPE:VOD\n#EXTINF:10.0,\n#EXT-X-BYTERANGE:160000@0\nlivre_128.aac\n"
            . "#EXTINF:10.0,\n#EXT-X-BYTERANGE:160000@160000\nlivre_128.aac\n#EXT-X-ENDLIST\n";
    } elseif ($m[2] === 'index_128.m3u8') {
        echo "#EXTM3U\n#EXT-X-PLAYLIST-TYPE:VOD\n#EXTINF:8.0,\nindex_128/segment1.ts\n#EXTINF:8.0,\nindex_128/segment2.ts\n#EXT-X-ENDLIST\n";
    } else {
        http_response_code(404);
    }
    exit;
}

http_response_code(404);
