<?php
/**
 * LibriVox (serveur 1.26.0) : des livres audio du domaine public, lus par des
 * bénévoles, servis par archive.org (MP3 64 kb/s). Libres de droits : on les
 * télécharge dans « Livres audio » de la personne, comme n'importe quel livre.
 *
 * L'API (librivox.org/api/feed/audiobooks) ne filtre pas par langue et répond
 * lentement (~25 s pour 500 livres) : le catalogue entier est gardé dans
 * DATA/cache/librivox/catalogue.json, refait chaque semaine (cron) ou au premier
 * besoin (scripts/librivox-catalogue.php, en arrière-plan). En attendant, la
 * recherche interroge l'API en direct (titre commençant par…, auteur).
 */

declare(strict_types=1);

require_once __DIR__ . '/AppConfig.php';
require_once __DIR__ . '/Livres.php';

class Librivox
{
    private const API = 'https://librivox.org/api/feed/audiobooks';
    private const PAGE = 500;            // l'API refuse au-delà
    private const AGE_CATALOGUE = 8 * 86400;
    private const AGE_FICHE = 30 * 86400;
    private const MOTS_VIDES = ['le', 'la', 'les', 'l', 'un', 'une', 'des', 'de', 'du', 'd', 'et', 'the', 'a', 'an', 'of', 'and'];

    /** Rendu possible pour les essais (faux LibriVox). */
    public static ?string $api = null;

    public static function dossier(): string
    {
        return AppConfig::getDataPath() . '/cache/librivox';
    }

    // ── Catalogue ───────────────────────────────────────────────────────────

    /** Refait le catalogue entier. Rend le nombre de livres. */
    public static function rafraichir(?callable $journal = null): int
    {
        $livres = [];
        for ($offset = 0; $offset < 100000; $offset += self::PAGE) {
            $page = self::appeler(['limit' => self::PAGE, 'offset' => $offset], 120);
            if ($page === null) throw new RuntimeException("LibriVox ne répond pas (à $offset)");
            foreach ($page as $b) {
                $c = self::compact($b);
                if ($c !== null) $livres[] = $c;
            }
            $journal && $journal(count($livres) . ' livres…');
            if (count($page) < self::PAGE) break;
        }
        if (count($livres) < 100) throw new RuntimeException('Catalogue LibriVox trop court : ' . count($livres));
        @mkdir(self::dossier(), 0775, true);
        $tmp = self::dossier() . '/catalogue.json.tmp';
        file_put_contents($tmp, json_encode(['fait_le' => time(), 'livres' => $livres], JSON_UNESCAPED_UNICODE));
        rename($tmp, self::dossier() . '/catalogue.json');
        return count($livres);
    }

    /** Le catalogue en cache, ou null. Un catalogue périmé sert quand même (et se refait). */
    public static function catalogue(): ?array
    {
        static $memo = null;
        if ($memo !== null) return $memo;
        $f = self::dossier() . '/catalogue.json';
        $j = is_file($f) ? json_decode((string)file_get_contents($f), true) : null;
        if (!is_array($j) || empty($j['livres'])) {
            self::lancerRafraichissement();
            return null;
        }
        if (time() - (int)($j['fait_le'] ?? 0) > self::AGE_CATALOGUE) self::lancerRafraichissement();
        return $memo = $j['livres'];
    }

    /** Lance scripts/librivox-catalogue.php en arrière-plan, une fois à la fois. */
    public static function lancerRafraichissement(): void
    {
        if (self::$api !== null) return; // essais : jamais de tâche de fond
        $verrou = self::dossier() . '/catalogue.en-cours';
        if (is_file($verrou) && time() - filemtime($verrou) < 3600) return;
        @mkdir(self::dossier(), 0775, true);
        touch($verrou);
        $php = (PHP_BINARY && !str_contains(PHP_BINARY, 'apache') && !str_contains(PHP_BINARY, 'fpm')) ? PHP_BINARY : 'php';
        $script = AppConfig::getAppRoot() . '/scripts/librivox-catalogue.php';
        $log = AppConfig::getDataPath() . '/logs/librivox.log';
        exec('(nice -n 19 ' . escapeshellarg($php) . ' ' . escapeshellarg($script) . '; rm -f ' . escapeshellarg($verrou)
            . ') >> ' . escapeshellarg($log) . ' 2>&1 &');
    }

