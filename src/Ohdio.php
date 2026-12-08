<?php
/**
 * Livres audio de Radio-Canada OHdio (serveur 1.27.0) : gratuits, en ÉCOUTE EN
 * LIGNE seulement. Rien n'est copié sur le serveur ni gardé sur le téléphone :
 * un livre « ajouté » est une entrée de `livres` (source 'ohdio', sans fichiers)
 * dont les pistes (`chemin` = « ohdio:<idMedia> ») se jouent chez Radio-Canada.
 *
 * - Catalogue : la page « Tous les livres » (catégorie 1003063, ~360 livres sur
 *   une page) + « En vedette » (1011881) pour l'ordre d'accueil. Cartes HTML lues
 *   à la main ; cache DATA/cache/ohdio/catalogue.json, un jour.
 * - Fiche : la page du livre porte un JSON-LD `Audiobook` (auteur, lecteur, durée,
 *   parties `hasPart` dont l'adresse finit par « /<idMedia>-0 ») ; cache un jour.
 * - Flux : l'API de validation (appCode=medianet) rend la liste maîtresse HLS.
 *   Android la joue telle quelle. Le web n'a pas de HLS partout : quand la liste
 *   de la meilleure qualité n'est qu'UN fichier AAC découpé par octets
 *   (EXT-X-BYTERANGE, les livres récents), on donne ce fichier (`aac`) ; sinon
 *   (segments .ts, les plus anciens) le web reprend la liste HLS (Safari, Chrome).
 *   Akamai répond `Access-Control-Allow-Origin: *`. Cache 7 jours par média.
 */

declare(strict_types=1);

require_once __DIR__ . '/AppConfig.php';
require_once __DIR__ . '/Livres.php';
require_once __DIR__ . '/Librivox.php';

class Ohdio
{
    private const SITE = 'https://ici.radio-canada.ca';
    private const VALIDATION = 'https://services.radio-canada.ca/media/validation/v2/';
    private const TOUS = '/ohdio/categories/1003063/livres-audio';
    private const VEDETTE = '/ohdio/categories/1011881/livres-audio-en-vedette';
    private const AGE_CATALOGUE = 86400;
    private const AGE_FICHE = 86400;
    private const AGE_FLUX = 7 * 86400;

    /** Rendus possibles pour les essais (faux Radio-Canada). */
    public static ?string $site = null;
    public static ?string $validation = null;

    public static function dossier(): string
    {
        return AppConfig::getDataPath() . '/cache/ohdio';
    }

    // ── Catalogue ───────────────────────────────────────────────────────────

    /** Les livres connus, ceux « en vedette » d'abord. Null si Radio-Canada ne répond pas (et pas de cache). */
    public static function catalogue(): ?array
    {
        static $memo = null;
        if ($memo !== null) return $memo;
        $f = self::dossier() . '/catalogue.json';
        $j = is_file($f) ? json_decode((string)file_get_contents($f), true) : null;
        if (is_array($j) && !empty($j['livres']) && time() - (int)($j['fait_le'] ?? 0) < self::AGE_CATALOGUE) {
            return $memo = $j['livres'];
        }
        [$tous, $vedette] = self::chargerPlusieurs([self::base() . self::TOUS, self::base() . self::VEDETTE], 40);
        $livres = $tous !== null ? self::cartes($tous) : [];
        if (count($livres) < 5) {
            // Page changée ou réseau en panne : l'ancien catalogue sert encore.
            return $memo = (is_array($j) && !empty($j['livres']) ? $j['livres'] : null);
        }
        $rangs = [];
        foreach ($vedette !== null ? self::cartes($vedette) : [] as $i => $c) $rangs[$c['id']] ??= $i;
        foreach ($livres as &$l) $l['v'] = $rangs[$l['id']] ?? null;
        unset($l);
        // En vedette d'abord (dans l'ordre de Radio-Canada), puis l'ordre alphabétique de la page.
        usort($livres, fn($a, $b) => [$a['v'] === null, $a['v'] ?? 0] <=> [$b['v'] === null, $b['v'] ?? 0]);
        @mkdir(self::dossier(), 0775, true);
        $tmp = $f . '.tmp';
        file_put_contents($tmp, json_encode(['fait_le' => time(), 'livres' => $livres], JSON_UNESCAPED_UNICODE));
        rename($tmp, $f);
        return $memo = $livres;
    }

