<?php
/**
 * Livres audio (serveur 1.26.0).
 *
 * Chaque personne range ses livres dans « Livres audio », à la racine de SA
 * musique (`Maxime/Livres audio/…`). Le scan de la musique saute ce dossier
 * (Scanner::scanDirectoryRecursive) : un livre n'est jamais un album, n'entre
 * ni dans les mix ni dans l'aléatoire, ni dans Subsonic. Il a son propre index :
 *
 *   livres            un livre par dossier (ou par fichier posé seul)
 *   livre_pistes      ses fichiers, dans l'ordre naturel des noms
 *   livre_chapitres   ses chapitres : ceux d'un M4B, sinon un par fichier
 *   livre_progression où chacun en est (piste, position, vitesse), par appareil
 *                     confondu : c'est la position du LIVRE, pas d'un téléphone
 *
 * Un dossier est un livre s'il contient des fichiers audio. S'il n'en contient
 * pas mais que ses sous-dossiers s'appellent « CD 1 », « Disque 2 »…, c'est un
 * livre en plusieurs disques ; sinon chaque sous-dossier est examiné (rangement
 * « Auteur/Titre »). Les métadonnées viennent, dans l'ordre : de `livre.json`
 * (posé par le téléchargement LibriVox), des tags du premier fichier, du nom du
 * dossier (« Auteur - Titre »).
 *
 * Les fichiers ne sont jamais modifiés. La pochette intégrée d'un fichier est
 * extraite dans le cache (DATA/cache/livres), pas dans le dossier de la personne.
 */

declare(strict_types=1);

require_once __DIR__ . '/AppConfig.php';
require_once __DIR__ . '/Storage/StorageFactory.php';

class Livres
{
    public const DOSSIER = 'Livres audio';
    public const EXTENSIONS = ['mp3', 'm4a', 'm4b', 'aac', 'ogg', 'opus', 'flac', 'wav'];
    private const IMAGES = ['cover', 'folder', 'front', 'couverture', 'pochette'];
    private const DISQUES = '/^(cd|dis[ck]|disque|part(ie)?|vol(ume)?|tome)\s*[\.\-_ ]?\s*\d+/i';

    private static bool $tablesFaites = false;

    // ── Tables ──────────────────────────────────────────────────────────────