    private static function compact(array $b): ?array
    {
        $id = (int)($b['id'] ?? 0);
        if ($id <= 0 || (int)($b['num_sections'] ?? 0) <= 0) return null;
        $ia = null;
        foreach ([$b['url_iarchive'] ?? '', $b['url_zip_file'] ?? ''] as $u) {
            if (preg_match('#archive\.org/(?:details|compress|download)/([^/?\s]+)#', (string)$u, $m)) { $ia = $m[1]; break; }
        }
        return [
            'id' => $id,
            't' => html_entity_decode(trim((string)($b['title'] ?? '')), ENT_QUOTES | ENT_HTML5, 'UTF-8'),
            'a' => self::auteurs($b['authors'] ?? []),
            'l' => (string)($b['language'] ?? ''),
            'd' => (int)($b['totaltimesecs'] ?? 0),
            'n' => (int)($b['num_sections'] ?? 0),
            'y' => (string)($b['copyright_year'] ?? ''),
            'ia' => $ia,
        ];
    }

    private static function auteurs(array $auteurs): string
    {
        $noms = [];
        foreach ($auteurs as $a) {
            $nom = trim(($a['first_name'] ?? '') . ' ' . ($a['last_name'] ?? ''));
            if ($nom !== '') $noms[] = $nom;
        }
        return implode(', ', $noms);
    }

    // ── Recherche ───────────────────────────────────────────────────────────

    /**
     * Cherche dans le catalogue. $langue = 'fr' (défaut) ou 'toutes'.
     * Sans mots : les plus récents dans la langue. Rend {livres, catalogue: bool}.
     */
    public static function chercher(string $q, string $langue = 'fr', int $offset = 0, int $max = 40): array
    {
        $catalogue = self::catalogue();
        $enDirect = $catalogue === null;
        if ($enDirect) $catalogue = self::chercherEnDirect($q);

        $mots = self::mots($q);
        $resultats = [];
        foreach ($catalogue as $l) {
            if ($langue !== 'toutes' && $l['l'] !== 'French') continue;
            if (!$mots) { $resultats[] = [0, $l]; continue; }
            $titre = self::norm($l['t']);
            $auteur = self::norm($l['a']);
            $botte = ' ' . $titre . ' ' . $auteur . ' ';
            $tous = true;
            foreach ($mots as $m) {
                if (!str_contains($botte, ' ' . $m)) { $tous = false; break; }
            }
            if (!$tous) continue;
            $phrase = implode(' ', $mots);
            $score = str_starts_with($titre, $phrase) ? 3 : (str_contains(' ' . $titre, ' ' . $phrase) ? 2 : 1);
            if (str_contains(' ' . $auteur, ' ' . $phrase)) $score = max($score, 2);
            $resultats[] = [$score, $l];
        }
        usort($resultats, fn($a, $b) => $b[0] <=> $a[0] ?: ($mots ? strnatcasecmp($a[1]['t'], $b[1]['t']) : $b[1]['id'] <=> $a[1]['id']));
        $total = count($resultats);
        $page = array_slice($resultats, $offset, $max);
        return [
            'livres' => array_map(fn($r) => self::public($r[1]), $page),
            'total' => $total,
            'catalogue' => !$enDirect,
        ];
    }

    /** Sans catalogue : titre qui commence par la requête, et auteur — deux appels en parallèle. */
    private static function chercherEnDirect(string $q): array
    {
        $mots = self::mots($q);
        if (!$mots) return [];
        // LibriVox range les titres sans article (« Tour du monde… ») : on retire le premier.
        $titre = preg_replace("/^(le|la|les|l'|l’|un|une|the|a|an)\s*/iu", '', trim($q));
        usort($mots, fn($a, $b) => strlen($b) <=> strlen($a));
        $requetes = [
            ['title' => '^' . $titre, 'limit' => 100],
            ['author' => $mots[0], 'limit' => 200],   // le nom de famille, le plus souvent le mot le plus long
        ];
        $livres = [];
        foreach (self::appelerPlusieurs($requetes, 40) as $page) {
            foreach ($page ?? [] as $b) {
                $c = self::compact($b);
                if ($c !== null) $livres[$c['id']] = $c;
            }
        }
        return array_values($livres);
    }

    private static function public(array $l): array
    {
        return [
            'id' => (int)$l['id'],
            'titre' => $l['t'],
            'auteur' => $l['a'],
            'langue' => $l['l'],
            'duree' => (int)$l['d'],
            'sections' => (int)$l['n'],
            'annee' => $l['y'] !== '' ? $l['y'] : null,
            'couverture' => $l['ia'] ? (self::$api !== null ? dirname(self::$api, 3) . '/img/' : 'https://archive.org/services/img/')
                . rawurlencode($l['ia']) : null,
        ];
    }

