<?php
/**
 * Gullify — PianiFY : les chansons d'une personne, pour les retrouver sur ses autres appareils (app ~/projets/pianify)
 *
 * Le fichier d'origine (MIDI ou MusicXML) est gardé tel quel, en base : il part avec le compte et avec les sauvegardes.
 * L'identifiant vient de l'appareil. Une chanson retirée laisse sa ligne, vide (retiree_le) : c'est ainsi que les autres
 * appareils apprennent qu'il faut la retirer aussi. Un appareil n'efface JAMAIS une chanson seulement parce qu'elle manque ici.
 */
require_once __DIR__ . '/AppConfig.php';

class Chansons
{
    /** Le plus gros fichier accepté, en octets (max_allowed_packet : 16 Mo sur MariaDB). */
    public const MAX_OCTETS = 8_000_000;
    public const MAX_PERSONNE = 500;

    /** La même que dans setup/schema.sql. */
    private const TABLE = "CREATE TABLE IF NOT EXISTS pianify_chansons (
    user VARCHAR(100) NOT NULL,
    id VARCHAR(40) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    nom VARCHAR(200) NOT NULL,
    pdf TINYINT(1) NOT NULL DEFAULT 0,
    ajout BIGINT NOT NULL,
    contenu MEDIUMBLOB NULL,
    retiree_le DATETIME NULL,
    PRIMARY KEY (user, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4";

    public static function assurerTable(PDO $db): void
    {
        $db->exec(self::TABLE);
    }

    public static function liste(PDO $db, string $user): array
    {
        $q = $db->prepare('SELECT id, nom, pdf, ajout, retiree_le IS NOT NULL AS retiree FROM pianify_chansons WHERE user = ? ORDER BY ajout DESC, id');
        $q->execute([$user]);
        $chansons = $retirees = [];
        foreach ($q->fetchAll(PDO::FETCH_ASSOC) as $l) {
            if ($l['retiree']) $retirees[] = $l['id'];
            else $chansons[] = ['id' => $l['id'], 'nom' => $l['nom'], 'pdf' => (bool)$l['pdf'], 'ajout' => (int)$l['ajout']];
        }
        return ['chansons' => $chansons, 'retirees' => $retirees];
    }

    /** Range une chanson. Déjà là, ou déjà retirée : rien ne change. Rend null, ou [code, message, http]. */
    public static function ajouter(PDO $db, string $user, string $id, string $nom, bool $pdf, int $ajout, string $contenu): ?array
    {
        if (!preg_match('/^[A-Za-z0-9_-]{4,40}$/', $id)) return ['id', 'Identifiant invalide.', 400];
        if ($contenu === '') return ['vide', 'Ce fichier est vide.', 400];
        if (strlen($contenu) > self::MAX_OCTETS) return ['trop_gros', 'Cette chanson est trop grosse (8 Mo au plus).', 413];
        $q = $db->prepare('SELECT COUNT(*) AS n, COALESCE(SUM(id = ?), 0) AS la FROM pianify_chansons WHERE user = ? AND (retiree_le IS NULL OR id = ?)');
        $q->execute([$id, $user, $id]);
        $n = $q->fetch(PDO::FETCH_ASSOC);
        if ($n['la']) return null;
        if ($n['n'] >= self::MAX_PERSONNE) return ['pleine', 'Ta maison garde déjà ' . self::MAX_PERSONNE . ' chansons.', 409];
        $nom = trim(preg_replace('/[\x00-\x1f\x7f]+/u', ' ', mb_scrub($nom)));
        $q = $db->prepare('INSERT IGNORE INTO pianify_chansons (user, id, nom, pdf, ajout, contenu) VALUES (?, ?, ?, ?, ?, ?)');
        $q->execute([$user, $id, mb_substr($nom, 0, 200) ?: 'Sans titre', (int)$pdf, max(0, $ajout), $contenu]);
        return null;
    }

    public static function fichier(PDO $db, string $user, string $id): ?string
    {
        $q = $db->prepare('SELECT contenu FROM pianify_chansons WHERE user = ? AND id = ? AND retiree_le IS NULL');
        $q->execute([$user, $id]);
        $c = $q->fetchColumn();
        return is_string($c) ? $c : null;
    }

    public static function retirer(PDO $db, string $user, string $id): void
    {
        $db->prepare("UPDATE pianify_chansons SET contenu = NULL, nom = '', retiree_le = NOW() WHERE user = ? AND id = ? AND retiree_le IS NULL")->execute([$user, $id]);
    }
}
