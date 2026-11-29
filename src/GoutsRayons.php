<?php
/**
 * Pour toi — les rayons de l'accueil, bâtis la nuit (scripts/analyser-gouts.php).
 *
 *  - mix       Les « Daily Mix » : les artistes aimés regroupés par affinité
 *              (propagation d'étiquettes sur le graphe des voisins), un mix par
 *              groupe, coupé en deux si deux origines s'y mêlent (Québec /
 *              France) ; puis jusqu'à trois mix de STYLE (« ska ») avec tous
 *              les artistes qui portent l'étiquette. Moins de la moitié de
 *              connu, trois titres par artiste au plus, et ce qu'on a entendu
 *              depuis trois semaines ou vu dans le mix d'hier recule.
 *  - decouvertes  « Découvertes de la semaine » : jamais écoutés, chez des
 *              artistes proches de ce qu'on aime — refaites chaque lundi.
 *  - boucle    « En boucle » : ce qui tourne le plus depuis 30 jours.
 *  - oubliees  « Perles oubliées » : aimés, puis plus entendus depuis 30 jours.
 *  - moment    « Ton mix du matin / de l'après-midi / du soir / de la nuit » :
 *              ce qu'on écoute à cette heure-là (la daylist de Spotify).
 *  - ailleurs  Des artistes ABSENTS de la bibliothèque, que le monde associe à
 *              ce qu'on aime : à écouter sur YouTube, à télécharger.
 */
require_once __DIR__ . '/Gouts.php';
require_once __DIR__ . '/GoutsRadio.php';
require_once __DIR__ . '/GoutsSources.php';
require_once __DIR__ . '/TrackArtist.php';
require_once __DIR__ . '/ImageUrl.php';
require_once __DIR__ . '/Origine.php';

class GoutsRayons
{
    public const MOMENTS = [
        'matin' => [5, 11, 'Ton mix du matin'],
        'apres_midi' => [11, 17, 'Ton mix de l\'après-midi'],
        'soir' => [17, 22, 'Ton mix du soir'],
        'nuit' => [22, 5, 'Ton mix de la nuit'],
    ];

    /** Étiquettes trop larges pour nommer un mix. */
    public const TAGS_LARGES = ['rock', 'pop', 'alternative', 'indie', 'canadian', 'american', 'british',
        'french', 'male vocalists', 'female vocalists', 'usa', 'canada', 'english', 'swedish', 'german',
        'australian', 'californian', 'singer songwriter', 'favorite songs'];

    /** Étiquettes de langue : dans un mix d'une scène, le lieu dit mieux (« Mix France »). */
    public const TAGS_LANGUE = ['francophone', 'french', 'chanson', 'chanson francophone', 'francais', 'anglophone'];

    /**
     * @param bool $reseau false : sans appel au dehors (photos d'artistes,
     *                     modèle de langue) — l'analyse faite à la volée par l'API.
     * @return array<string, int> nombre de rayons par type
     */
    public static function construire(PDO $db, string $user, bool $reseau = true): array
    {
        Gouts::assurerTables($db);
        $affArt = Gouts::affinitesArtistes($db, $user);
        $affTit = Gouts::affinitesTitres($db, $user);
        $voisins = Gouts::voisins($db, $user);
        $rejets = Gouts::rejets($db, $user);
        $noms = self::nomsArtistes($db, $user);
        $rayons = [];
        // Ce qui est dans les mix d'hier recule : un mix se renouvelle chaque
        // nuit au lieu de resservir les mêmes favoris.
        $ctx = ['deja' => self::titresDejaProposes($db, $user)] + self::profilArtistes($db, $user, $noms);
        // Les artistes qu'on vient d'entendre beaucoup (ou servis hier) se
        // reposent : un mix tourne aussi sur ses ARTISTES, pas seulement ses titres.
        $ctx['fatigue'] = self::fatigue($db, $user, $ctx['deja']);
        $ctx['servis'] = []; // artiste => titres déjà placés cette nuit, tous mix confondus

        foreach (self::mixes($db, $user, $affArt, $affTit, $voisins, $rejets, $noms, $ctx) as $i => $m) {
            $rayons[] = ['type' => 'mix', 'rang' => $i] + $m;
        }
        // Les découvertes ne changent qu'une fois par semaine (le lundi), ou
        // quand on a tout écouté.
        $q = $db->prepare("SELECT contenu, UNIX_TIMESTAMP(cree_le) t, titre, sous_titre FROM gouts_rayons WHERE user = ? AND type = 'decouvertes'");
        $q->execute([$user]);
        $ancien = $q->fetch(PDO::FETCH_ASSOC);
        $lundi = strtotime('monday this week');
        $garder = $ancien && (int)$ancien['t'] >= $lundi;
        if ($garder) {
            $c = json_decode($ancien['contenu'], true) ?: [];
            $restants = array_filter($c['titres'] ?? [], fn($t) => !isset($affTit[$t['id']]));
            if (count($restants) < 5) $garder = false;
        }
        if ($garder) {
            $rayons[] = ['type' => 'decouvertes', 'rang' => 0, 'titre' => $ancien['titre'], 'sous_titre' => $ancien['sous_titre'],
                         'contenu' => json_decode($ancien['contenu'], true)];
        } elseif ($d = self::decouvertes($db, $user, $affArt, $affTit, $voisins, $rejets, $noms)) {
            $rayons[] = ['type' => 'decouvertes', 'rang' => 0] + $d;
        }
        if ($b = self::enBoucle($db, $user)) $rayons[] = ['type' => 'boucle', 'rang' => 0] + $b;
        if ($o = self::oubliees($affTit, $rejets)) $rayons[] = ['type' => 'oubliees', 'rang' => 0] + $o;
        foreach (self::MOMENTS as $cle => $m) {
            if ($r = self::moment($db, $user, $cle, $affArt, $affTit, $voisins, $rejets, $noms, $ctx)) {
                $rayons[] = ['type' => 'moment', 'rang' => 0, 'titre' => $m[2]] + $r + ['moment' => $cle];
            }
        }
        if ($a = self::ailleurs($db, $user, $affArt, $noms, $reseau)) $rayons[] = ['type' => 'ailleurs', 'rang' => 0] + $a;

        if ($reseau) {
            self::nommerParIa($rayons, $db, $user, $noms, $affArt);
        } else {
            // Sans le modèle, on garde les noms qu'il avait donnés la nuit.
            self::garderNomsIa($rayons, $db, $user);
        }

        $db->beginTransaction();
        try {
            $db->prepare('DELETE FROM gouts_rayons WHERE user = ?')->execute([$user]);
            $ins = $db->prepare('INSERT INTO gouts_rayons (user, type, rang, titre, sous_titre, contenu) VALUES (?, ?, ?, ?, ?, ?)');
            $compte = [];
            foreach ($rayons as $r) {
                $contenu = $r['contenu'];
                if (isset($r['moment'])) $contenu['moment'] = $r['moment'];
                $ins->execute([$user, $r['type'], $r['rang'], mb_substr($r['titre'], 0, 120),
                    $r['sous_titre'] !== null ? mb_substr($r['sous_titre'], 0, 255) : null,
                    json_encode($contenu, JSON_UNESCAPED_UNICODE)]);
                $compte[$r['type']] = ($compte[$r['type']] ?? 0) + 1;
            }
            $db->commit();
        } catch (Throwable $e) {
            $db->rollBack();
            throw $e;
        }
        return $compte;
    }

