<?php
/**
 * Gullify — PianiFY : une partition en PDF devient une partition que l'app sait jouer (app ~/projets/pianify)
 *
 * Même chemin que DrumiFY (src/Batterie.php) : l'image ne convertit RIEN. Un service à part, sur la maison, vient
 * chercher les demandes par `docker exec … php /app/scripts/partitions-file.php` et y rend le résultat. Sans ce
 * service, `moteur` est faux et l'app le dit.
 *
 * data/partitions/<clé>/ : partition.pdf, effacé dès la conversion finie, puis 1.mxl, 2.mxl… (un par morceau du PDF).
 * Rien ne reste ici : l'app vient prendre le résultat et l'efface ; ce qu'on oublie part après GARDE jours.
 */
require_once __DIR__ . '/AppConfig.php';

class Partitions
{
    /** Le plus gros PDF accepté, en octets. */
    public const MAX_OCTETS = 20_000_000;
    /** Demandes en attente permises : par personne, et en tout. */
    public const MAX_PERSONNE = 5;
    public const MAX_FILE = 30;
    /** Morceaux gardés d'un même PDF. */
    private const MAX_MORCEAUX = 30;
    private const GARDE = 30;
    /** Sans signe du service depuis ce temps, on dit qu'il n'y a pas de moteur. */
    private const SILENCE = 180;

    /** La même que dans setup/schema.sql. */
    private const TABLE = "CREATE TABLE IF NOT EXISTS partitions_pdf (
    cle CHAR(32) PRIMARY KEY,
    user VARCHAR(100) NOT NULL,
    nom VARCHAR(200) NOT NULL,
    etat ENUM('file','calcul','prete','echec') NOT NULL DEFAULT 'file',
    morceaux INT NOT NULL DEFAULT 0,
    essais TINYINT NOT NULL DEFAULT 0,
    mot VARCHAR(255) NULL,
    demande_le DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    KEY idx_etat (etat, demande_le),
    KEY idx_user (user)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4";

    public static function assurerTable(PDO $db): void
    {
        $db->exec(self::TABLE);
    }

    public static function dir(): string
    {
        return AppConfig::getDataPath() . '/partitions';
    }

    public static function dossier(string $cle): string
    {
        if (!preg_match('/^[0-9a-f]{32}$/', $cle)) throw new InvalidArgumentException('clé');
        return self::dir() . '/' . $cle;
    }

