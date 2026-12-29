<?php
/**
 * Gullify — DrumiFY : les notes de batterie des chansons (app du casque, ~/projets/batterie-vr)
 *
 * Le calcul (isoler la batterie, repérer les coups) demande un modèle de plusieurs gigaoctets : il ne vit pas
 * dans cette image. Un service à part, sur la maison, vient chercher les demandes ici par
 * `docker exec … php /app/scripts/batterie-file.php` et y rend ses résultats. Sans ce service, `moteur` est
 * faux et l'app ne montre pas le bouton.
 *
 * La base ne garde que la file et l'état ; les résultats sont dans data/batterie/<clé>/ : partie.json,
 * sans.mp3 (la chanson sans batterie), batteur.mp3 (la batterie seule). La musique n'est jamais touchée.
 * La clé vient du chemin du fichier : un rescan change les numéros des titres, pas les chemins.
 */
require_once __DIR__ . '/AppConfig.php';
require_once __DIR__ . '/Karaoke.php';

class Batterie
{
    /** Demandes en attente permises, toutes personnes confondues. */
    public const MAX_FILE = 30;
    /** Sans signe du service depuis ce temps, on dit qu'il n'y a pas de moteur. */
    private const SILENCE = 180;
    /** Au-delà, ce n'est plus une chanson. */
    private const MAX_DUREE = 1200;
    /** Durée du calcul, par seconde de musique (mesuré : 1,4). */
    private const RATIO = 1.5;
    /** Moins que ça, ce sont des bruits, pas une batterie. */
    private const MIN_NOTES = 10;
    private const PISTES = ['sans', 'batteur'];

    public static function assurerTable(PDO $db): void
    {
        $db->exec(self::TABLE);
    }

    /** La même que dans setup/schema.sql. */
    private const TABLE = "CREATE TABLE IF NOT EXISTS batterie_notes (
    cle CHAR(32) PRIMARY KEY,
    chemin VARCHAR(500) NOT NULL,
    fichier VARCHAR(1000) NOT NULL,
    etat ENUM('file','calcul','prete','vide','echec') NOT NULL DEFAULT 'file',
    duree INT NOT NULL DEFAULT 0,
    notes INT NOT NULL DEFAULT 0,
    essais TINYINT NOT NULL DEFAULT 0,
    mot VARCHAR(255) NULL,
    demande_le DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    debut_le DATETIME NULL,
    fini_le DATETIME NULL,
    KEY idx_etat (etat, demande_le),
    KEY idx_chemin (chemin)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4";

    public static function dir(): string
    {
        return AppConfig::getDataPath() . '/batterie';
    }

    public static function cle(string $fichier): string
    {
        return md5($fichier);
    }

    public static function dossier(string $cle): string
    {
        if (!preg_match('/^[0-9a-f]{32}$/', $cle)) throw new InvalidArgumentException('clé');
        return self::dir() . '/' . $cle;
    }

    // ── Le service donne signe de vie ────────────────────────────────────────

    public static function battre(): void
    {
        if (!is_dir(self::dir())) @mkdir(self::dir(), 0775, true);
        @touch(self::dir() . '/moteur');
    }

    public static function moteur(): bool
    {
        clearstatcache();
        return time() - (int)@filemtime(self::dir() . '/moteur') < self::SILENCE;
    }

    // ── Côté app ─────────────────────────────────────────────────────────────

    /** Le titre d'une personne, avec son fichier sur le disque ; null si ce n'est pas le sien. */
    public static function titre(PDO $db, string $user, int $id): ?array
    {
        $q = $db->prepare(self::SELECT . ' WHERE s.id = ? AND ar.user = ?');
        $q->execute([$id, $user]);
        return $q->fetch(PDO::FETCH_ASSOC) ?: null;
    }

    private const SELECT = 'SELECT s.id, s.title, s.duration, s.file_path, al.id AS album_id, ar.name AS artiste
        FROM songs s JOIN albums al ON s.album_id = al.id JOIN artists ar ON al.artist_id = ar.id';