    private static function nomsArtistes(PDO $db, string $user): array
    {
        $q = $db->prepare('SELECT id, name FROM artists WHERE user = ?');
        $q->execute([$user]);
        $out = [];
        foreach ($q->fetchAll(PDO::FETCH_ASSOC) as $r) {
            if (!Gouts::artisteVide((string)$r['name'])) $out[(int)$r['id']] = $r['name'];
        }
        return $out;
    }

    /** Les titres des mix et mix du moment actuels : id => true. */
    private static function titresDejaProposes(PDO $db, string $user): array
    {
        $q = $db->prepare("SELECT contenu FROM gouts_rayons WHERE user = ? AND type IN ('mix', 'moment')");
        $q->execute([$user]);
        $out = [];
        foreach ($q->fetchAll(PDO::FETCH_COLUMN) as $c) {
            foreach ((json_decode((string)$c, true) ?: [])['titres'] ?? [] as $t) $out[(int)$t['id']] = true;
        }
        return $out;
    }

    /**
     * Ce qu'on sait de chaque artiste de la bibliothèque : son origine
     * (`artists.origine`, Québec, France…), et ses « traits » — genres
     * enregistrés et étiquettes Last.fm marquées — qui disent s'il est doux
     * ou intense.
     *
     * @return array{origines: array<int, string>, intenses: array<int, true>, tags: array<string, array<string, float>>, cles: array<int, string>}
     */
    private static function profilArtistes(PDO $db, string $user, array $noms): array
    {
        $origines = [];
        $traits = [];
        $q = $db->prepare('SELECT id, origine, genre FROM artists WHERE user = ?');
        $q->execute([$user]);
        foreach ($q->fetchAll(PDO::FETCH_ASSOC) as $r) {
            $id = (int)$r['id'];
            if (!empty($r['origine'])) $origines[$id] = (string)$r['origine'];
            if (($g = Gouts::genreCle((string)$r['genre'])) !== '') $traits[$id][$g] = true;
        }
        try {
            $q = $db->prepare('SELECT ag.artist_id, ag.genre FROM artiste_genres ag JOIN artists a ON a.id = ag.artist_id WHERE a.user = ?');
            $q->execute([$user]);
            foreach ($q->fetchAll(PDO::FETCH_ASSOC) as $r) {
                if (($g = Gouts::genreCle((string)$r['genre'])) !== '') $traits[(int)$r['artist_id']][$g] = true;
            }
        } catch (PDOException $e) {
            // Base d'avant les genres multiples : le genre principal suffit.
        }
        $cles = [];
        foreach ($noms as $id => $nom) $cles[$id] = Gouts::cle($nom);
        $tags = Gouts::tagsDe($db, array_values($cles));
        foreach ($cles as $id => $cle) {
            foreach ($tags[$cle] ?? [] as $t => $p) if ($p >= 0.4) $traits[$id][$t] = true;
        }
        $intenses = [];
        foreach ($traits as $id => $ts) {
            foreach (array_keys($ts) as $t) {
                if (self::intense((string)$t)) { $intenses[$id] = true; break; }
            }
        }
        return ['origines' => $origines, 'intenses' => $intenses, 'tags' => $tags, 'cles' => $cles];
    }

    /** Un genre ou une étiquette qu'on n'entend pas au réveil. */
    public static function intense(string $trait): bool
    {
        $t = Gouts::sansAccents(mb_strtolower($trait, 'UTF-8'));
        return (bool)preg_match('/metal|hardcore|grind|thrash|punk|screamo|core$|dubstep|drum (and|n|&) bass|industrial|noise|crust|oi!?$/', $t);
    }

    /** L'origine que dit une étiquette seule (« quebecois » → Québec), ou null. */
    public static function origineDuTag(string $tag): ?string
    {
        return Origine::depuisTags([['name' => $tag, 'count' => 1]]);
    }

    /**
     * Les scènes qu'un mix ne mélange pas : Last.fm rapproche le Québec, l'Acadie
     * et la France parce qu'ils partagent la langue, alors que ce sont des
     * mondes à part. Le reste (États-Unis, Royaume-Uni, Scandinavie…) ne coupe
     * rien : du skate punk suédois et californien vont ensemble.
     */
    public const SCENES = ['Québec' => 'Québec', 'Acadie' => 'Acadie',
                           'France' => 'France', 'Belgique' => 'France', 'Suisse' => 'France'];

    /**
     * Un artiste d'origine $art va-t-il dans un mix de $lieu ? « Canada » est
     * ambigu (Last.fm dit « canadian » de bien des groupes du Québec et
     * d'Acadie) : il passe dans un mix du Québec ou d'Acadie. Sans origine :
     * $inconnuOk décide.
     */
    public static function memeLieu(?string $art, string $lieu, bool $inconnuOk): bool
    {
        if ($art === null) return $inconnuOk;
        $scene = self::SCENES[$lieu] ?? $lieu;
        if ((self::SCENES[$art] ?? $art) === $scene) return true;
        return $art === Origine::CANADA && in_array($scene, ['Québec', 'Acadie'], true);
    }

    /**
     * Un groupe qui compte au moins trois artistes d'une scène (Québec, Acadie,
     * France) devient un mix par scène. Les artistes sans origine, ou du
     * « Canada », suivent leur plus proche voisin ; ceux d'ailleurs (punk
     * américain dans un groupe surtout québécois) forment leur propre mix s'ils
     * sont au moins cinq, sinon le quittent — ils ont leurs mix de style.
     *
     * @return array{0: array<string, int[]>, 1: array<string, string>} groupes, scène imposée par groupe
     */
    private static function separerParOrigine(array $groupes, array $origines, array $voisins): array
    {
        $out = [];
        $imposee = [];
        foreach ($groupes as $l => $membres) {
            $parScene = [];
            foreach ($membres as $a) {
                $sc = self::SCENES[$origines[$a] ?? ''] ?? null;
                if ($sc !== null) $parScene[$sc][] = $a;
            }
            $grandes = array_filter($parScene, fn($g) => count($g) >= 3);
            // Une seule scène et rien d'autre de connu : le groupe est déjà pur.
            $autres = array_filter($membres, fn($a) => isset($origines[$a]) && $origines[$a] !== Origine::CANADA
                                                   && !isset(self::SCENES[$origines[$a]]));
            $petites = array_diff(array_keys($parScene), array_keys($grandes));
            if ($grandes === [] || (count($grandes) === 1 && $autres === [] && $petites === [])) { $out[$l] = $membres; continue; }
            foreach ($grandes as $sc => $g) { $out["$l:$sc"] = $g; $imposee["$l:$sc"] = $sc; }
            $reste = [];
            foreach ($membres as $a) {
                $o = $origines[$a] ?? null;
                if ($o !== null && isset($grandes[self::SCENES[$o] ?? ''])) continue;
                if ($o !== null && $o !== Origine::CANADA) {
                    if (!isset(self::SCENES[$o])) $reste[] = $a;
                    continue; // une petite scène (deux Français parmi le Québec) : ni l'un ni l'autre
                }
                $mieux = null;
                $s = 0.0;
                foreach ($grandes as $sc => $g) {
                    if (!self::memeLieu($o, $sc, true)) continue;
                    foreach ($g as $m) {
                        $v = $voisins[$a][$m] ?? 0;
                        if ($v > $s) { $s = $v; $mieux = $sc; }
                    }
                }
                if ($mieux !== null) $out["$l:$mieux"][] = $a;
                else $reste[] = $a;
            }
            if (count($reste) >= 5) $out["$l:"] = $reste;
        }
        return [$out, $imposee];
    }