    /** La fiche d'un livre, ses sections comprises (cache 30 jours). */
    public static function livre(int $id): ?array
    {
        if ($id <= 0) return null;
        $f = self::dossier() . "/fiches/$id.json";
        if (self::$api === null && is_file($f) && time() - filemtime($f) < self::AGE_FICHE) {
            $j = json_decode((string)file_get_contents($f), true);
            if (is_array($j)) return $j;
        }
        $page = self::appeler(['id' => $id, 'extended' => 1], 60);
        if (!$page) return null;
        $b = $page[0];
        $c = self::compact($b);
        if ($c === null) return null;
        $lecteurs = [];
        $sections = [];
        foreach ($b['sections'] ?? [] as $i => $s) {
            if (empty($s['listen_url'])) continue;
            foreach ($s['readers'] ?? [] as $r) {
                $n = trim((string)($r['display_name'] ?? ''));
                if ($n !== '') $lecteurs[$n] = true;
            }
            $sections[] = [
                'rang' => (int)($s['section_number'] ?? $i + 1),
                'titre' => Livres::nettoyerTitre(html_entity_decode((string)($s['title'] ?? ''), ENT_QUOTES | ENT_HTML5, 'UTF-8'))
                    ?: 'Section ' . ($i + 1),
                'duree' => (int)($s['playtime'] ?? 0),
                'url' => (string)$s['listen_url'],
            ];
        }
        usort($sections, fn($a, $b) => $a['rang'] <=> $b['rang']);
        $fiche = self::public($c) + [
            'description' => self::texteSimple((string)($b['description'] ?? '')),
            'lecteurs' => implode(', ', array_keys($lecteurs)),
            'url' => (string)($b['url_librivox'] ?? ''),
            'liste' => $sections,
        ];
        $fiche['sections'] = count($sections);
        if (self::$api === null) {
            @mkdir(dirname($f), 0775, true);
            file_put_contents($f, json_encode($fiche, JSON_UNESCAPED_UNICODE));
        }
        return $fiche;
    }

    // ── Téléchargement ──────────────────────────────────────────────────────

    /** Le dossier du livre dans « Livres audio » : « Auteur - Titre ». */
    public static function nomDossier(array $fiche): string
    {
        $auteur = trim(explode(',', (string)$fiche['auteur'])[0]);
        $nom = ($auteur !== '' ? $auteur . ' - ' : '') . $fiche['titre'];
        return self::nomFichier($nom, 150);
    }

    public static function nomFichier(string $nom, int $max = 120): string
    {
        $nom = preg_replace('#[/\\\\:*?"<>|\x00-\x1F]+#u', ' ', $nom);
        $nom = trim((string)preg_replace('/\s+/u', ' ', (string)$nom), " .");
        $nom = mb_substr($nom, 0, $max);
        return $nom !== '' ? rtrim($nom, ' .') : 'Livre';
    }

    public static function fichierTravail(string $user, int $id): string
    {
        return self::dossier() . '/travaux/' . md5($user) . "-$id.json";
    }

    public static function etat(string $user, int $id): ?array
    {
        $f = self::fichierTravail($user, $id);
        $j = is_file($f) ? json_decode((string)file_get_contents($f), true) : null;
        if (!is_array($j)) return null;
        // Un travail qui ne bouge plus depuis 15 min est mort (conteneur relancé…).
        if (($j['etat'] ?? '') === 'en_cours' && time() - filemtime($f) > 900) {
            $j['etat'] = 'erreur';
            $j['erreur'] = 'Téléchargement interrompu';
        }
        return $j;
    }

    /** Les téléchargements de la personne (ceux des 7 derniers jours). */
    public static function travaux(string $user): array
    {
        $tous = [];
        foreach (glob(self::dossier() . '/travaux/' . md5($user) . '-*.json') ?: [] as $f) {
            if (time() - filemtime($f) > 7 * 86400) { @unlink($f); continue; }
            if (preg_match('/-(\d+)\.json$/', $f, $m)) {
                $e = self::etat($user, (int)$m[1]);
                if ($e) $tous[] = $e;
            }
        }
        usort($tous, fn($a, $b) => ($b['debut'] ?? 0) <=> ($a['debut'] ?? 0));
        return $tous;
    }