    /** Les cartes de livre d'une page de catégorie : id, slug, titre, auteur, genre, image 2x3. */
    public static function cartes(string $html): array
    {
        $livres = [];
        foreach (preg_split('/<div class="card-view\b/', $html) as $i => $bloc) {
            if ($i === 0) continue;
            if (!preg_match('#href="?/ohdio/livres-audio/(\d+)/([a-z0-9-]+)#', $bloc, $m)) continue;
            $id = (int)$m[1];
            if (isset($livres[$id])) continue;
            $titre = preg_match('#<h2\b.*?<a\b[^>]*>(.*?)</a>#s', $bloc, $t) ? self::texte($t[1]) : '';
            if ($titre === '') continue;
            $auteur = preg_match('#<span class="[^"]*fonts-footnote[^"]*">(.*?)</span>#s', $bloc, $a) ? self::texte($a[1]) : '';
            $genre = preg_match('#fonts-kicker[^"]*">(.*?)</span>#s', $bloc, $g) ? self::texte($g[1]) : '';
            $genre = trim((string)preg_replace('/^Livre audio\s*•\s*/u', '', $genre));
            $image = preg_match('#<img\b[^>]*\bsrc="?(https://[^"\s>]+)#', $bloc, $im) ? html_entity_decode($im[1]) : null;
            $livres[$id] = [
                'id' => $id, 's' => $m[2], 't' => $titre, 'a' => $auteur,
                'g' => $genre !== '' && $genre !== 'Livre audio' ? $genre : null, 'i' => $image,
            ];
        }
        return array_values($livres);
    }

    /**
     * Recherche dans le catalogue (titre, auteur, genre ; sans accents). Vide =
     * tout, les livres en vedette d'abord. Rend {livres, total, disponible}.
     */
    public static function chercher(string $q, int $offset = 0, int $max = 40): array
    {
        $cat = self::catalogue();
        if ($cat === null) return ['livres' => [], 'total' => 0, 'disponible' => false];
        $mots = array_values(array_filter(explode(' ', Librivox::norm($q)), 'strlen'));
        if ($mots) {
            $notes = [];
            foreach ($cat as $i => $l) {
                $titre = ' ' . Librivox::norm($l['t']) . ' ';
                $tout = $titre . Librivox::norm($l['a'] . ' ' . ($l['g'] ?? '')) . ' ';
                $note = 0;
                foreach ($mots as $m) {
                    if (!str_contains($tout, $m)) continue 2;
                    $note += str_contains($titre, " $m") ? 2 : 1;
                }
                $notes[$i] = $note;
            }
            arsort($notes); // stable : à note égale, l'ordre du catalogue
            $cat = array_map(fn($i) => $cat[$i], array_keys($notes));
        }
        $max = max(1, min(500, $max));
        return [
            'livres' => array_map([self::class, 'public'], array_slice($cat, max(0, $offset), $max)),
            'total' => count($cat), 'disponible' => true,
        ];
    }

    private static function public(array $l): array
    {
        return [
            'id' => (int)$l['id'], 'titre' => $l['t'], 'auteur' => $l['a'] ?: null, 'genre' => $l['g'] ?? null,
            'couverture' => $l['i'] ?? null, 'vedette' => ($l['v'] ?? null) !== null,
        ];
    }

    // ── Fiche d'un livre ────────────────────────────────────────────────────

    /** La fiche entière (avec ses parties), ou null si le livre n'existe pas / n'est pas lisible. */
    public static function livre(int $id): ?array
    {
        if ($id <= 0) return null;
        $f = self::dossier() . "/livres/$id.json";
        if (is_file($f) && time() - filemtime($f) < self::AGE_FICHE) {
            $j = json_decode((string)file_get_contents($f), true);
            if (is_array($j)) return $j;
        }
        $slug = 'livre';
        foreach (self::catalogue() ?? [] as $l) {
            if ((int)$l['id'] === $id) { $slug = $l['s']; break; }
        }
        $html = self::chargerPlusieurs([self::base() . "/ohdio/livres-audio/$id/$slug"], 30)[0];
        $fiche = $html !== null ? self::lireFiche($id, $html) : null;
        if ($fiche === null) {
            // Radio-Canada en panne : la fiche d'avant, si on l'a.
            $j = is_file($f) ? json_decode((string)file_get_contents($f), true) : null;
            return is_array($j) ? $j : null;
        }
        @mkdir(dirname($f), 0775, true);
        file_put_contents($f, json_encode($fiche, JSON_UNESCAPED_UNICODE));
        return $fiche;
    }