    // ── Les mix quotidiens ──────────────────────────────────────────────

    private static function mixes(PDO $db, string $user, array $affArt, array $affTit, array $voisins, array $rejets, array $noms, array &$ctx): array
    {
        $aimes = array_filter($affArt, fn($s, $a) => $s > 0.08 && !isset($rejets['artist'][$a]) && isset($noms[$a]),
            ARRAY_FILTER_USE_BOTH);
        arsort($aimes);
        $aimes = array_slice($aimes, 0, 90, true);
        if (count($aimes) < 3) return [];

        // Propagation d'étiquettes : chaque artiste prend le groupe que ses
        // voisins aimés tirent le plus fort.
        $label = [];
        foreach ($aimes as $a => $_) $label[$a] = $a;
        $ordre = array_keys($aimes);
        for ($tour = 0; $tour < 12; $tour++) {
            shuffle($ordre);
            $change = false;
            foreach ($ordre as $a) {
                $votes = [$label[$a] => 0.35 * $aimes[$a]];
                foreach ($voisins[$a] ?? [] as $v => $s) {
                    if (!isset($aimes[$v])) continue;
                    $votes[$label[$v]] = ($votes[$label[$v]] ?? 0) + $s * (0.5 + $aimes[$v]);
                }
                arsort($votes);
                $nouveau = array_key_first($votes);
                if ($nouveau !== $label[$a]) { $label[$a] = $nouveau; $change = true; }
            }
            if (!$change) break;
        }
        $groupes = [];
        foreach ($label as $a => $l) $groupes[$l][] = $a;
        // Les isolés rejoignent le groupe de leur meilleur voisin, sinon un
        // groupe « par genre » de la bibliothèque.
        $poidsGroupe = fn(array $g) => array_sum(array_map(fn($a) => $aimes[$a], $g));
        uasort($groupes, fn($x, $y) => $poidsGroupe($y) <=> $poidsGroupe($x));
        $gros = array_filter($groupes, fn($g) => count($g) >= 3);
        if ($gros === []) $gros = [array_key_first($groupes) => array_merge(...array_values($groupes))];
        foreach ($groupes as $l => $g) {
            if (isset($gros[$l])) continue;
            foreach ($g as $a) {
                $mieux = null;
                $s = 0;
                foreach ($gros as $gl => $membres) {
                    foreach ($membres as $m) {
                        $v = $voisins[$a][$m] ?? 0;
                        if ($v > $s) { $s = $v; $mieux = $gl; }
                    }
                }
                if ($mieux !== null) $gros[$mieux][] = $a;
            }
        }
        uasort($gros, fn($x, $y) => $poidsGroupe($y) <=> $poidsGroupe($x));
        $gros = array_slice($gros, 0, 6, true);
        // Le Québec et la France ne partagent plus un mix : la provenance
        // enregistrée tranche là où Last.fm les rapproche (même langue).
        [$gros, $imposee] = self::separerParOrigine($gros, $ctx['origines'], $voisins);
        $gros = array_slice($gros, 0, 6, true);

        $cles = $ctx['cles'];
        $tags = $ctx['tags'];
        $dejaNommes = [];
        $mixes = [];
        $membresDesMix = [];
        foreach ($gros as $l => $membres) {
            $membres = array_values(array_filter($membres, fn($a) => isset($aimes[$a])));
            if ($membres === []) continue;
            usort($membres, fn($x, $y) => $aimes[$y] <=> $aimes[$x]);
            $origine = $imposee[$l] ?? null;
            $tag = self::tagDuGroupe($membres, $aimes, $cles, $tags, $dejaNommes, $origine);
            // Un mix qui porte le nom d'un lieu (« Québécois », « Chanson
            // française ») ne garde que les artistes de ce lieu.
            if ($origine === null && $tag !== null && ($o = self::origineDuTag($tag)) !== null) {
                $restent = array_values(array_filter($membres, fn($a) => self::memeLieu($ctx['origines'][$a] ?? null, $o, true)));
                if (count($restent) >= 2) {
                    $membres = $restent;
                    $origine = $o;
                } else {
                    $tag = self::tagDuGroupe($membres, $aimes, $cles, $tags, $dejaNommes, null, true);
                }
            }
            $avant = $ctx['servis'];
            $titres = self::remplirMix($db, $user, $membres, $affTit, $voisins, $rejets, 45,
                ['deja' => $ctx['deja'], 'origines' => $ctx['origines'], 'origine' => $origine,
                 'fatigue' => $ctx['fatigue']], $ctx['servis']);
            if (count($titres) < 12) { $ctx['servis'] = $avant; continue; }
            $dejaNommes[] = $tag;
            $membresDesMix[] = $membres;
            $membres = self::vedettes($membres, $avant, $ctx);
            // Coupé par scène : le lieu est dans le nom (« Mix Punk rock · Québec »),
            // sauf si l'étiquette le dit déjà (« Mix Chanson française »).
            if (isset($imposee[$l]) && ($tag === null || in_array($tag, self::TAGS_LANGUE, true))) {
                $nom = 'Mix ' . $origine;
            } elseif (isset($imposee[$l]) && self::origineDuTag($tag) === null) {
                $nom = 'Mix ' . self::joli($tag) . ' · ' . $origine;
            } else {
                $nom = $tag !== null ? 'Mix ' . self::joli($tag) : ($origine !== null ? 'Mix ' . $origine : 'Mix ' . $noms[$membres[0]]);
            }
            $mixes[] = [
                'titre' => $nom,
                'sous_titre' => self::listeNoms(array_map(fn($a) => $noms[$a], array_slice($membres, 0, 3)), count($membres) > 3),
                'contenu' => ['titres' => $titres, 'artistes' => array_slice($membres, 0, 8), 'tag' => $tag]
                             + ($origine !== null ? ['origine' => $origine] : []),
            ];
        }
        foreach (self::mixesDeStyle($db, $user, $affArt, $affTit, $voisins, $rejets, $noms, $ctx, $dejaNommes, $membresDesMix) as $m) {
            $mixes[] = $m;
        }
        // Un nom en double (deux groupes de la même étiquette) : on numérote.
        foreach ($mixes as $i => $m) $mixes[$i]['contenu']['numero'] = $i + 1;
        return $mixes;
    }