    public static function assurerTables(?PDO $db = null): void
    {
        if (self::$tablesFaites) return;
        $db ??= AppConfig::getDB();
        $db->exec("CREATE TABLE IF NOT EXISTS livres (
            id INT AUTO_INCREMENT PRIMARY KEY,
            user VARCHAR(100) NOT NULL,
            cle CHAR(32) NOT NULL,
            chemin VARCHAR(1000) NOT NULL,
            titre VARCHAR(500) NOT NULL,
            auteur VARCHAR(300) NULL,
            lecteur VARCHAR(300) NULL,
            description TEXT NULL,
            langue VARCHAR(40) NULL,
            duree INT NOT NULL DEFAULT 0,
            couverture VARCHAR(1000) NULL,
            source VARCHAR(20) NOT NULL DEFAULT 'fichiers',
            source_id VARCHAR(40) NULL,
            signature CHAR(32) NULL,
            ajoute_le DATETIME DEFAULT CURRENT_TIMESTAMP,
            UNIQUE KEY uniq_livre (user, cle),
            KEY idx_source (user, source, source_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
        $db->exec("CREATE TABLE IF NOT EXISTS livre_pistes (
            id INT AUTO_INCREMENT PRIMARY KEY,
            livre_id INT NOT NULL,
            rang INT NOT NULL,
            chemin VARCHAR(1000) NOT NULL,
            titre VARCHAR(500) NULL,
            duree DOUBLE NOT NULL DEFAULT 0,
            UNIQUE KEY uniq_piste (livre_id, rang),
            KEY idx_chemin (chemin(255)),
            FOREIGN KEY (livre_id) REFERENCES livres(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
        $db->exec("CREATE TABLE IF NOT EXISTS livre_chapitres (
            id INT AUTO_INCREMENT PRIMARY KEY,
            livre_id INT NOT NULL,
            rang INT NOT NULL,
            piste INT NOT NULL,
            debut DOUBLE NOT NULL DEFAULT 0,
            fin DOUBLE NULL,
            titre VARCHAR(500) NOT NULL,
            UNIQUE KEY uniq_chapitre (livre_id, rang),
            FOREIGN KEY (livre_id) REFERENCES livres(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
        $db->exec("CREATE TABLE IF NOT EXISTS livre_progression (
            user VARCHAR(100) NOT NULL,
            livre_id INT NOT NULL,
            piste INT NOT NULL DEFAULT 0,
            position DOUBLE NOT NULL DEFAULT 0,
            vitesse DECIMAL(3,2) NOT NULL DEFAULT 1.00,
            termine TINYINT(1) NOT NULL DEFAULT 0,
            maj_le DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (user, livre_id),
            KEY idx_maj (user, maj_le),
            FOREIGN KEY (livre_id) REFERENCES livres(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
        self::$tablesFaites = true;
    }

    // ── Scan ────────────────────────────────────────────────────────────────

    /**
     * Indexe les livres d'une personne. Rend {livres, ajoutes, retires}.
     * Sans dossier « Livres audio », l'index de la personne est vidé.
     */
    public static function scanner(string $user, ?callable $journal = null): array
    {
        self::assurerTables();
        $db = AppConfig::getDB();
        $storage = StorageFactory::forUser($user);
        $base = rtrim($storage->getPathBase(), '/');
        $racine = rtrim($storage->getMusicRoot(), '/') . '/' . self::DOSSIER;
        if ($storage->getType() === 'local') {
            $racine = realpath($racine) ?: $racine;
            $base = realpath($base) ?: $base;
        }

        $trouves = $storage->isDir($racine) ? self::trouverLivres($storage, $racine, 0) : [];

        $existants = [];
        // Les livres OHdio n'ont pas de fichiers : le scan ne les voit pas, ni ne les retire.
        $q = $db->prepare("SELECT id, cle, signature FROM livres WHERE user = ? AND source <> 'ohdio'");
        $q->execute([$user]);
        foreach ($q->fetchAll(PDO::FETCH_ASSOC) as $r) $existants[$r['cle']] = $r;

        $vus = [];
        $ajoutes = 0;
        foreach ($trouves as $livre) {
            $chemin = self::relatif($livre['chemin'], $base);
            $cle = md5($user . "\0" . $chemin);
            $vus[$cle] = true;
            $signature = md5(json_encode($livre['signature']));
            if (isset($existants[$cle]) && $existants[$cle]['signature'] === $signature) continue;
            $journal && $journal("Livre : $chemin");
            try {
                self::indexer($db, $storage, $user, $cle, $chemin, $livre, $base, $signature,
                    (int)($existants[$cle]['id'] ?? 0));
                $ajoutes++;
            } catch (Throwable $e) {
                error_log("Livres : $chemin illisible : " . $e->getMessage());
            }
        }

        $retires = 0;
        foreach ($existants as $cle => $r) {
            if (isset($vus[$cle])) continue;
            $db->prepare('DELETE FROM livres WHERE id = ?')->execute([$r['id']]);
            @unlink(self::cacheCouverture($cle));
            $retires++;
        }
        return ['livres' => count($trouves), 'ajoutes' => $ajoutes, 'retires' => $retires];
    }

    /** Les livres sous un dossier : [{chemin, fichiers[], images[], json?, signature}]. */
    private static function trouverLivres($storage, string $dir, int $profondeur): array
    {
        $audio = [];
        $images = [];
        $sousDossiers = [];
        $json = null;
        foreach ($storage->listDir($dir) as $item) {
            $nom = $item['name'];
            if ($nom === '' || $nom[0] === '.') continue;
            $chemin = $dir . '/' . $nom;
            if ($item['is_dir']) {
                $sousDossiers[$nom] = $chemin;
            } elseif (self::estAudio($nom)) {
                // listDir ne donne ni taille ni date : la signature en a besoin.
                $audio[$nom] = $storage->stat($chemin) + ['chemin' => $chemin];
            } elseif (preg_match('/\.(jpe?g|png|webp)$/i', $nom)) {
                $images[$nom] = $chemin;
            } elseif (strtolower($nom) === 'livre.json') {
                $json = $chemin;
            }
        }

        $livres = [];
        // À la racine de « Livres audio », chaque fichier posé seul est un livre.
        if ($profondeur === 0) {
            foreach ($audio as $nom => $f) {
                $livres[] = [
                    'chemin' => $f['chemin'], 'fichiers' => [$f['chemin']], 'images' => [],
                    'json' => null, 'signature' => [[$nom, $f['size'] ?? 0, $f['mtime'] ?? 0]],
                ];
            }
            foreach ($sousDossiers as $chemin) {
                array_push($livres, ...self::trouverLivres($storage, $chemin, 1));
            }
            return $livres;
        }

        $disques = array_filter($sousDossiers, fn($n) => preg_match(self::DISQUES, (string)$n), ARRAY_FILTER_USE_KEY);
        if ($audio || ($disques && count($disques) === count($sousDossiers))) {
            $fichiers = [];
            $signature = [];
            foreach ($audio as $nom => $f) {
                $fichiers[$nom] = $f['chemin'];
                $signature[] = [$nom, $f['size'] ?? 0, $f['mtime'] ?? 0];
            }
            // Les disques : leurs fichiers à la suite, disque par disque.
            uksort($disques, 'strnatcasecmp');
            foreach ($disques as $nomDisque => $cheminDisque) {
                foreach ($storage->listDir($cheminDisque) as $item) {
                    if ($item['is_dir'] || !self::estAudio($item['name'])) continue;
                    $cle = $nomDisque . '/' . $item['name'];
                    $fichiers[$cle] = $cheminDisque . '/' . $item['name'];
                    $st = $storage->stat($fichiers[$cle]);
                    $signature[] = [$cle, $st['size'] ?? 0, $st['mtime'] ?? 0];
                }
            }
            uksort($fichiers, 'strnatcasecmp');
            usort($signature, fn($a, $b) => strnatcasecmp((string)$a[0], (string)$b[0]));
            if ($json !== null) $signature[] = ['livre.json', $storage->stat($json)['mtime'] ?? 0];
            ksort($images);
            return [[
                'chemin' => $dir, 'fichiers' => array_values($fichiers), 'images' => $images,
                'json' => $json, 'signature' => $signature,
            ]];
        }

        // Un dossier d'auteur (ou de série) : on descend, trois niveaux au plus.
        if ($profondeur < 3) {
            foreach ($sousDossiers as $chemin) {
                array_push($livres, ...self::trouverLivres($storage, $chemin, $profondeur + 1));
            }
        }
        return $livres;
    }

    private static function indexer(PDO $db, $storage, string $user, string $cle, string $chemin,
                                    array $livre, string $base, string $signature, int $idExistant): void
    {
        $local = $storage->getType() === 'local';
        $pistes = [];
        $chapitres = [];
        $tags = [];
        $couvertureIntegree = null;
        foreach ($livre['fichiers'] as $rang => $fichier) {
            $infos = $local ? self::sonder($fichier) : ['duree' => 0, 'tags' => [], 'chapitres' => [], 'image' => false];
            if ($rang === 0) {
                $tags = $infos['tags'];
                if ($infos['image']) $couvertureIntegree = $fichier;
            }
            $titrePiste = self::nettoyerTitre((string)($infos['tags']['title'] ?? ''))
                ?: self::titreDuNom(basename($fichier));
            $pistes[] = [
                'rang' => $rang, 'chemin' => self::relatif($fichier, $base),
                'titre' => $titrePiste, 'duree' => (float)$infos['duree'],
            ];
            if (count($infos['chapitres']) > 1) {
                foreach ($infos['chapitres'] as $c) {
                    $chapitres[] = ['piste' => $rang, 'debut' => $c['debut'], 'fin' => $c['fin'], 'titre' => $c['titre']];
                }
            } else {
                $chapitres[] = ['piste' => $rang, 'debut' => 0.0, 'fin' => null, 'titre' => $titrePiste];
            }
        }

        // Les métadonnées : livre.json, puis les tags, puis le nom du dossier.
        $meta = [];
        if (!empty($livre['json'])) {
            $meta = json_decode($storage->readFile($livre['json']), true) ?: [];
        }
        [$auteurNom, $titreNom] = self::auteurTitreDuNom(basename($livre['chemin']));
        $titre = self::texte($meta['titre'] ?? null)
            ?? self::texte($tags['album'] ?? null)
            ?? ($titreNom ?: self::titreDuNom(basename($livre['chemin'])));
        $auteur = self::texte($meta['auteur'] ?? null)
            ?? self::texte($tags['album_artist'] ?? null)
            ?? self::texte($tags['artist'] ?? null)
            ?? $auteurNom;
        $lecteur = self::texte($meta['lecteurs'] ?? null) ?? self::texte($tags['composer'] ?? null);
        // livre.json peut nommer les pistes (LibriVox : le titre de chaque section).
        if (isset($meta['pistes']) && is_array($meta['pistes']) && count($meta['pistes']) === count($pistes)) {
            foreach ($pistes as $i => &$p) {
                $nom = self::texte($meta['pistes'][$i] ?? null);
                if ($nom === null) continue;
                foreach ($chapitres as &$c) {
                    if ($c['piste'] === $i && $c['debut'] == 0.0 && $c['titre'] === $p['titre']) $c['titre'] = $nom;
                }
                unset($c);
                $p['titre'] = $nom;
            }
            unset($p);
        }
        $duree = (int)round(array_sum(array_column($pistes, 'duree')));

        // La pochette : une image du dossier (cover.jpg d'abord), sinon celle du fichier.
        $couverture = null;
        foreach (self::IMAGES as $prefere) {
            foreach ($livre['images'] as $nom => $image) {
                if (stripos($nom, $prefere) === 0) { $couverture = self::relatif($image, $base); break 2; }
            }
        }
        if ($couverture === null && $livre['images']) {
            $couverture = self::relatif(reset($livre['images']), $base);
        }
        @unlink(self::cacheCouverture($cle));
        if ($couverture === null && $couvertureIntegree !== null && self::extraireCouverture($couvertureIntegree, $cle)) {
            $couverture = 'cache:' . $cle;
        }

        $db->beginTransaction();
        try {
            $valeurs = [
                $chemin, mb_substr($titre, 0, 500), $auteur ? mb_substr($auteur, 0, 300) : null,
                $lecteur ? mb_substr($lecteur, 0, 300) : null, self::texte($meta['description'] ?? null),
                self::texte($meta['langue'] ?? null), $duree, $couverture,
                ($meta['source'] ?? null) === 'librivox' ? 'librivox' : 'fichiers',
                isset($meta['source_id']) ? (string)$meta['source_id'] : null, $signature,
            ];
            if ($idExistant > 0) {
                $db->prepare('UPDATE livres SET chemin=?, titre=?, auteur=?, lecteur=?, description=?, langue=?,
                    duree=?, couverture=?, source=?, source_id=?, signature=? WHERE id=?')
                    ->execute([...$valeurs, $idExistant]);
                $id = $idExistant;
                $db->prepare('DELETE FROM livre_pistes WHERE livre_id=?')->execute([$id]);
                $db->prepare('DELETE FROM livre_chapitres WHERE livre_id=?')->execute([$id]);
            } else {
                $db->prepare('INSERT INTO livres (chemin, titre, auteur, lecteur, description, langue, duree,
                    couverture, source, source_id, signature, user, cle) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)')
                    ->execute([...$valeurs, $user, $cle]);
                $id = (int)$db->lastInsertId();
            }
            $ip = $db->prepare('INSERT INTO livre_pistes (livre_id, rang, chemin, titre, duree) VALUES (?,?,?,?,?)');
            foreach ($pistes as $p) $ip->execute([$id, $p['rang'], $p['chemin'], mb_substr($p['titre'], 0, 500), $p['duree']]);
            $ic = $db->prepare('INSERT INTO livre_chapitres (livre_id, rang, piste, debut, fin, titre) VALUES (?,?,?,?,?,?)');
            foreach (array_values($chapitres) as $rang => $c) {
                $ic->execute([$id, $rang, $c['piste'], $c['debut'], $c['fin'], mb_substr((string)$c['titre'], 0, 500)]);
            }
            // Une progression au-delà de la nouvelle fin du livre revient au début de sa dernière piste.
            $db->prepare('UPDATE livre_progression SET piste = LEAST(piste, ?) WHERE livre_id = ?')
                ->execute([max(0, count($pistes) - 1), $id]);
            $db->commit();
        } catch (Throwable $e) {
            $db->rollBack();
            throw $e;
        }
    }

    /** ffprobe : durée, tags (en minuscules), chapitres, présence d'une image. */
    public static function sonder(string $fichier): array
    {
        $vide = ['duree' => 0.0, 'tags' => [], 'chapitres' => [], 'image' => false];
        $cmd = 'ffprobe -v error -print_format json -show_format -show_chapters -show_streams '
             . escapeshellarg($fichier) . ' 2>/dev/null';
        $j = json_decode((string)shell_exec($cmd), true);
        if (!is_array($j)) return $vide;
        $tags = array_change_key_case($j['format']['tags'] ?? [], CASE_LOWER);
        $chapitres = [];
        foreach ($j['chapters'] ?? [] as $i => $c) {
            $chapitres[] = [
                'debut' => (float)($c['start_time'] ?? 0),
                'fin' => isset($c['end_time']) ? (float)$c['end_time'] : null,
                'titre' => trim((string)($c['tags']['title'] ?? '')) ?: 'Chapitre ' . ($i + 1),
            ];
        }
        $image = false;
        foreach ($j['streams'] ?? [] as $s) {
            if (($s['codec_type'] ?? '') === 'video') { $image = true; break; }
        }
        return [
            'duree' => (float)($j['format']['duration'] ?? 0),
            'tags' => array_map('strval', $tags),
            'chapitres' => $chapitres,
            'image' => $image,
        ];
    }

    private static function extraireCouverture(string $fichier, string $cle): bool
    {
        $dest = self::cacheCouverture($cle);
        @mkdir(dirname($dest), 0775, true);
        $cmd = 'ffmpeg -v error -y -i ' . escapeshellarg($fichier)
             . ' -an -map 0:v:0 -frames:v 1 -vf "scale=\'min(800,iw)\':-2" ' . escapeshellarg($dest) . ' 2>/dev/null';
        shell_exec($cmd);
        return is_file($dest) && filesize($dest) > 0;
    }

    public static function cacheCouverture(string $cle): string
    {
        return AppConfig::getDataPath() . '/cache/livres/' . $cle . '.jpg';
    }

    // ── Lecture ─────────────────────────────────────────────────────────────

    /** Les livres d'une personne : en cours d'abord (le plus récent en tête), puis par titre. */
    public static function lister(string $user): array
    {
        self::assurerTables();
        $q = AppConfig::getDB()->prepare(
            'SELECT l.*, (SELECT COUNT(*) FROM livre_chapitres c WHERE c.livre_id = l.id) AS nb_chapitres,
                    (SELECT COUNT(*) FROM livre_pistes p WHERE p.livre_id = l.id) AS nb_pistes,
                    pr.piste AS p_piste, pr.position AS p_position, pr.vitesse AS p_vitesse,
                    pr.termine AS p_termine, pr.maj_le AS p_maj
             FROM livres l
             LEFT JOIN livre_progression pr ON pr.livre_id = l.id AND pr.user = l.user
             WHERE l.user = ?
             ORDER BY (pr.maj_le IS NOT NULL AND pr.termine = 0) DESC, pr.maj_le DESC, l.titre'
        );
        $q->execute([$user]);
        $livres = $q->fetchAll(PDO::FETCH_ASSOC);
        $avant = self::dureesAvant(array_column($livres, 'id'));
        return array_map(fn($l) => self::resume($l, $avant[(int)$l['id']] ?? []), $livres);
    }

    /** Ceux qu'on a commencés sans les finir : la carte « Reprendre ». */
    public static function enCours(string $user, int $max = 5): array
    {
        $tous = self::lister($user);
        $en = array_filter($tous, fn($l) => $l['progression'] !== null && !$l['progression']['termine']
            && ($l['progression']['position'] > 0 || $l['progression']['piste'] > 0));
        return array_slice(array_values($en), 0, $max);
    }

    public static function detail(string $user, int $id): ?array
    {
        self::assurerTables();
        $db = AppConfig::getDB();
        $q = $db->prepare(
            'SELECT l.*, (SELECT COUNT(*) FROM livre_chapitres c WHERE c.livre_id = l.id) AS nb_chapitres,
                    (SELECT COUNT(*) FROM livre_pistes p WHERE p.livre_id = l.id) AS nb_pistes,
                    pr.piste AS p_piste, pr.position AS p_position, pr.vitesse AS p_vitesse,
                    pr.termine AS p_termine, pr.maj_le AS p_maj
             FROM livres l
             LEFT JOIN livre_progression pr ON pr.livre_id = l.id AND pr.user = l.user
             WHERE l.user = ? AND l.id = ?'
        );
        $q->execute([$user, $id]);
        $l = $q->fetch(PDO::FETCH_ASSOC);
        if (!$l) return null;
        $avant = self::dureesAvant([$id])[$id] ?? [];
        $livre = self::resume($l, $avant);
        $livre['description'] = $l['description'];
        $p = $db->prepare('SELECT rang, chemin, titre, duree FROM livre_pistes WHERE livre_id = ? ORDER BY rang');
        $p->execute([$id]);
        $livre['pistes'] = array_map(fn($r) => [
            'rang' => (int)$r['rang'], 'chemin' => $r['chemin'], 'titre' => $r['titre'], 'duree' => (float)$r['duree'],
        ], $p->fetchAll(PDO::FETCH_ASSOC));
        // OHdio : chaque piste s'écoute chez Radio-Canada (HLS ; AAC entier pour le web).
        if ($l['source'] === 'ohdio') {
            require_once __DIR__ . '/Ohdio.php';
            $flux = Ohdio::flux(array_map(fn($p) => substr($p['chemin'], strlen('ohdio:')), $livre['pistes']));
            foreach ($livre['pistes'] as &$piste) {
                $f = $flux[substr($piste['chemin'], strlen('ohdio:'))] ?? null;
                $piste['url'] = $f['hls'] ?? null;
                $piste['url_web'] = $f['aac'] ?? null;
            }
            unset($piste);
        }
        $c = $db->prepare('SELECT rang, piste, debut, fin, titre FROM livre_chapitres WHERE livre_id = ? ORDER BY rang');
        $c->execute([$id]);
        $livre['chapitres'] = array_map(fn($r) => [
            'rang' => (int)$r['rang'], 'piste' => (int)$r['piste'], 'debut' => (float)$r['debut'],
            'fin' => $r['fin'] === null ? null : (float)$r['fin'], 'titre' => $r['titre'],
        ], $c->fetchAll(PDO::FETCH_ASSOC));
        return $livre;
    }

    /** La durée cumulée AVANT chaque piste, par livre : pour le pourcentage lu. */
    private static function dureesAvant(array $ids): array
    {
        if (!$ids) return [];
        $marques = implode(',', array_fill(0, count($ids), '?'));
        $q = AppConfig::getDB()->prepare("SELECT livre_id, rang, duree FROM livre_pistes WHERE livre_id IN ($marques) ORDER BY livre_id, rang");
        $q->execute(array_map('intval', $ids));
        $avant = [];
        $cumul = [];
        foreach ($q->fetchAll(PDO::FETCH_ASSOC) as $r) {
            $id = (int)$r['livre_id'];
            $avant[$id][(int)$r['rang']] = $cumul[$id] ?? 0.0;
            $cumul[$id] = ($cumul[$id] ?? 0.0) + (float)$r['duree'];
        }
        return $avant;
    }

    private static function resume(array $l, array $avant): array
    {
        $prog = null;
        if ($l['p_maj'] !== null) {
            $lu = ($avant[(int)$l['p_piste']] ?? 0.0) + (float)$l['p_position'];
            $prog = [
                'piste' => (int)$l['p_piste'],
                'position' => (float)$l['p_position'],
                'vitesse' => (float)$l['p_vitesse'],
                'termine' => (bool)$l['p_termine'],
                'lu' => round($lu),
                'pourcent' => (int)$l['duree'] > 0 ? min(100, (int)floor($lu * 100 / (int)$l['duree'])) : 0,
                'maj_le' => $l['p_maj'],
            ];
            if ($prog['termine']) $prog['pourcent'] = 100;
        }
        return [
            'id' => (int)$l['id'],
            'titre' => $l['titre'],
            'auteur' => $l['auteur'],
            'lecteur' => $l['lecteur'],
            'langue' => $l['langue'],
            'duree' => (int)$l['duree'],
            'nb_chapitres' => (int)$l['nb_chapitres'],
            'nb_pistes' => (int)$l['nb_pistes'],
            'source' => $l['source'],
            'source_id' => $l['source_id'],
            // Relative à la racine du serveur ; l'image demande la session (Bearer).
            // (OHdio : l'adresse publique de Radio-Canada, telle quelle.)
            'couverture' => !$l['couverture'] ? null : (str_starts_with((string)$l['couverture'], 'http')
                ? $l['couverture']
                : 'api/v2/livres.php?action=couverture&k=' . $l['cle'] . '&v=' . substr((string)$l['signature'], 0, 8)),
            'progression' => $prog,
        ];
    }

    public static function sauverProgression(string $user, int $id, int $piste, float $position,
                                             float $vitesse, bool $termine): bool
    {
        self::assurerTables();
        $db = AppConfig::getDB();
        $q = $db->prepare('SELECT (SELECT COUNT(*) FROM livre_pistes WHERE livre_id = l.id) FROM livres l WHERE l.id = ? AND l.user = ?');
        $q->execute([$id, $user]);
        $nb = $q->fetchColumn();
        if ($nb === false) return false;
        $piste = max(0, min($piste, max(0, (int)$nb - 1)));
        $vitesse = max(0.5, min(3.0, round($vitesse, 2)));
        $db->prepare('INSERT INTO livre_progression (user, livre_id, piste, position, vitesse, termine)
                      VALUES (?,?,?,?,?,?)
                      ON DUPLICATE KEY UPDATE piste=VALUES(piste), position=VALUES(position),
                          vitesse=VALUES(vitesse), termine=VALUES(termine), maj_le=NOW()')
            ->execute([$user, $id, $piste, max(0.0, $position), $vitesse, $termine ? 1 : 0]);
        return true;
    }

    /** « Recommencer » ou « marquer comme non lu ». */
    public static function oublierProgression(string $user, int $id): void
    {
        self::assurerTables();
        AppConfig::getDB()->prepare('DELETE FROM livre_progression WHERE user = ? AND livre_id = ?')->execute([$user, $id]);
    }

    /** La pochette d'un livre par sa clé : [chemin absolu, type] ou null. */
    public static function fichierCouverture(string $user, string $cle): ?array
    {
        if (!preg_match('/^[0-9a-f]{32}$/', $cle)) return null;
        self::assurerTables();
        $q = AppConfig::getDB()->prepare('SELECT user, couverture FROM livres WHERE cle = ? AND user = ? LIMIT 1');
        $q->execute([$cle, $user]);
        $r = $q->fetch(PDO::FETCH_ASSOC);
        if (!$r || !$r['couverture']) return null;
        if (str_starts_with($r['couverture'], 'cache:')) {
            $f = self::cacheCouverture($cle);
            return is_file($f) ? [$f, 'image/jpeg', null] : null;
        }
        $storage = StorageFactory::forUser($r['user']);
        $abs = rtrim($storage->getPathBase(), '/') . '/' . $r['couverture'];
        $type = match (strtolower(pathinfo($abs, PATHINFO_EXTENSION))) {
            'png' => 'image/png', 'webp' => 'image/webp', default => 'image/jpeg',
        };
        return [$abs, $type, $storage];
    }

    /** À qui appartient ce fichier de livre (stream.php) : le nom d'utilisateur ou null. */
    public static function proprietaire(string $cheminRelatif): ?string
    {
        try {
            self::assurerTables();
            $q = AppConfig::getDB()->prepare(
                'SELECT l.user FROM livre_pistes p JOIN livres l ON l.id = p.livre_id WHERE p.chemin = ? LIMIT 1');
            $q->execute([$cheminRelatif]);
            $u = $q->fetchColumn();
            return $u === false ? null : (string)$u;
        } catch (Throwable) {
            return null;
        }
    }

    /**
     * Retire un livre téléchargé de LibriVox : ses fichiers (pistes, cover.jpg,
     * livre.json), son dossier s'il est vide, son index. Un livre OHdio : son
     * entrée seulement (il n'a pas de fichiers). Les livres posés par la
     * personne (« fichiers ») ne sont jamais effacés d'ici.
     */
    public static function supprimerTelecharge(string $user, int $id): bool
    {
        self::assurerTables();
        $db = AppConfig::getDB();
        $q = $db->prepare("SELECT * FROM livres WHERE id = ? AND user = ? AND source IN ('librivox', 'ohdio')");
        $q->execute([$id, $user]);
        $l = $q->fetch(PDO::FETCH_ASSOC);
        if (!$l) return false;
        if ($l['source'] === 'ohdio') {
            $db->prepare('DELETE FROM livres WHERE id = ?')->execute([$id]);
            return true;
        }
        $storage = StorageFactory::forUser($user);
        $base = rtrim($storage->getPathBase(), '/');
        $dossier = $base . '/' . $l['chemin'];
        $p = $db->prepare('SELECT chemin FROM livre_pistes WHERE livre_id = ?');
        $p->execute([$id]);
        foreach ($p->fetchAll(PDO::FETCH_COLUMN) as $chemin) {
            $storage->deleteFile($base . '/' . $chemin);
        }
        foreach (['cover.jpg', 'livre.json'] as $nom) {
            if ($storage->isFile($dossier . '/' . $nom)) $storage->deleteFile($dossier . '/' . $nom);
        }
        if ($storage->isDir($dossier) && !$storage->listDir($dossier)) $storage->deleteDir($dossier);
        @unlink(self::cacheCouverture((string)$l['cle']));
        $db->prepare('DELETE FROM livres WHERE id = ?')->execute([$id]);
        return true;
    }

    // ── Outils ──────────────────────────────────────────────────────────────

    public static function estAudio(string $nom): bool
    {
        return in_array(strtolower(pathinfo($nom, PATHINFO_EXTENSION)), self::EXTENSIONS, true);
    }

    private static function relatif(string $abs, string $base): string
    {
        return str_starts_with($abs, $base . '/') ? substr($abs, strlen($base) + 1) : ltrim($abs, '/');
    }

    /** « 03 - Le départ.mp3 » → « Le départ » ; « chapitre_03 » reste lisible. */
    public static function titreDuNom(string $nom): string
    {
        $t = self::nettoyerTitre(str_replace('_', ' ', (string)preg_replace('/\.[a-z0-9]{2,4}$/i', '', $nom)));
        return $t !== '' ? $t : $nom;
    }

    /** « 01 - Dans lequel… » → « Dans lequel… » (le numéro de piste n'est pas un titre). */
    public static function nettoyerTitre(string $t): string
    {
        $sans = trim((string)preg_replace('/^\s*\d{1,4}\s*[-.)]?\s+(?=\S)|^\s*\d{1,4}\s*[-.)]\s*/u', '', $t));
        return $sans !== '' ? $sans : trim($t);
    }

    /** « Jules Verne - Le tour du monde » → [« Jules Verne », « Le tour du monde »]. */
    public static function auteurTitreDuNom(string $nom): array
    {
        $nom = preg_replace('/\.[a-z0-9]{2,4}$/i', '', $nom);
        if (preg_match('/^(.+?)\s+[-–—]\s+(.+)$/u', (string)$nom, $m)) return [trim($m[1]), trim($m[2])];
        return [null, trim((string)$nom)];
    }

    private static function texte($v): ?string
    {
        if (is_array($v)) $v = implode(', ', array_filter(array_map('strval', $v)));
        $v = trim((string)$v);
        return $v === '' ? null : $v;
    }
}