    /** Le JSON-LD `Audiobook` d'une page de livre, mis à plat. */
    public static function lireFiche(int $id, string $html): ?array
    {
        preg_match_all('#<script\b[^>]*application/ld\+json[^>]*>(.*?)</script>#s', $html, $blocs);
        foreach ($blocs[1] as $json) {
            $j = json_decode(trim($json), true);
            if (!is_array($j)) continue;
            foreach (isset($j['@graph']) && is_array($j['@graph']) ? $j['@graph'] : [$j] as $n) {
                if (!is_array($n) || ($n['@type'] ?? null) !== 'Audiobook') continue;
                $parties = [];
                foreach (is_array($n['hasPart'] ?? null) ? $n['hasPart'] : [] as $p) {
                    if (!preg_match('#/(\d+)-\d+/?$#', (string)($p['url'] ?? ''), $m)) continue;
                    $parties[] = [
                        'rang' => (int)($p['position'] ?? count($parties) + 1),
                        'media' => $m[1],
                        'titre' => self::texte((string)($p['name'] ?? '')) ?: 'Partie ' . (count($parties) + 1),
                        'duree' => self::duree((string)($p['duration'] ?? '')),
                    ];
                }
                if (!$parties) return null;
                usort($parties, fn($a, $b) => $a['rang'] <=> $b['rang']);
                $image = $n['image']['url'] ?? (is_string($n['image'] ?? null) ? $n['image'] : null);
                // 2400 px pour une pochette : 600 suffisent.
                $image = $image ? preg_replace('#/q_auto,w_\d+/#', '/q_auto,w_600/', (string)$image) : null;
                $duree = self::duree((string)($n['duration'] ?? ''));
                return [
                    'id' => $id,
                    'titre' => self::texte((string)($n['name'] ?? '')) ?: "Livre $id",
                    'auteur' => self::personnes($n['author'] ?? null),
                    'lecteur' => self::personnes($n['readBy'] ?? null),
                    'description' => isset($n['description']) ? trim((string)$n['description']) : null,
                    'couverture' => $image,
                    'langue' => (string)($n['inLanguage'] ?? 'fr-CA'),
                    'duree' => $duree ?: (int)array_sum(array_column($parties, 'duree')),
                    'parties' => $parties,
                ];
            }
        }
        return null;
    }

    // ── Flux ────────────────────────────────────────────────────────────────

    /**
     * Les adresses d'écoute de plusieurs médias : [idMedia => ['hls' => …, 'aac' => …|null]]
     * (un média introuvable est absent). Résolus en parallèle, gardés 7 jours.
     */
    public static function flux(array $medias): array
    {
        $sortie = [];
        $manquants = [];
        foreach (array_unique(array_map('strval', $medias)) as $m) {
            if (!preg_match('/^\d+$/', $m)) continue;
            $f = self::dossier() . "/flux/$m.json";
            $j = is_file($f) && time() - filemtime($f) < self::AGE_FLUX ? json_decode((string)file_get_contents($f), true) : null;
            if (is_array($j) && !empty($j['hls'])) $sortie[$m] = $j;
            else $manquants[] = $m;
        }
        if (!$manquants) return $sortie;

        // 1. La liste maîtresse de chacun.
        $urls = array_map(fn($m) => (self::$validation ?? self::VALIDATION) . '?' . http_build_query([
            'appCode' => 'medianet', 'connectionType' => 'hd', 'deviceType' => 'ipad', 'idMedia' => $m,
            'multibitrate' => 'true', 'output' => 'json', 'tech' => 'hls',
        ]), $manquants);
        $maitresses = [];
        foreach (self::chargerPlusieurs($urls, 20) as $i => $rep) {
            $j = $rep !== null ? json_decode($rep, true) : null;
            if (is_array($j) && !empty($j['url']) && str_starts_with((string)$j['url'], 'http')) {
                $maitresses[$manquants[$i]] = (string)$j['url'];
            }
        }
        // 2. La meilleure variante de chacune ; 3. son premier segment, s'il est un fichier entier.
        $listes = self::chargerPlusieurs(array_values($maitresses), 20);
        $variantes = [];
        foreach (array_keys($maitresses) as $i => $m) {
            $v = $listes[$i] !== null ? self::meilleureVariante($listes[$i], $maitresses[$m]) : null;
            if ($v !== null) $variantes[$m] = $v;
        }
        $medias = self::chargerPlusieurs(array_values($variantes), 20);
        $aac = [];
        foreach (array_keys($variantes) as $i => $m) {
            if ($medias[$i] !== null) $aac[$m] = self::fichierEntier($medias[$i], $variantes[$m]);
        }
        @mkdir(self::dossier() . '/flux', 0775, true);
        foreach ($maitresses as $m => $hls) {
            $sortie[$m] = ['hls' => $hls, 'aac' => $aac[$m] ?? null];
            file_put_contents(self::dossier() . "/flux/$m.json", json_encode($sortie[$m]));
        }
        return $sortie;
    }