    /**
     * Les mix de style : pour les étiquettes qu'on écoute le plus (« ska »,
     * « skate punk »…), TOUS les artistes de la bibliothèque qui la portent,
     * même jamais écoutés — trois titres chacun au plus. C'est là que la
     * bibliothèque se révèle, au lieu des vingt mêmes titres aimés.
     */
    private static function mixesDeStyle(PDO $db, string $user, array $affArt, array $affTit, array $voisins, array $rejets,
                                         array $noms, array &$ctx, array &$dejaNommes, array $membresDesMix): array
    {
        $q = $db->prepare("SELECT cle FROM gouts_profil WHERE user = ? AND type = 'tag' AND score > 0 ORDER BY score DESC LIMIT 25");
        $q->execute([$user]);
        $out = [];
        foreach ($q->fetchAll(PDO::FETCH_COLUMN) as $tag) {
            if (count($out) >= 3) break;
            $tag = (string)$tag;
            if (in_array($tag, self::TAGS_LARGES, true) || in_array($tag, $dejaNommes, true)) continue;
            if (preg_match('/^\d{2,4}s$/', $tag) || self::origineDuTag($tag) !== null) continue;
            // « Punk » quand « Punk rock » est déjà là : le même mix sous un autre nom.
            $racine = fn(?string $t) => preg_replace('/ rock$/', '', (string)$t);
            foreach ($dejaNommes as $d) if ($d !== null && $racine($d) === $racine($tag)) continue 2;
            $membres = [];
            foreach ($ctx['cles'] as $a => $cle) {
                if (($ctx['tags'][$cle][$tag] ?? 0) < 0.25 || isset($rejets['artist'][$a])) continue;
                if (($affArt[$a] ?? 0) < -0.2) continue;
                $membres[$a] = ($affArt[$a] ?? 0) + mt_rand() / mt_getrandmax() * 0.5;
            }
            if (count($membres) < 5) continue;
            arsort($membres);
            $membres = array_slice(array_keys($membres), 0, 40);
            // Presque les mêmes artistes qu'un mix déjà là : rien de neuf.
            foreach ($membresDesMix as $autres) {
                if (count(array_intersect($membres, $autres)) >= 0.7 * count($membres)) continue 2;
            }
            $avant = $ctx['servis'];
            $titres = self::remplirMix($db, $user, $membres, $affTit, $voisins, $rejets, 45,
                ['deja' => $ctx['deja'], 'proches' => false, 'partConnus' => 0.35, 'fatigue' => $ctx['fatigue']], $ctx['servis']);
            if (count($titres) < 12) { $ctx['servis'] = $avant; continue; }
            $dejaNommes[] = $tag;
            $membres = self::vedettes($membres, $avant, $ctx);
            $out[] = [
                'titre' => 'Mix ' . self::joli($tag),
                'sous_titre' => self::listeNoms(array_map(fn($a) => $noms[$a], array_slice($membres, 0, 3)), count($membres) > 3),
                'contenu' => ['titres' => $titres, 'artistes' => array_slice($membres, 0, 8), 'tag' => $tag, 'style' => true],
            ];
        }
        return $out;
    }

    /**
     * Les titres d'un mix, façon « Daily Mix » :
     *  - environ 45 % de titres aimés, mais ceux entendus ces trois dernières
     *    semaines ou déjà dans le mix d'hier reculent : on tourne ;
     *  - le reste à redécouvrir (peu ou jamais écoutés) chez ces artistes ou
     *    leurs voisins ;
     *  - trois titres par artiste au plus, pour aller chercher toute la
     *    bibliothèque plutôt que les cinq favoris du même groupe.
     *
     * Options : deja (id => true), origines (artiste => origine) + origine
     * (seuls les voisins de ce lieu), exclus (artiste => true), parArtiste,
     * partConnus, proches (false : rien que les membres), fatigue (artiste =>
     * 0..1, voir fatigue()).
     *
     * $servis (artiste => titres déjà placés cette nuit) : un artiste ne
     * remplit pas tous les mix de la nuit — 6 titres au plus en tout, 4 s'il
     * est un peu fatigué, 2 s'il l'est beaucoup. Mis à jour.
     */
    private static function remplirMix(PDO $db, string $user, array $membres, array $affTit, array $voisins,
                                       array $rejets, int $n, array $o = [], ?array &$servis = null): array
    {
        $servis ??= [];
        $fatigue = $o['fatigue'] ?? [];
        $deja = $o['deja'] ?? [];
        $origines = $o['origines'] ?? [];
        $origine = $o['origine'] ?? null;
        $exclus = $o['exclus'] ?? [];
        $cap = $o['parArtiste'] ?? 3;
        $membres = array_values(array_filter($membres, fn($a) => !isset($exclus[$a])));
        $titres = GoutsRadio::titresDe($db, $user, $membres);
        $proches = [];
        if ($o['proches'] ?? true) {
            foreach ($membres as $a) foreach ($voisins[$a] ?? [] as $v => $s) {
                if (in_array($v, $membres, true) || isset($exclus[$v])) continue;
                if ($origine !== null && !self::memeLieu($origines[$v] ?? null, $origine, false)) continue;
                $proches[$v] = max($proches[$v] ?? 0, $s);
            }
            arsort($proches);
            $proches = array_slice($proches, 0, 12, true);
        }
        $titresProches = GoutsRadio::titresDe($db, $user, array_keys($proches));
        $maintenant = time();

        $connus = [];
        $neufs = [];
        foreach ([[$titres, 1.0], [$titresProches, 0.6]] as [$liste, $facteur]) {
            foreach ($liste as $t) {
                $id = $t['id'];
                if (isset($rejets['song'][$id]) || isset($rejets['artist'][$t['artiste']]) || isset($exclus[$t['artiste']])) continue;
                if ($t['duree'] > 0 && $t['duree'] < 60) continue;
                $at = $affTit[$id] ?? null;
                if ($at && $at['sauts'] > $at['finis']) continue;
                $bruit = mt_rand() / mt_getrandmax() * 0.5;
                $recul = (isset($deja[$id]) ? 0.35 : 0.0) + 0.6 * ($fatigue[$t['artiste']] ?? 0);
                if ($at && $at['score'] > 0.15) {
                    // Entendu il y a moins de trois semaines : il recule, d'autant
                    // plus que c'est récent.
                    $jours = $at['dernier'] ? ($maintenant - $at['dernier']) / 86400 : 999;
                    if ($jours < 21) $recul += 0.8 * (1 - $jours / 21);
                    $connus[] = $t + ['s' => $at['score'] * $facteur + $bruit - $recul];
                } else {
                    $neufs[] = $t + ['s' => $facteur * ($proches[$t['artiste']] ?? 1) + $bruit - $recul];
                }
            }
        }
        usort($connus, fn($x, $y) => $y['s'] <=> $x['s']);
        usort($neufs, fn($x, $y) => $y['s'] <=> $x['s']);

        $pris = [];
        $parArtiste = [];
        // Plafond d'un artiste : dans ce mix (3, 2 ou 1 selon sa fatigue) et
        // sur la nuit ($servis) ; $large : on desserre pour ne pas finir court.
        $plafond = function (int $a, int $cap, bool $large) use ($fatigue, &$servis): int {
            $f = $fatigue[$a] ?? 0;
            $ici = $f >= 0.6 ? 1 : ($f >= 0.3 ? 2 : 3);
            $nuit = ($f >= 0.6 ? 2 : ($f >= 0.3 ? 4 : 6)) - ($servis[$a] ?? 0);
            // Desserré, un artiste frais prend ce qu'il faut ; un fatigué, un titre de plus.
            if ($large) return $f < 0.3 ? $cap : max(0, min($cap, $ici + 1, $nuit + 1));
            return max(0, min($cap, $ici, $nuit));
        };
        $prendre = function (array $liste, int $jusqua, int $cap, bool $large = false) use (&$pris, &$parArtiste, $plafond) {
            foreach ($liste as $t) {
                if (count($pris) >= $jusqua) return;
                if (isset($pris[$t['id']]) || ($parArtiste[$t['artiste']] ?? 0) >= $plafond($t['artiste'], $cap, $large)) continue;
                $pris[$t['id']] = $t;
                $parArtiste[$t['artiste']] = ($parArtiste[$t['artiste']] ?? 0) + 1;
            }
        };
        $prendre($connus, (int)round($n * ($o['partConnus'] ?? 0.45)), $cap);
        $prendre($neufs, $n, $cap);
        $prendre($connus, $n, $cap);
        if (count($pris) < 15) {
            // Peu d'artistes : on desserre, plutôt qu'un mix trop court.
            $nArt = count(array_unique(array_column(array_merge($connus, $neufs), 'artiste')));
            $cap = max($cap + 1, (int)ceil(25 / max(1, $nArt)));
            $prendre($connus, (int)round($n * 0.5), $cap, true);
            $prendre($neufs, $n, $cap, true);
            $prendre($connus, $n, $cap, true);
        }
        foreach ($parArtiste as $a => $k) $servis[$a] = ($servis[$a] ?? 0) + $k;
        return self::sansRepetition(array_values($pris), 3);
    }