    private static function vider(string $cle): void
    {
        $d = self::dossier($cle);
        foreach (glob("$d/*") ?: [] as $f) @unlink($f);
        @rmdir($d);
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

    public static function liste(PDO $db, string $user): array
    {
        $q = $db->prepare('SELECT cle, nom, etat, morceaux, mot FROM partitions_pdf WHERE user = ? ORDER BY demande_le, cle');
        $q->execute([$user]);
        return array_map(fn($l) => ['morceaux' => (int)$l['morceaux']] + $l, $q->fetchAll(PDO::FETCH_ASSOC));
    }

    /** Reçoit un PDF et le met dans la file. Rend sa clé, ou [code, message, http]. */
    public static function demander(PDO $db, string $user, string $nom, string $source): string|array
    {
        if (!self::moteur()) return ['sans_moteur', 'Cette maison ne sait pas lire les partitions en PDF.', 503];
        $compte = $db->prepare("SELECT COUNT(*) AS tous, COALESCE(SUM(user = ?), 0) AS siens FROM partitions_pdf WHERE etat IN ('file', 'calcul')");
        $compte->execute([$user]);
        $n = $compte->fetch(PDO::FETCH_ASSOC);
        if ($n['siens'] >= self::MAX_PERSONNE || $n['tous'] >= self::MAX_FILE) return ['pleine', 'Trop de partitions attendent déjà. Réessaie dans quelques minutes.', 429];
        $cle = bin2hex(random_bytes(16));
        $d = self::dossier($cle);
        if (!is_dir($d) && !@mkdir($d, 0775, true)) return ['disque', 'La maison n’a pas pu garder ce fichier.', 500];
        $de = @fopen($source, 'rb');
        $vers = @fopen("$d/partition.pdf", 'wb');
        $taille = $de && $vers ? stream_copy_to_stream($de, $vers, self::MAX_OCTETS + 1) : false;
        if ($de) fclose($de);
        $ecrit = $vers && fclose($vers);
        $refus = match (true) {
            $taille === false || !$ecrit => ['disque', 'La maison n’a pas pu garder ce fichier.', 500],
            $taille > self::MAX_OCTETS => ['trop_gros', 'Ce PDF est trop gros (20 Mo au plus).', 413],
            !str_contains((string)file_get_contents("$d/partition.pdf", false, null, 0, 1024), '%PDF-') => ['pas_pdf', 'Ce fichier n’est pas un PDF.', 400],
            default => null,
        };
        if ($refus) { self::vider($cle); return $refus; }
        $nom = trim(preg_replace('/[\x00-\x1f\x7f]+/u', ' ', mb_scrub($nom)));
        $db->prepare('INSERT INTO partitions_pdf (cle, user, nom) VALUES (?, ?, ?)')->execute([$cle, $user, mb_substr($nom, 0, 200) ?: 'Partition']);
        return $cle;
    }

    /** Le morceau n d'une partition prête de cette personne, ou null. */
    public static function resultat(PDO $db, string $user, string $cle, int $n): ?string
    {
        $q = $db->prepare("SELECT morceaux FROM partitions_pdf WHERE cle = ? AND user = ? AND etat = 'prete'");
        $q->execute([$cle, $user]);
        if ($n < 1 || $n > (int)$q->fetchColumn()) return null;
        $f = self::dossier($cle) . "/$n.mxl";
        return is_file($f) ? $f : null;
    }

    /** L'app a tout pris, ou la personne n'en veut plus. */
    public static function retirer(PDO $db, string $user, string $cle): void
    {
        $q = $db->prepare('DELETE FROM partitions_pdf WHERE cle = ? AND user = ?');
        $q->execute([$cle, $user]);
        if ($q->rowCount()) self::vider($cle);
    }

    // ── Côté service (scripts/partitions-file.php) ───────────────────────────

    /** Le service est seul et n'attend que les mains vides : ce qui est encore « en cours » a été coupé. Deux fois, et on abandonne. */
    public static function reprendre(PDO $db): void
    {
        foreach ($db->query("SELECT cle FROM partitions_pdf WHERE etat = 'calcul' AND essais >= 2")->fetchAll(PDO::FETCH_COLUMN) as $cle) self::echouer($db, $cle, 'coupe');
        $db->exec("UPDATE partitions_pdf SET etat = 'file' WHERE etat = 'calcul'");
        self::balayer($db);
    }

    /** Efface ce que personne n'est venu prendre, et les dossiers sans demande (compte supprimé). */
    private static function balayer(PDO $db): void
    {
        $db->exec("DELETE FROM partitions_pdf WHERE etat IN ('prete', 'echec') AND demande_le < NOW() - INTERVAL " . self::GARDE . ' DAY');
        $la = array_flip($db->query('SELECT cle FROM partitions_pdf')->fetchAll(PDO::FETCH_COLUMN));
        foreach (glob(self::dir() . '/*', GLOB_ONLYDIR) ?: [] as $d) {
            $cle = basename($d);
            // Une heure de grâce : un envoi en cours a son dossier avant sa ligne.
            if (preg_match('/^[0-9a-f]{32}$/', $cle) && !isset($la[$cle]) && time() - (int)@filemtime($d) > 3600) self::vider($cle);
        }
    }

    /** La prochaine demande, marquée « calcul » : [cle, fichier], ou null. */
    public static function prochaine(PDO $db): ?array
    {
        $cle = $db->query("SELECT cle FROM partitions_pdf WHERE etat = 'file' ORDER BY demande_le, cle LIMIT 1")->fetchColumn();
        if ($cle === false) return null;
        $q = $db->prepare("UPDATE partitions_pdf SET etat = 'calcul', essais = essais + 1 WHERE cle = ? AND etat = 'file'");
        $q->execute([$cle]);
        return $q->rowCount() ? ['cle' => $cle, 'fichier' => self::dossier($cle) . '/partition.pdf'] : null;
    }

    /** Range les .mxl que le service a déposés dans $source, dans l'ordre des noms. Aucun : ce PDF n'est pas une partition lisible. */
    public static function finir(PDO $db, string $cle, string $source): string
    {
        $q = $db->prepare("SELECT 1 FROM partitions_pdf WHERE cle = ? AND etat = 'calcul'");
        $q->execute([$cle]);
        if (!$q->fetchColumn()) return 'retiree';                       // la personne n'en veut plus
        $l = array_filter(glob($source . '/*.mxl') ?: [], fn($f) => file_get_contents($f, false, null, 0, 2) === 'PK');
        natsort($l);
        $l = array_slice(array_values($l), 0, self::MAX_MORCEAUX);
        if (!$l) { self::echouer($db, $cle, 'illisible'); return 'echec'; }
        $d = self::dossier($cle);
        foreach ($l as $i => $f) if (!@copy($f, $d . '/' . ($i + 1) . '.mxl')) { self::echouer($db, $cle, 'copie'); return 'echec'; }
        @unlink("$d/partition.pdf");
        $db->prepare("UPDATE partitions_pdf SET etat = 'prete', morceaux = ?, mot = NULL WHERE cle = ?")->execute([count($l), $cle]);
        return 'prete';
    }

    /** $mot : illisible (pas de musique trouvée), long (temps dépassé), coupe, copie, panne. */
    public static function echouer(PDO $db, string $cle, string $mot): void
    {
        $db->prepare("UPDATE partitions_pdf SET etat = 'echec', mot = ? WHERE cle = ?")->execute([mb_substr($mot, 0, 250), $cle]);
        self::vider($cle);
    }
}