    public static function ecrireEtat(string $user, int $id, array $etat): void
    {
        $f = self::fichierTravail($user, $id);
        @mkdir(dirname($f), 0775, true);
        file_put_contents($f . '.tmp', json_encode($etat, JSON_UNESCAPED_UNICODE));
        rename($f . '.tmp', $f);
    }

    /** Lance le téléchargement en arrière-plan. Rend l'état de départ. */
    public static function telecharger(string $user, int $id): array
    {
        $deja = self::etat($user, $id);
        if ($deja && $deja['etat'] === 'en_cours') return $deja;
        $fiche = self::livre($id);
        if ($fiche === null || !$fiche['liste']) throw new RuntimeException('Livre introuvable sur LibriVox');
        $etat = [
            'id' => $id, 'titre' => $fiche['titre'], 'auteur' => $fiche['auteur'],
            'couverture' => $fiche['couverture'], 'etat' => 'en_cours',
            'fait' => 0, 'total' => count($fiche['liste']), 'debut' => time(), 'livre_id' => null, 'erreur' => null,
        ];
        self::ecrireEtat($user, $id, $etat);
        if (self::$api === null) {
            $php = (PHP_BINARY && !str_contains(PHP_BINARY, 'apache') && !str_contains(PHP_BINARY, 'fpm')) ? PHP_BINARY : 'php';
            $script = AppConfig::getAppRoot() . '/scripts/livre-librivox.php';
            $log = AppConfig::getDataPath() . '/logs/librivox.log';
            exec(escapeshellarg($php) . ' ' . escapeshellarg($script) . ' ' . escapeshellarg($user) . ' ' . $id
                . ' >> ' . escapeshellarg($log) . ' 2>&1 &');
        }
        return $etat;
    }

    public static function annuler(string $user, int $id): void
    {
        $e = self::etat($user, $id);
        if ($e && $e['etat'] === 'en_cours') {
            $e['etat'] = 'annule';
            self::ecrireEtat($user, $id, $e);
        } elseif ($e) {
            @unlink(self::fichierTravail($user, $id));
        }
    }

    // ── Outils ──────────────────────────────────────────────────────────────

    private static function appeler(array $params, int $delai): ?array
    {
        return self::appelerPlusieurs([$params], $delai)[0];
    }

    /** Plusieurs appels à l'API en parallèle ; null pour un appel raté. */
    private static function appelerPlusieurs(array $requetes, int $delai): array
    {
        $mh = curl_multi_init();
        $poignees = [];
        foreach ($requetes as $i => $params) {
            $url = (self::$api ?? self::API) . '?' . http_build_query(['format' => 'json'] + $params);
            $ch = curl_init($url);
            curl_setopt_array($ch, [
                CURLOPT_RETURNTRANSFER => true, CURLOPT_FOLLOWLOCATION => true,
                CURLOPT_TIMEOUT => $delai, CURLOPT_CONNECTTIMEOUT => 15,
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
            $code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
            $j = json_decode((string)curl_multi_getcontent($ch), true);
            // « Aucun livre » répond 404 avec {"error": "..."} : une liste vide, pas une panne.
            $sorties[$i] = is_array($j) && isset($j['books']) && is_array($j['books']) ? array_values($j['books'])
                : (($code === 404 && is_array($j)) ? [] : null);
            curl_multi_remove_handle($mh, $ch);
        }
        curl_multi_close($mh);
        return $sorties;
    }

    public static function norm(string $s): string
    {
        $s = mb_strtolower($s, 'UTF-8');
        $t = class_exists('Transliterator') ? \Transliterator::create('Any-Latin; Latin-ASCII')?->transliterate($s) : null;
        $s = $t ?? (iconv('UTF-8', 'ASCII//TRANSLIT//IGNORE', $s) ?: $s);
        return trim((string)preg_replace('/[^a-z0-9]+/', ' ', strtolower($s)));
    }

    private static function mots(string $q): array
    {
        $mots = array_values(array_filter(explode(' ', self::norm($q)), 'strlen'));
        $pleins = array_values(array_filter($mots, fn($m) => !in_array($m, self::MOTS_VIDES, true)));
        return $pleins ?: $mots;
    }

    private static function texteSimple(string $html): string
    {
        $t = preg_replace('#<br\s*/?>|</p>#i', "\n", $html);
        $t = html_entity_decode(strip_tags((string)$t), ENT_QUOTES | ENT_HTML5, 'UTF-8');
        return trim((string)preg_replace("/\n{3,}/", "\n\n", (string)preg_replace('/[ \t]+/', ' ', $t)));
    }
}