    /**
     * Fatigue de chaque artiste, 0..1 : ses écoutes des dix derniers jours
     * (les plus récentes pèsent plus) et ses titres dans les mix d'hier. Huit
     * écoutes « pleines » = fatigué : après une longue route sur Plume, Plume
     * se repose quelques jours et laisse la place au reste de la bibliothèque.
     */
    private static function fatigue(PDO $db, string $user, array $deja): array
    {
        $poids = [];
        try {
            $q = $db->prepare("
                SELECT " . Gouts::SQL_INTERPRETE . " AS artiste,
                       SUM(GREATEST(0, 1 - TIMESTAMPDIFF(HOUR, ph.played_at, NOW()) / 240)) w
                  FROM play_history ph JOIN songs s ON s.id = ph.song_id
                  JOIN albums al ON al.id = s.album_id JOIN artists a ON a.id = al.artist_id
                 WHERE ph.user = ? AND a.user = ? AND ph.played_at > NOW() - INTERVAL 10 DAY
                   AND (ph.completed = 1 OR ph.play_duration >= 30)
                 GROUP BY artiste HAVING artiste IS NOT NULL");
            $q->execute([$user, $user]);
            foreach ($q->fetchAll(PDO::FETCH_ASSOC) as $r) $poids[(int)$r['artiste']] = (float)$r['w'];
        } catch (PDOException $e) {
            // Pas d'historique lisible : personne n'est fatigué.
        }
        foreach (GoutsRadio::infosTitres($db, $user, array_keys($deja)) as $i) {
            if ($i['artiste'] !== null) $poids[$i['artiste']] = ($poids[$i['artiste']] ?? 0) + 0.5;
        }
        $out = [];
        foreach ($poids as $a => $w) if ($w >= 1) $out[$a] = min(1.0, $w / 8);
        return $out;
    }

    /**
     * Les membres d'un mix dans l'ordre où on les montre (sous-titre, images) :
     * d'abord ceux qui y ont des titres et qu'on a le moins entendus, pour que
     * « Plume, Richard Desjardins et d'autres » ne soit pas écrit tous les jours.
     */
    private static function vedettes(array $membres, array $avant, array $ctx): array
    {
        $ici = [];
        foreach ($membres as $a) $ici[$a] = ($ctx['servis'][$a] ?? 0) - ($avant[$a] ?? 0);
        $rang = array_flip($membres);
        usort($membres, function ($x, $y) use ($ici, $ctx, $rang) {
            if (($ici[$x] > 0) !== ($ici[$y] > 0)) return $ici[$x] > 0 ? -1 : 1;
            $fx = round($ctx['fatigue'][$x] ?? 0, 1);
            $fy = round($ctx['fatigue'][$y] ?? 0, 1);
            return $fx <=> $fy ?: $rang[$x] <=> $rang[$y];
        });
        return $membres;
    }

    /**
     * Mélange en évitant le même artiste à moins de $ecart titres, et pas plus
     * de 3 titres par album. Rend [{id, raison?}].
     */
    private static function sansRepetition(array $choix, int $ecart): array
    {
        shuffle($choix);
        $out = [];
        $parAlbum = [];
        while ($choix !== []) {
            $pris = null;
            foreach ($choix as $i => $t) {
                $recents = array_column(array_slice($out, -$ecart), 'a');
                if (in_array($t['artiste'], $recents, true)) continue;
                if (($parAlbum[$t['album']] ?? 0) >= 3) continue;
                $pris = $i;
                break;
            }
            if ($pris === null) {
                // Plus rien de présentable sans répétition : on s'arrête là
                // plutôt que d'aligner cinq titres du même artiste.
                if (count($out) >= 15) break;
                $pris = array_key_first($choix);
            }
            $t = $choix[$pris];
            unset($choix[$pris]);
            $parAlbum[$t['album']] = ($parAlbum[$t['album']] ?? 0) + 1;
            $out[] = ['id' => $t['id'], 'a' => $t['artiste']] + (isset($t['raison']) ? ['raison' => $t['raison']] : []);
        }
        return array_map(fn($t) => array_diff_key($t, ['a' => 1]), $out);
    }

    /**
     * @param ?string $origine le lieu imposé au mix : une étiquette d'un AUTRE
     *                lieu (« chanson francaise » pour un mix du Québec) ne le nomme pas.
     * @param bool    $sansLieu aucune étiquette de lieu du tout.
     */
    private static function tagDuGroupe(array $membres, array $aimes, array $cles, array $tags, array $deja,
                                        ?string $origine = null, bool $sansLieu = false): ?string
    {
        $score = [];
        foreach ($membres as $a) {
            foreach ($tags[$cles[$a] ?? ''] ?? [] as $t => $p) $score[$t] = ($score[$t] ?? 0) + $p * (0.3 + $aimes[$a]);
        }
        arsort($score);
        foreach ($score as $t => $_) {
            $t = (string)$t;
            if (in_array($t, self::TAGS_LARGES, true) || in_array($t, $deja, true)) continue;
            if (($lieu = self::origineDuTag($t)) !== null && ($sansLieu || ($origine !== null && (self::SCENES[$lieu] ?? $lieu) !== (self::SCENES[$origine] ?? $origine)))) continue;
            if (preg_match('/^\d{2,4}s$/', $t)) continue; // « 90s » : une époque, pas un style
            return $t;
        }
        return null;
    }

    /** « punk rock » → « Punk rock », « quebecois » → « Québécois ». */
    public static function joli(string $tag): string
    {
        $fr = ['quebecois' => 'québécois', 'quebec' => 'Québec', 'francophone' => 'francophone', 'chanson francaise' => 'chanson française',
               'francais' => 'français', 'acadien' => 'acadien', 'quebecois rock' => 'rock québécois', 'rock quebecois' => 'rock québécois',
               'humour quebecois' => 'humour québécois', 'musique quebecoise' => 'musique québécoise', 'emo' => 'emo',
               'electronique' => 'électro', 'metal' => 'métal', 'hardcore' => 'hardcore', 'reggae' => 'reggae',
               'french rock' => 'rock français', 'french pop' => 'pop française', 'acadian' => 'acadien', 'hip hop' => 'hip-hop',
               'electronic' => 'électro', 'punk rock' => 'punk rock', 'singer songwriter' => 'auteurs-compositeurs',
               'post punk' => 'post-punk', 'pop punk' => 'pop-punk', 'skate punk' => 'skate punk', 'melodic hardcore' => 'hardcore mélodique',
               'classic rock' => 'rock classique', 'heavy metal' => 'heavy metal', 'soundtrack' => 'trames sonores',
               'comedy' => 'humour', 'celtic' => 'celtique', 'folk rock' => 'folk rock', 'chill' => 'détente'];
        $t = $fr[$tag] ?? $tag;
        return mb_strtoupper(mb_substr($t, 0, 1)) . mb_substr($t, 1);
    }

    private static function listeNoms(array $noms, bool $etPlus): string
    {
        if ($etPlus) return implode(', ', $noms) . ' et d\'autres';
        if (count($noms) <= 1) return implode('', $noms);
        return implode(', ', array_slice($noms, 0, -1)) . ' et ' . end($noms);
    }

    // ── Découvertes de la semaine ───────────────────────────────────────

    /** Proximité de chaque artiste avec le goût d'ensemble, et qui l'y amène. */
    private static function voisinageDuGout(array $affArt, array $voisins, array $rejets): array
    {
        $prox = [];
        $par = [];
        foreach ($affArt as $a => $s) {
            if ($s <= 0.05) continue;
            foreach ($voisins[$a] ?? [] as $v => $sim) {
                if (isset($rejets['artist'][$v])) continue;
                $c = $s * $sim;
                $prox[$v] = ($prox[$v] ?? 0) + $c;
                if ($c > ($par[$v][1] ?? 0)) $par[$v] = [$a, $c];
            }
        }
        return [$prox, $par];
    }

    private static function decouvertes(PDO $db, string $user, array $affArt, array $affTit, array $voisins, array $rejets, array $noms): ?array
    {
        [$prox, $par] = self::voisinageDuGout($affArt, $voisins, $rejets);
        // Un artiste jamais écouté vaut plus qu'un connu dont on n'a pas tout
        // entendu : c'est bien une découverte qu'on promet.
        foreach ($prox as $a => $p) {
            $connu = ($affArt[$a] ?? null) !== null;
            if ($connu && $affArt[$a] < -0.2) { unset($prox[$a]); continue; }
            $prox[$a] = $p * ($connu ? 0.55 : 1.0) * (0.85 + mt_rand() / mt_getrandmax() * 0.3);
        }
        arsort($prox);
        $prox = array_slice($prox, 0, 40, true);
        if (count($prox) < 3) return null;
        $titres = GoutsRadio::titresDe($db, $user, array_keys($prox));
        $parArtiste = [];
        foreach ($titres as $t) {
            if (isset($affTit[$t['id']]) || isset($rejets['song'][$t['id']])) continue;
            if ($t['duree'] > 0 && ($t['duree'] < 90 || $t['duree'] > 600)) continue;
            $parArtiste[$t['artiste']][] = $t;
        }
        $choix = [];
        foreach ($prox as $a => $p) {
            if (empty($parArtiste[$a])) continue;
            shuffle($parArtiste[$a]);
            $source = $noms[$par[$a][0]] ?? null;
            foreach (array_slice($parArtiste[$a], 0, 2) as $t) {
                $choix[] = $t + ['raison' => $source ? "Parce que tu écoutes $source" : 'Proche de tes goûts'];
            }
            if (count($choix) >= 30) break;
        }
        if (count($choix) < 8) return null;
        $sources = [];
        foreach ($choix as $c) if (preg_match('/tu écoutes (.+)$/u', $c['raison'], $m)) $sources[$m[1]] = true;
        return [
            'titre' => 'Découvertes de la semaine',
            'sous_titre' => 'Jamais écoutés, proches de ' . self::listeNoms(array_slice(array_keys($sources), 0, 2), count($sources) > 2),
            'contenu' => ['titres' => self::sansRepetition($choix, 2)],
        ];
    }

    // ── En boucle, perles oubliées ──────────────────────────────────────

    private static function enBoucle(PDO $db, string $user): ?array
    {
        $q = $db->prepare("
            SELECT ph.song_id, SUM(ph.completed) n
              FROM play_history ph JOIN songs s ON s.id = ph.song_id
             WHERE ph.user = ? AND ph.played_at > NOW() - INTERVAL 30 DAY
             GROUP BY ph.song_id HAVING n >= 2 ORDER BY n DESC, MAX(ph.played_at) DESC LIMIT 30");
        $q->execute([$user]);
        $ids = array_map('intval', $q->fetchAll(PDO::FETCH_COLUMN));
        if (count($ids) < 8) return null;
        return ['titre' => 'En boucle', 'sous_titre' => 'Ce qui tourne le plus depuis un mois',
                'contenu' => ['titres' => array_map(fn($id) => ['id' => $id], $ids)]];
    }

    private static function oubliees(array $affTit, array $rejets): ?array
    {
        $limite = time() - 30 * 86400;
        $ids = [];
        foreach ($affTit as $id => $t) {
            if ($t['finis'] >= 3 && $t['score'] > 0.3 && $t['dernier'] && $t['dernier'] < $limite && !isset($rejets['song'][$id])) {
                $ids[$id] = $t['score'] + mt_rand() / mt_getrandmax() * 0.3;
            }
        }
        if (count($ids) < 8) return null;
        arsort($ids);
        return ['titre' => 'Perles oubliées', 'sous_titre' => 'Tu les aimais, tu ne les entends plus',
                'contenu' => ['titres' => array_map(fn($id) => ['id' => $id], array_slice(array_keys($ids), 0, 30))]];
    }

    // ── Le mix du moment ────────────────────────────────────────────────

    private static function moment(PDO $db, string $user, string $cle, array $affArt, array $affTit, array $voisins,
                                   array $rejets, array $noms, array &$ctx): ?array
    {
        [$de, $a] = self::MOMENTS[$cle];
        $local = 'HOUR(ph.played_at + INTERVAL ' . Gouts::decalage($db, $user) . ' MINUTE)';
        $heure = $de < $a ? "$local >= $de AND $local < $a" : "($local >= $de OR $local < $a)";
        $q = $db->prepare("
            SELECT " . Gouts::SQL_INTERPRETE . " AS artiste, SUM(ph.completed) - 0.7 * SUM(ph.completed = 0 AND ph.play_duration < 30) s
              FROM play_history ph JOIN songs s ON s.id = ph.song_id
              JOIN albums al ON al.id = s.album_id JOIN artists a ON a.id = al.artist_id
             WHERE ph.user = ? AND a.user = ? AND ph.played_at > NOW() - INTERVAL 120 DAY AND $heure
             GROUP BY artiste HAVING artiste IS NOT NULL ORDER BY s DESC LIMIT 24");
        $q->execute([$user, $user]);
        $rows = $q->fetchAll(PDO::FETCH_ASSOC);
        $total = array_sum(array_map(fn($r) => max(0, (float)$r['s']), array_slice($rows, 0, 12)));
        if ($total < 20 || count($rows) < 3) return null; // pas assez d'écoutes à cette heure-là
        // Les 12 artistes de cette heure-là ; d'autres de la même heure en
        // relève quand les premiers sont fatigués (une longue route sur trois).
        $membres = array_map(fn($r) => (int)$r['artiste'], array_filter($rows, fn($r) => (float)$r['s'] > 0));
        $frais = array_values(array_filter($membres, fn($a) => ($ctx['fatigue'][$a] ?? 0) < 0.6));
        $membres = array_slice(array_values(array_unique(array_merge(array_slice($membres, 0, 12), array_slice($frais, 0, 12)))), 0, 24);
        $o = ['deja' => $ctx['deja'], 'fatigue' => $ctx['fatigue']];
        $avant = $ctx['servis'];
        $titres = [];
        if ($cle === 'matin') {
            // Le matin, en douceur : ni métal, ni hardcore, ni punk — même si
            // on en écoute à cette heure-là. Il reste ce qu'on écoute le matin
            // de plus doux, complété par les artistes doux qu'on aime.
            $doux = array_values(array_filter($membres, fn($a) => !isset($ctx['intenses'][$a])));
            if (count($doux) < 6) {
                $aimes = $affArt;
                arsort($aimes);
                foreach ($aimes as $a => $s) {
                    if (count($doux) >= 8 || $s <= 0.08) break;
                    if (!isset($ctx['intenses'][$a]) && isset($noms[$a]) && !isset($rejets['artist'][$a]) && !in_array($a, $doux, true)) $doux[] = $a;
                }
            }
            if (count($doux) >= 3) {
                $servis = $avant;
                $titres = self::remplirMix($db, $user, $doux, $affTit, $voisins, $rejets, 40, $o + ['exclus' => $ctx['intenses']], $servis);
                if (count($titres) >= 12) { $membres = $doux; $ctx['servis'] = $servis; }
            }
        }
        if (count($titres) < 12) {
            $ctx['servis'] = $avant;
            $titres = self::remplirMix($db, $user, $membres, $affTit, $voisins, $rejets, 40, $o, $ctx['servis']);
        }
        if (count($titres) < 12) { $ctx['servis'] = $avant; return null; }
        $membres = self::vedettes($membres, $avant, $ctx);
        return ['sous_titre' => self::listeNoms(array_map(fn($a) => $noms[$a] ?? '', array_slice($membres, 0, 3)), count($membres) > 3),
                'contenu' => ['titres' => $titres]];
    }

    // ── Ailleurs : hors de la bibliothèque ──────────────────────────────

    private static function ailleurs(PDO $db, string $user, array $affArt, array $noms, bool $reseau = true): ?array
    {
        $cleVersId = [];
        foreach ($noms as $id => $nom) $cleVersId[Gouts::cle($nom)] = $id;
        // Les sources : les artistes aimés de la bibliothèque, et ceux choisis
        // dans « Tes artistes » hors bibliothèque (déjà connus de la personne :
        // on ne les lui propose pas, on part d'eux).
        $sources = []; // clé => [poids, nom]
        foreach ($affArt as $a => $s) {
            if ($s > 0.1 && isset($noms[$a])) $sources[Gouts::cle($noms[$a])] = [$s, $noms[$a]];
        }
        $choix = Gouts::choix($db, $user);
        foreach ($choix as $cle => $c) {
            if (!isset($cleVersId[$cle])) $sources[$cle] = [$c['niveau'] >= 2 ? 0.9 : 0.6, $c['nom']];
        }
        if ($sources === []) return null;
        $in = implode(',', array_fill(0, count($sources), '?'));
        $q = $db->prepare("SELECT cle, voisin_cle, voisin_nom, score, image FROM artistes_similaires WHERE cle IN ($in)");
        $q->execute(array_keys($sources));
        $cands = [];
        while ($r = $q->fetch(PDO::FETCH_ASSOC)) {
            if (isset($cleVersId[$r['voisin_cle']])) continue; // déjà dans la bibliothèque
            if (isset($choix[$r['voisin_cle']])) continue;     // déjà choisi
            [$poids, $nomSource] = $sources[$r['cle']];
            $c = &$cands[$r['voisin_cle']];
            $c ??= ['nom' => $r['voisin_nom'], 'score' => 0.0, 'parce' => [], 'image' => null];
            $contrib = $poids * (float)$r['score'];
            $c['score'] += $contrib;
            $c['parce'][$nomSource] = $contrib;
            $c['image'] ??= $r['image'];
            unset($c);
        }
        // Recommandé par plusieurs artistes aimés > très proche d'un seul.
        foreach ($cands as $k => $c) $cands[$k]['score'] *= 1 + 0.25 * min(4, count($c['parce']) - 1);
        uasort($cands, fn($x, $y) => $y['score'] <=> $x['score']);
        $cands = array_slice($cands, 0, 15, true);
        if (count($cands) < 3) return null;

        // Images et étiquettes des retenus : connues si déjà enrichis, sinon
        // demandées maintenant (quinze appels au plus).
        if ($reseau) {
            $connus = Gouts::tagsDe($db, array_keys($cands));
            foreach ($cands as $cle => $c) if (!isset($connus[$cle])) GoutsSources::enrichirUn($db, $c['nom']);
        }
        $tags = Gouts::tagsDe($db, array_keys($cands));
        $artistes = [];
        foreach ($cands as $cle => $c) {
            arsort($c['parce']);
            $image = $c['image'] ?? self::imageEnCache($db, $cle) ?? ($reseau ? GoutsSources::imageArtiste($c['nom']) : null);
            if ($image) self::memoriserImage($db, $cle, $image);
            $t = array_keys($tags[$cle] ?? []);
            $artistes[] = [
                'nom' => $c['nom'],
                'image' => $image,
                'parce' => array_slice(array_keys($c['parce']), 0, 2),
                'tags' => array_map([self::class, 'joli'], array_slice(array_values(array_filter($t,
                    fn($x) => !in_array($x, self::TAGS_LARGES, true) && Gouts::cle($x) !== $cle)), 0, 3)),
                'score' => round($c['score'], 3),
            ];
        }
        return ['titre' => 'À découvrir ailleurs', 'sous_titre' => 'Pas encore dans ta bibliothèque',
                'contenu' => ['artistes' => $artistes]];
    }

    private static function imageEnCache(PDO $db, string $cle): ?string
    {
        $q = $db->prepare("SELECT image FROM artistes_similaires WHERE voisin_cle = ? AND image IS NOT NULL LIMIT 1");
        $q->execute([$cle]);
        $v = $q->fetchColumn();
        return $v ?: null;
    }

    private static function memoriserImage(PDO $db, string $cle, string $image): void
    {
        $db->prepare('UPDATE artistes_similaires SET image = ? WHERE voisin_cle = ? AND image IS NULL')->execute([$image, $cle]);
    }

    // ── Le modèle de langue, s'il y en a un ─────────────────────────────

    /** Reprend les noms de mix et phrases donnés par le modèle au dernier passage. */
    private static function garderNomsIa(array &$rayons, PDO $db, string $user): void
    {
        $q = $db->prepare("SELECT type, titre, contenu FROM gouts_rayons WHERE user = ? AND type IN ('mix', 'ailleurs')");
        $q->execute([$user]);
        $noms = [];
        $phrases = [];
        foreach ($q->fetchAll(PDO::FETCH_ASSOC) as $r) {
            $c = json_decode($r['contenu'], true) ?: [];
            if ($r['type'] === 'mix' && isset($c['nom_auto'])) $noms[$c['nom_auto']] = $r['titre'];
            foreach ($c['artistes'] ?? [] as $a) if (is_array($a) && isset($a['phrase'])) $phrases[$a['nom']] = $a['phrase'];
        }
        foreach ($rayons as $i => $r) {
            if ($r['type'] === 'mix' && isset($noms[$r['titre']])) {
                $rayons[$i]['contenu']['nom_auto'] = $r['titre'];
                $rayons[$i]['titre'] = $noms[$r['titre']];
            }
            if ($r['type'] === 'ailleurs') {
                foreach ($r['contenu']['artistes'] as $j => $a) {
                    if (isset($phrases[$a['nom']])) $rayons[$i]['contenu']['artistes'][$j]['phrase'] = $phrases[$a['nom']];
                }
            }
        }
    }

    /**
     * Donne aux mix un nom qui sonne (« Punk de sous-sol »), une phrase aux
     * artistes d'ailleurs, et le portrait. Échec ou pas configuré : on garde
     * les noms faits maison.
     */
    private static function nommerParIa(array &$rayons, PDO $db, string $user, array $noms, array $affArt): void
    {
        if (!GoutsSources::iaActive()) return;
        $mix = [];
        $ailleurs = [];
        foreach ($rayons as $i => $r) {
            if ($r['type'] === 'mix') {
                $mix[] = ['i' => $i, 'artistes' => array_map(fn($a) => $noms[$a] ?? '', $r['contenu']['artistes']),
                          'etiquette' => $r['contenu']['tag'] ?? null, 'origine' => $r['contenu']['origine'] ?? null];
            }
            if ($r['type'] === 'ailleurs') {
                foreach ($r['contenu']['artistes'] as $j => $a) $ailleurs[] = ['j' => $j, 'nom' => $a['nom'], 'parce' => $a['parce'], 'tags' => $a['tags']];
            }
        }
        arsort($affArt);
        $top = array_map(fn($a) => $noms[$a] ?? '', array_slice(array_keys($affArt), 0, 15));
        $tags = $db->prepare("SELECT cle FROM gouts_profil WHERE user = ? AND type = 'tag' AND score > 0 ORDER BY score DESC LIMIT 12");
        $tags->execute([$user]);
        $r = GoutsSources::iaJson(
            "Tu es le programmateur musical d'une app d'écoute québécoise. Tu écris en français du Québec, court, chaleureux, sans cliché marketing.",
            json_encode([
                'demande' => "1) Pour chaque mix, un nom de 2 à 4 mots qui évoque son ambiance (pas le mot « mix »). " .
                             "Si « origine » est donnée, le nom peut l'évoquer mais n'évoque jamais un autre lieu. " .
                             "2) Pour chaque artiste d'ailleurs, une phrase de 12 mots au plus qui dit pourquoi il plaira, à partir de « parce » et « tags ». " .
                             "3) Un portrait de l'auditeur en 2 phrases, au tutoiement. " .
                             "Format : {\"mix\":[{\"i\":0,\"nom\":\"…\"}],\"ailleurs\":[{\"j\":0,\"phrase\":\"…\"}],\"portrait\":\"…\"}",
                'mix' => $mix, 'ailleurs' => $ailleurs, 'artistes_preferes' => $top,
                'etiquettes_preferees' => $tags->fetchAll(PDO::FETCH_COLUMN),
            ], JSON_UNESCAPED_UNICODE)
        );
        if (!$r) return;
        foreach ($r['mix'] ?? [] as $m) {
            $i = (int)($m['i'] ?? -1);
            $nom = trim((string)($m['nom'] ?? ''));
            if (isset($rayons[$i]) && $rayons[$i]['type'] === 'mix' && $nom !== '' && mb_strlen($nom) <= 40) {
                $rayons[$i]['contenu']['nom_auto'] = $rayons[$i]['titre'];
                $rayons[$i]['titre'] = $nom;
            }
        }
        foreach ($rayons as $i => $ray) {
            if ($ray['type'] !== 'ailleurs') continue;
            foreach ($r['ailleurs'] ?? [] as $a) {
                $j = (int)($a['j'] ?? -1);
                $phrase = trim((string)($a['phrase'] ?? ''));
                if (isset($ray['contenu']['artistes'][$j]) && $phrase !== '') $rayons[$i]['contenu']['artistes'][$j]['phrase'] = mb_substr($phrase, 0, 140);
            }
        }
        $portrait = trim((string)($r['portrait'] ?? ''));
        if ($portrait !== '') {
            $db->prepare('INSERT INTO gouts_reglages (user, portrait) VALUES (?, ?) ON DUPLICATE KEY UPDATE portrait = VALUES(portrait)')
               ->execute([$user, mb_substr($portrait, 0, 600)]);
        }
    }

    // ── Lecture des rayons (API) ────────────────────────────────────────

    /**
     * Les titres prêts pour l'app, dans l'ordre demandé (les disparus sautés).
     *
     * @param array<array{id:int, raison?:string}> $liste
     */
    public static function hydrater(PDO $db, string $user, array $liste, ?string $origin = null): array
    {
        $ids = array_values(array_unique(array_map(fn($t) => (int)$t['id'], $liste)));
        if ($ids === []) return [];
        $in = implode(',', array_fill(0, count($ids), '?'));
        $q = $db->prepare("
            SELECT s.id, s.title, s.track_number, s.duration, s.file_path, s.album_id, al.name AS album_name,
                   " . TRACK_ARTIST_ID . " AS artist_id, " . TRACK_ARTIST_NAME . " AS artist_name
              FROM songs s JOIN albums al ON al.id = s.album_id JOIN artists a ON a.id = al.artist_id
              " . TRACK_ARTIST_JOIN . "
             WHERE s.id IN ($in) AND a.user = ?");
        $q->execute(array_merge($ids, [$user]));
        $rows = [];
        foreach ($q->fetchAll(PDO::FETCH_ASSOC) as $r) $rows[(int)$r['id']] = $r;
        $out = [];
        foreach ($liste as $t) {
            $r = $rows[(int)$t['id']] ?? null;
            if (!$r) continue;
            $out[] = [
                'id' => (int)$r['id'],
                'title' => $r['title'],
                'trackNumber' => (int)$r['track_number'],
                'duration' => (int)$r['duration'],
                'filePath' => $r['file_path'],
                'albumId' => (int)$r['album_id'],
                'albumName' => $r['album_name'],
                'artworkUrl' => ImageUrl::album((int)$r['album_id']),
                'artistId' => $r['artist_id'] !== null ? (int)$r['artist_id'] : null,
                'artistName' => $r['artist_name'],
                'raison' => $t['raison'] ?? null,
                'origin' => $t['origin'] ?? $origin,
            ];
        }
        return $out;
    }
}