    /** Les chansons demandées qui sont dans la bibliothèque de cette personne. */
    public static function liste(PDO $db, string $user): array
    {
        $lignes = $db->query('SELECT cle, chemin, etat, notes, duree, UNIX_TIMESTAMP(debut_le) AS debut FROM batterie_notes
            ORDER BY (etat = \'calcul\') DESC, demande_le, cle')->fetchAll(PDO::FETCH_ASSOC);
        if (!$lignes) return [];
        $titres = [];
        foreach (array_chunk(array_values(array_unique(array_column($lignes, 'chemin'))), 300) as $lot) {
            $q = $db->prepare(self::SELECT . ' WHERE ar.user = ? AND s.file_path IN (' . implode(',', array_fill(0, count($lot), '?')) . ')');
            $q->execute([$user, ...$lot]);
            foreach ($q as $t) $titres[$t['file_path']] ??= $t;
        }
        $avant = 0;
        $r = [];
        foreach ($lignes as $l) {
            $reste = null;
            if ($l['etat'] === 'calcul') {
                $reste = $avant = max(20, (int)round($l['duree'] * self::RATIO) - (time() - (int)$l['debut']));
            } elseif ($l['etat'] === 'file') {
                $reste = $avant += (int)round($l['duree'] * self::RATIO) + 10;
            }
            $t = $titres[$l['chemin']] ?? null;
            if (!$t) continue;
            $r[] = ['id' => (int)$t['id'], 'titre' => $t['title'], 'artiste' => $t['artiste'], 'duree' => (int)$t['duration'],
                'image' => 'serve_image.php?album_id=' . $t['album_id'], 'chemin' => $t['file_path'],
                'etat' => $l['etat'], 'reste' => $reste, 'notes' => (int)$l['notes']];
        }
        return $r;
    }

    /** Met un titre dans la file. Rend null, ou [code, message, http]. */
    public static function demander(PDO $db, string $user, int $id): ?array
    {
        $t = self::titre($db, $user, $id);
        if (!$t) return ['introuvable', 'Cette chanson n’est pas dans ta bibliothèque.', 404];
        if (!self::moteur()) return ['sans_moteur', 'Cette maison ne sait pas analyser la batterie.', 503];
        if ((int)$t['duration'] > self::MAX_DUREE) return ['trop_longue', 'Cette chanson est trop longue.', 400];
        $f = Karaoke::sourceFile($t['file_path']);
        if ($f === null) return ['introuvable', 'Le fichier de cette chanson est introuvable.', 404];
        $cle = self::cle($f);
        $q = $db->prepare('SELECT etat FROM batterie_notes WHERE cle = ?');
        $q->execute([$cle]);
        $etat = $q->fetchColumn();
        if ($etat !== false && $etat !== 'echec') return null;        // déjà faite, ou déjà demandée
        if ((int)$db->query("SELECT COUNT(*) FROM batterie_notes WHERE etat = 'file'")->fetchColumn() >= self::MAX_FILE) {
            return ['pleine', 'Trop de chansons attendent déjà. Réessaie plus tard.', 429];
        }
        $db->prepare("INSERT INTO batterie_notes (cle, chemin, fichier, duree) VALUES (?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE etat = 'file', essais = 0, demande_le = NOW(), debut_le = NULL, mot = NULL")
           ->execute([$cle, $t['file_path'], $f, (int)$t['duration']]);
        return null;
    }

    /** Un résultat de cette personne : le chemin de partie.json, sans.mp3 ou batteur.mp3, ou null. */
    public static function resultat(PDO $db, string $user, int $id, string $quoi): ?string
    {
        if ($quoi !== 'partie' && !in_array($quoi, self::PISTES, true)) return null;
        $t = self::titre($db, $user, $id);
        if (!$t) return null;
        $q = $db->prepare("SELECT cle FROM batterie_notes WHERE chemin = ? AND etat = 'prete'");
        $q->execute([$t['file_path']]);
        $cle = $q->fetchColumn();
        if ($cle === false) return null;
        $f = self::dossier($cle) . '/' . $quoi . ($quoi === 'partie' ? '.json' : '.mp3');
        return is_file($f) ? $f : null;
    }

    // ── Côté service (scripts/batterie-file.php) ─────────────────────────────

    /** Le service est seul et n'attend que les mains vides : ce qui est encore « en cours » a été coupé. Deux fois, et on abandonne. */
    public static function reprendre(PDO $db): void
    {
        $db->exec("UPDATE batterie_notes SET etat = IF(essais >= 2, 'echec', 'file'), debut_le = NULL WHERE etat = 'calcul'");
    }

    /** La prochaine demande, marquée « calcul » : [cle, fichier], ou null. */
    public static function prochaine(PDO $db): ?array
    {
        $l = $db->query("SELECT cle, fichier FROM batterie_notes WHERE etat = 'file' ORDER BY demande_le, cle LIMIT 1")->fetch(PDO::FETCH_ASSOC);
        if (!$l) return null;
        $q = $db->prepare("UPDATE batterie_notes SET etat = 'calcul', debut_le = NOW(), essais = essais + 1 WHERE cle = ? AND etat = 'file'");
        $q->execute([$l['cle']]);
        return $q->rowCount() ? $l : null;
    }

    /** Range ce que le service a déposé dans $source. Aucune note : la chanson n'a pas de batterie. */
    public static function finir(PDO $db, string $cle, string $source): string
    {
        $p = json_decode((string)@file_get_contents($source . '/partie.json'), true);
        $n = is_array($p['notes'] ?? null) ? count($p['notes']) : -1;
        if ($n >= 0 && $n < self::MIN_NOTES) $n = 0;
        if ($n < 0 || ($n && (!is_array($p['temps'] ?? null) || !(($p['duree'] ?? 0) > 0) || !(($p['bpm'] ?? 0) > 0)))) {
            self::echouer($db, $cle, 'partie illisible');
            return 'echec';
        }
        if ($n) {
            foreach (self::PISTES as $x) if (!@filesize("$source/$x.mp3")) { self::echouer($db, $cle, "$x manque"); return 'echec'; }
            $d = self::dossier($cle);
            if (!is_dir($d) && !@mkdir($d, 0775, true)) { self::echouer($db, $cle, 'dossier'); return 'echec'; }
            foreach (['sans.mp3', 'batteur.mp3', 'partie.json'] as $f) {
                if (!@copy("$source/$f", "$d/$f.neuf") || !@rename("$d/$f.neuf", "$d/$f")) { self::echouer($db, $cle, 'copie'); return 'echec'; }
            }
        }
        $etat = $n ? 'prete' : 'vide';
        $db->prepare('UPDATE batterie_notes SET etat = ?, notes = ?, mot = NULL, fini_le = NOW() WHERE cle = ?')->execute([$etat, $n, $cle]);
        return $etat;
    }

    public static function echouer(PDO $db, string $cle, string $mot): void
    {
        $db->prepare("UPDATE batterie_notes SET etat = 'echec', mot = ?, fini_le = NOW() WHERE cle = ?")->execute([mb_substr($mot, 0, 250), $cle]);
    }
}