    /** L'adresse de la variante au plus haut débit d'une liste maîtresse (ou de la liste elle-même). */
    public static function meilleureVariante(string $m3u8, string $base): ?string
    {
        if (!str_contains($m3u8, '#EXTM3U')) return null;
        if (!str_contains($m3u8, '#EXT-X-STREAM-INF')) return $base;
        $lignes = preg_split('/\R/', $m3u8);
        $meilleure = null;
        $debit = -1;
        foreach ($lignes as $i => $l) {
            if (!str_starts_with($l, '#EXT-X-STREAM-INF')) continue;
            $d = preg_match('/[:,]BANDWIDTH=(\d+)/', $l, $mm) ? (int)$mm[1] : 0;
            for ($k = $i + 1; $k < count($lignes); $k++) {
                $u = trim($lignes[$k]);
                if ($u === '' || $u[0] === '#') continue;
                if ($d > $debit) { $debit = $d; $meilleure = $u; }
                break;
            }
        }
        return $meilleure !== null ? self::absolue($meilleure, $base) : null;
    }

    /** La liste ne découpe qu'UN fichier par octets (EXT-X-BYTERANGE) : ce fichier ; sinon null. */
    public static function fichierEntier(string $m3u8, string $base): ?string
    {
        if (!str_contains($m3u8, '#EXT-X-BYTERANGE')) return null;
        $uris = [];
        foreach (preg_split('/\R/', $m3u8) as $l) {
            $l = trim($l);
            if ($l !== '' && $l[0] !== '#') $uris[$l] = true;
        }
        return count($uris) === 1 ? self::absolue((string)array_key_first($uris), $base) : null;
    }

    // ── Mes livres ──────────────────────────────────────────────────────────

    /** L'identifiant du livre OHdio dans la liste de la personne, ou null. */
    public static function livreId(string $user, int $ohdioId): ?int
    {
        Livres::assurerTables();
        $q = AppConfig::getDB()->prepare("SELECT id FROM livres WHERE user = ? AND source = 'ohdio' AND source_id = ?");
        $q->execute([$user, (string)$ohdioId]);
        $id = $q->fetchColumn();
        return $id === false ? null : (int)$id;
    }

    /**
     * Ajoute un livre OHdio aux livres de la personne (ou le met à jour : même
     * identifiant, progression gardée). Rend l'identifiant, null si introuvable.
     */
    public static function ajouter(string $user, int $ohdioId): ?int
    {
        $fiche = self::livre($ohdioId);
        if ($fiche === null) return null;
        Livres::assurerTables();
        $db = AppConfig::getDB();
        $chemin = "ohdio/$ohdioId";
        $cle = md5($user . "\0" . $chemin);
        $valeurs = [
            $chemin, mb_substr($fiche['titre'], 0, 500),
            $fiche['auteur'] ? mb_substr($fiche['auteur'], 0, 300) : null,
            $fiche['lecteur'] ? mb_substr($fiche['lecteur'], 0, 300) : null,
            $fiche['description'], mb_substr((string)$fiche['langue'], 0, 40), (int)$fiche['duree'],
            $fiche['couverture'], 'ohdio', (string)$ohdioId, md5(json_encode($fiche)),
        ];
        $db->beginTransaction();
        try {
            $q = $db->prepare('SELECT id FROM livres WHERE user = ? AND cle = ?');
            $q->execute([$user, $cle]);
            $id = (int)($q->fetchColumn() ?: 0);
            if ($id > 0) {
                $db->prepare('UPDATE livres SET chemin=?, titre=?, auteur=?, lecteur=?, description=?, langue=?,
                    duree=?, couverture=?, source=?, source_id=?, signature=? WHERE id=?')->execute([...$valeurs, $id]);
                $db->prepare('DELETE FROM livre_pistes WHERE livre_id=?')->execute([$id]);
                $db->prepare('DELETE FROM livre_chapitres WHERE livre_id=?')->execute([$id]);
            } else {
                $db->prepare('INSERT INTO livres (chemin, titre, auteur, lecteur, description, langue, duree,
                    couverture, source, source_id, signature, user, cle) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)')
                    ->execute([...$valeurs, $user, $cle]);
                $id = (int)$db->lastInsertId();
            }
            $ip = $db->prepare('INSERT INTO livre_pistes (livre_id, rang, chemin, titre, duree) VALUES (?,?,?,?,?)');
            $ic = $db->prepare('INSERT INTO livre_chapitres (livre_id, rang, piste, debut, fin, titre) VALUES (?,?,?,?,?,?)');
            foreach ($fiche['parties'] as $rang => $p) {
                $titre = mb_substr($p['titre'], 0, 500);
                $ip->execute([$id, $rang, 'ohdio:' . $p['media'], $titre, $p['duree']]);
                $ic->execute([$id, $rang, $rang, 0, null, $titre]);
            }
            $db->prepare('UPDATE livre_progression SET piste = LEAST(piste, ?) WHERE livre_id = ?')
                ->execute([max(0, count($fiche['parties']) - 1), $id]);
            $db->commit();
        } catch (Throwable $e) {
            $db->rollBack();
            throw $e;
        }
        return $id;
    }

    // ── Outils ──────────────────────────────────────────────────────────────

    private static function base(): string
    {
        return self::$site ?? self::SITE;
    }

    /** Plusieurs GET en parallèle : le corps (réponse 200), sinon null. */
    private static function chargerPlusieurs(array $urls, int $delai): array
    {
        $mh = curl_multi_init();
        $poignees = [];
        foreach (array_values($urls) as $i => $url) {
            $ch = curl_init($url);
            curl_setopt_array($ch, [
                CURLOPT_RETURNTRANSFER => true, CURLOPT_FOLLOWLOCATION => true, CURLOPT_ENCODING => '',
                CURLOPT_TIMEOUT => $delai, CURLOPT_CONNECTTIMEOUT => 10,
                CURLOPT_USERAGENT => 'GulliFY (lecteur de musique auto-hébergé)',
            ]);
            curl_multi_add_handle($mh, $ch);
            $poignees[$i] = $ch;
        }
        do {
            $statut = curl_multi_exec($mh, $actifs);
            if ($actifs) curl_multi_select($mh, 1.0);
        } while ($actifs && $statut === CURLM_OK);
        $sorties = [];
        foreach ($poignees as $i => $ch) {
            $corps = curl_multi_getcontent($ch);
            $sorties[$i] = curl_getinfo($ch, CURLINFO_HTTP_CODE) === 200 && is_string($corps) && $corps !== '' ? $corps : null;
            curl_multi_remove_handle($mh, $ch);
        }
        curl_multi_close($mh);
        return $sorties;
    }

    private static function absolue(string $u, string $base): string
    {
        if (preg_match('#^https?://#', $u)) return $u;
        $b = parse_url($base);
        $racine = $b['scheme'] . '://' . $b['host'] . (isset($b['port']) ? ':' . $b['port'] : '');
        if (str_starts_with($u, '/')) return $racine . $u;
        $dossier = preg_replace('#/[^/]*$#', '/', $b['path'] ?? '/');
        return $racine . $dossier . $u;
    }

    /** « PT4H22M50S » → 15770. */
    public static function duree(string $iso): int
    {
        if (!preg_match('/^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?)?$/', $iso, $m)) return 0;
        return (int)round(((int)($m[1] ?? 0)) * 86400 + ((int)($m[2] ?? 0)) * 3600 + ((int)($m[3] ?? 0)) * 60
            + (float)($m[4] ?? 0));
    }

    private static function personnes($p): ?string
    {
        if (!is_array($p)) return is_string($p) && trim($p) !== '' ? trim($p) : null;
        $liste = isset($p['name']) ? [$p] : $p;
        $noms = array_filter(array_map(fn($x) => is_array($x) ? trim((string)($x['name'] ?? '')) : '', $liste));
        return $noms ? implode(', ', $noms) : null;
    }

    private static function texte(string $html): string
    {
        $t = html_entity_decode(strip_tags($html), ENT_QUOTES | ENT_HTML5, 'UTF-8');
        return trim((string)preg_replace('/\s+/u', ' ', $t));
    }
}
