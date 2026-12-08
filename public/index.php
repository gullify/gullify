<?php
/**
 * gullify.app — la page d'accueil publique de GulliFY.
 *
 * Refonte de décembre 2026 : une page de produit à la Bootstrap (servi d'ici,
 * assets/vendor/, rien d'externe), montrée avec de VRAIES captures de l'app
 * (assets/captures/, prises sur la bibliothèque de la maison). Les jetons de la
 * gamme restent dans assets/base.css ; la page vit dans assets/vitrine.css.
 * assets/site.css ne sert plus qu'à confirmer-serveur.php.
 *
 * Elle ne demande aucune connexion : elle dit ce qu'est GulliFY, donne l'app
 * (web ou Android) et explique comment l'installer. Tout ce qui demande un
 * compte vit DANS l'app — y compris l'administration des utilisateurs et du
 * stockage. C'est ce qui permet de n'entretenir qu'une seule interface.
 *
 * La version de l'APK est lue dans download/version.json, écrit par
 * build-app.sh : pas d'appel réseau au chargement de la page.
 */
declare(strict_types=1);

require_once __DIR__ . '/../src/AppConfig.php';

/*
 * Sur un serveur PERSONNEL, la racine est l'app — pas cette page.
 *
 * Qui tape « maxime.gullify.app » veut sa musique, tout de suite. La page de
 * présentation n'a de sens qu'à un seul endroit : gullify.app, la vitrine,
 * marquée GULLIFY_ROLE=service. Partout ailleurs on sert l'app web, qui vit
 * dans public/app/ et que l'image emporte avec elle ; son `base href` la fait
 * chercher ses fichiers à la racine, où le .htaccess les renvoie.
 *
 * L'ancien chemin « /app/ » n'existait que parce que le projet occupait la
 * racine de gullify.app. Il ne sert plus à rien chez les gens.
 */
if (AppConfig::get('role', 'personnel') !== 'service') {
    $application = __DIR__ . '/app/index.html';
    if (is_file($application)) {
        header('Content-Type: text/html; charset=utf-8');
        // Jamais de copie gardée pour la coque : c'est elle qui désigne la
        // version des fichiers, et une coque périmée fige l'app entière.
        header('Cache-Control: no-cache');
        readfile($application);
        exit;
    }
    http_response_code(503);
    exit('L\'app web n\'est pas encore installée sur ce serveur.');
}

/*
 * Sur la vitrine, une adresse inconnue reste une adresse inconnue.
 *
 * Le .htaccess renvoie ici tout ce qui ne correspond à aucun fichier — c'est
 * ce qui permet à l'app de garder ses propres adresses sur un serveur
 * personnel. Ici, ce serait prétendre que n'importe quelle adresse existe.
 */
if (($_SERVER['REQUEST_URI'] ?? '/') !== '/' && !str_starts_with((string)($_SERVER['REQUEST_URI'] ?? ''), '/?')) {
    http_response_code(404);
}

const APK_LATEST = 'https://download.gullify.app/gullify-latest.apk';
const INSTALLATEUR = 'https://download.gullify.app/installateur/gullify-installateur-';

/**
 * Le poids d'un installateur, en Mo, ou null s'il n'est pas publié.
 *
 * Lu dans un manifeste écrit à la fabrication (installateur/construire.sh) :
 * cette page tourne dans un conteneur, qui ne voit pas le dossier des
 * téléchargements de l'hôte. Le manifeste, lui, voyage avec l'image.
 */
function poidsInstallateur(string $systeme): ?int {
    static $manifeste = null;
    if ($manifeste === null) {
        $brut = @file_get_contents(__DIR__ . '/download/installateur.json');
        $manifeste = $brut === false ? [] : (json_decode($brut, true) ?: []);
    }
    $octets = $manifeste[$systeme] ?? null;
    return is_numeric($octets) ? (int)round(((int)$octets) / 1048576) : null;
}

$manifeste = @file_get_contents(__DIR__ . '/download/version.json');
$version = null;
$notes = null;
if ($manifeste !== false) {
    $j = json_decode($manifeste, true);
    if (is_array($j)) {
        $version = $j['versionName'] ?? null;
        $notes = $j['changelog'] ?? null;
        $sortie = strtotime((string)($j['releasedAt'] ?? ''));
    }
}

/** « 3 déc. 2026 » : la date de sortie de l'APK, sans dépendre d'intl. */
$dateVersion = null;
if (!empty($sortie)) {
    $mois = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août',
             'sept.', 'oct.', 'nov.', 'déc.'];
    $dateVersion = date('j', $sortie) . ' ' . $mois[(int)date('n', $sortie) - 1] . ' ' . date('Y', $sortie);
}

/*
 * L'historique complet (app/lib/changelog.dart), exporté par build-app.sh.
 * La dernière version en tête ; ses notes détaillées remplacent la ligne
 * courte de version.json quand c'est bien la même version.
 */
$historique = json_decode((string)@file_get_contents(__DIR__ . '/download/historique.json'), true);
$historique = is_array($historique) ? array_values(array_filter($historique,
    fn($v) => is_array($v) && is_string($v['version'] ?? null) && is_array($v['notes'] ?? null))) : [];
$notesDetail = null;
if ($historique && $historique[0]['version'] === $version) {
    $notesDetail = array_shift($historique)['notes'];
}

$apk = __DIR__ . '/download/gullify.apk';
$poids = is_file($apk) ? round(filesize($apk) / 1048576) : null;

/** Échappement court, la page en est pleine. */
function e(?string $s): string {
    return htmlspecialchars((string)$s, ENT_QUOTES, 'UTF-8');
}

/**
 * Les icônes de la page, au trait (façon Lucide, 24 × 24, trait de 1,8) :
 * décoratives, toujours accompagnées d'un texte.
 */
function icone(string $nom): string {
    $traits = [
        'biblio'    => '<path d="M4 19V5a1 1 0 0 1 1-1h3v16H5a1 1 0 0 1-1-1Z"/><path d="M8 4h5v16H8"/><path d="m14.5 5.5 3.9-1 2.6 14.6-3.9 1Z"/>',
        'etiquette' => '<path d="M3 12V4a1 1 0 0 1 1-1h8l9 9-9 9Z"/><circle cx="7.5" cy="7.5" r="1.3"/>',
        'carte'     => '<path d="M12 21s-7-6.2-7-11.5a7 7 0 0 1 14 0C19 14.8 12 21 12 21Z"/><circle cx="12" cy="9.5" r="2.5"/>',
        'image'     => '<rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="9" cy="9" r="2"/><path d="m21 15-4.5-4.5L5 21"/>',
        'etincelle' => '<path d="M12 3v4M12 17v4M3 12h4M17 12h4"/><path d="m12 8 1.4 2.6L16 12l-2.6 1.4L12 16l-1.4-2.6L8 12l2.6-1.4Z"/>',
        'lune'      => '<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5Z"/>',
        'boussole'  => '<circle cx="12" cy="12" r="9"/><path d="m15.5 8.5-2 5-5 2 2-5Z"/>',
        'boucle'    => '<path d="M17 2l4 4-4 4"/><path d="M3 11V9a3 3 0 0 1 3-3h15"/><path d="m7 22-4-4 4-4"/><path d="M21 13v2a3 3 0 0 1-3 3H3"/>',
        'onde'      => '<path d="M3 12h2M7 8v8M11 5v14M15 9v6M19 7v10M21 12h0"/>',
        'curseurs'  => '<path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3"/><path d="M1 14h6M9 8h6M17 16h6"/>',
        'micro'     => '<rect x="9" y="2" width="6" height="12" rx="3"/><path d="M5 10a7 7 0 0 0 14 0M12 17v5"/>',
        'minuterie' => '<circle cx="12" cy="13" r="8"/><path d="M12 9v4l2.5 2M9 2h6"/>',
        'enceinte'  => '<rect x="5" y="2" width="14" height="20" rx="2"/><circle cx="12" cy="14" r="4"/><path d="M12 6h.01"/>',
        'voiture'   => '<path d="M5 17H3v-5l2.5-5.5A2 2 0 0 1 7.3 5h9.4a2 2 0 0 1 1.8 1.5L21 12v5h-2"/><path d="M3 12h18"/><circle cx="7.5" cy="17" r="2"/><circle cx="16.5" cy="17" r="2"/>',
        'tele'      => '<rect x="2" y="4" width="20" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>',
        'navigateur'=> '<rect x="2" y="3" width="20" height="18" rx="2"/><path d="M2 8h20M6 5.5h.01M9 5.5h.01"/>',
        'telephone' => '<rect x="6" y="2" width="12" height="20" rx="2.5"/><path d="M11 18h2"/>',
        'telecharger'=> '<path d="M12 3v12M7 10l5 5 5-5M5 21h14"/>',
        'radio'     => '<rect x="2" y="8" width="20" height="13" rx="2"/><path d="m6 8 11-5"/><circle cx="16" cy="14.5" r="2.5"/><path d="M6 13h4M6 16h4"/>',
        'podcast'   => '<circle cx="12" cy="11" r="2"/><path d="M12 13v8"/><path d="M7.8 15.2a6 6 0 1 1 8.4 0M5 18a10 10 0 1 1 14 0"/>',
        'manette'   => '<path d="M6 11h4M8 9v4M15 12h.01M18 10h.01"/><path d="M17.3 5H6.7a4 4 0 0 0-4 3.6l-.6 6A3 3 0 0 0 5 18c1 0 1.9-.5 2.4-1.3L9 14h6l1.6 2.7A3 3 0 0 0 22 14.6l-.6-6A4 4 0 0 0 17.3 5Z"/>',
        'personnes' => '<circle cx="9" cy="8" r="4"/><path d="M2 21a7 7 0 0 1 14 0"/><path d="M16 4a4 4 0 0 1 0 8M22 21a7 7 0 0 0-4-6.3"/>',
        'prise'     => '<path d="M12 22v-5M9 8V2M15 8V2"/><path d="M18 8v4a6 6 0 0 1-12 0V8Z"/>',
        'stats'     => '<path d="M3 3v18h18"/><path d="M7 16v-4M12 16V8M17 16v-7"/>',
        'serveur'   => '<rect x="3" y="3" width="18" height="7" rx="1.5"/><rect x="3" y="14" width="18" height="7" rx="1.5"/><path d="M7 6.5h.01M7 17.5h.01"/>',
        'bouclier'  => '<path d="M12 22s8-3.5 8-10V5l-8-3-8 3v7c0 6.5 8 10 8 10Z"/><path d="m9 12 2 2 4-4"/>',
        'code'      => '<path d="m16 18 6-6-6-6M8 6l-6 6 6 6"/>',
        'coche'     => '<path d="M20 6 9 17l-5-5"/>',
        'fleche'    => '<path d="M5 12h14M13 6l6 6-6 6"/>',
        'cloche'    => '<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.9 1.9 0 0 0 3.4 0"/>',
    ];
    $d = $traits[$nom] ?? '';
    return '<svg class="icone" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor"'
         . ' stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">'
         . $d . '</svg>';
}

/** Une capture de téléphone dans son boîtier. */
function telephone(string $capture, string $alt, string $classe = ''): string {
    return '<figure class="appareil-tel ' . e($classe) . '"><div class="tel-ecran">'
         . '<img src="/assets/captures/' . e($capture) . '.webp" width="620" height="1342" alt="' . e($alt) . '" loading="lazy" decoding="async">'
         . '</div></figure>';
}
?>
<!DOCTYPE html>
<html lang="fr" data-bs-theme="dark">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>GulliFY — ta musique, sur ton serveur, sur tous tes écrans</title>
<meta name="description" content="Le lecteur de ta bibliothèque musicale : Android, Android Auto, Google TV et navigateur. Tes fichiers restent sur ton serveur. Gratuit et libre.">
<meta name="theme-color" content="#07080e">
<meta property="og:title" content="GulliFY — ta musique, sur ton serveur">
<meta property="og:description" content="Android, Android Auto, Google TV et navigateur. Tes fichiers restent chez toi.">
<meta property="og:image" content="https://gullify.app/assets/captures/pc-accueil.webp">
<link rel="icon" href="/favicon.ico">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<link rel="preload" as="image" href="/assets/captures/tel-accueil.webp" fetchpriority="high">
<link rel="stylesheet" href="/assets/vendor/bootstrap-5.3.9/bootstrap.min.css">
<link rel="stylesheet" href="/assets/base.css">
<link rel="stylesheet" href="/assets/vitrine.css">
<script src="/assets/vendor/bootstrap-5.3.9/bootstrap.bundle.min.js" defer></script>
<script src="/assets/site.js" defer></script>
</head>
<body>
<a class="visually-hidden-focusable saut" href="#contenu">Aller au contenu</a>

<nav class="navbar navbar-expand-lg fixed-top barre" aria-label="Navigation principale">
  <div class="container">
    <a class="navbar-brand marque" href="/">
      <img class="marque-signe" src="/assets/gulli-mark.png" width="43" height="60" alt="" decoding="async">
      <span class="marque-mot">Gulli<span class="fy">FY</span></span>
    </a>
    <button class="navbar-toggler" type="button" data-bs-toggle="collapse" data-bs-target="#menu"
            aria-controls="menu" aria-expanded="false" aria-label="Ouvrir le menu">
      <span class="navbar-toggler-icon"></span>
    </button>
    <div class="collapse navbar-collapse" id="menu">
      <ul class="navbar-nav mx-lg-auto">
        <li class="nav-item"><a class="nav-link" href="#fonctions">Fonctions</a></li>
        <li class="nav-item"><a class="nav-link" href="#ecrans">Écrans</a></li>
        <li class="nav-item"><a class="nav-link" href="#installation">Installation</a></li>
        <li class="nav-item"><a class="nav-link" href="#serveur">Serveur</a></li>
        <li class="nav-item"><a class="nav-link" href="#nouveautes">Nouveautés</a></li>
        <li class="nav-item"><a class="nav-link" href="#faq">FAQ</a></li>
      </ul>
      <a class="btn btn-gulli btn-sm-gulli" href="#installation">Commencer</a>
    </div>
  </div>
</nav>

<main id="contenu">

  <!-- ===== Héros ===== -->
  <header class="heros">
    <div class="container">
      <div class="row align-items-center g-4 g-lg-5">
        <div class="col-lg-6">
          <?php if ($version): ?>
            <a class="pastille-version" href="#nouveautes">
              <span class="point" aria-hidden="true"></span>
              Version <?= e($version) ?><?= $dateVersion ? ' · ' . e($dateVersion) : '' ?>
            </a>
          <?php endif; ?>
          <h1 class="heros-titre">Toute ta musique.<br><span class="degrade">Chez toi, sur tous tes écrans.</span></h1>
          <p class="heros-texte">GulliFY lit la bibliothèque rangée sur ton disque — téléphone, voiture,
            télé et navigateur. Pas d'abonnement, pas de catalogue loué : tes fichiers, ton serveur,
            et une app qui connaît tes goûts.</p>
          <div class="d-flex flex-wrap gap-3 mt-4">
            <a class="btn btn-gulli btn-lg" href="#installation">
              Installer mon serveur <?= icone('fleche') ?>
            </a>
            <a class="btn btn-contour btn-lg" href="<?= APK_LATEST ?>">
              <?= icone('telecharger') ?> L'app Android
              <?php if ($poids): ?><span class="poids"><?= (int)$poids ?> Mo</span><?php endif; ?>
            </a>
          </div>
          <ul class="confiance">
            <li><?= icone('coche') ?>Gratuit</li>
            <li><?= icone('coche') ?>Logiciel libre (AGPL-3.0)</li>
            <li><?= icone('coche') ?>Sans pub ni abonnement</li>
          </ul>
          <p class="deja">Déjà un serveur ? Il vit à <strong>ton-nom.gullify.app</strong> : ouvre cette adresse, c'est ton app.</p>
        </div>
        <div class="col-lg-6">
          <div class="trio" aria-label="Captures de l'app GulliFY sur téléphone">
            <?= telephone('tel-album', "Un album : la pochette en grand, Lecture et lecture aléatoire, la liste des titres", 'trio-gauche') ?>
            <?= telephone('tel-accueil', "L'accueil : recherche, Découvrir, et les mix « Pour toi » faits avec tes goûts", 'trio-centre') ?>
            <?= telephone('tel-lecteur', "Le lecteur plein écran avec la forme d'onde du titre", 'trio-droite') ?>
          </div>
        </div>
      </div>
    </div>
  </header>

  <!-- ===== Partout ===== -->
  <section class="bandeau-plateformes" aria-label="Où GulliFY fonctionne">
    <div class="container">
      <p class="bandeau-titre">Une seule app, partout</p>
      <ul class="plateformes">
        <li><?= icone('telephone') ?>Android</li>
        <li><?= icone('voiture') ?>Android Auto</li>
        <li><?= icone('tele') ?>Google TV</li>
        <li><?= icone('navigateur') ?>Navigateur</li>
        <li><?= icone('telephone') ?>iPhone (web)</li>
        <li><?= icone('prise') ?>OpenSubsonic</li>
      </ul>
    </div>
  </section>

  <!-- ===== Fonctions ===== -->
  <section id="fonctions" class="section">
    <div class="container">
      <div class="entete-section text-center">
        <p class="surtitre">Fonctions</p>
        <h2>Tout ce qu'il y a entre ton disque et tes oreilles</h2>
        <p class="chapeau mx-auto">Une bibliothèque bien rangée, des mix qui changent chaque jour,
          une lecture soignée — et le même confort au volant comme au salon.</p>
      </div>
      <nav class="sommaire" aria-label="Sommaire des fonctions">
        <a href="#bibliotheque"><span>01</span>Bibliothèque</a>
        <a href="#pour-toi"><span>02</span>Pour toi</a>
        <a href="#lecture"><span>03</span>Lecture</a>
        <a href="#ecrans"><span>04</span>Écrans</a>
      </nav>

      <!-- 01 Bibliothèque -->
      <article id="bibliotheque" class="chapitre reveal row align-items-center g-4 g-lg-5">
        <div class="col-lg-6 order-lg-2">
          <p class="chapitre-num">01 · Bibliothèque</p>
          <h3>Tes albums, rangés comme ils le méritent</h3>
          <p class="chapitre-texte">Le scan lit tes tags, va chercher les pochettes et les photos
            d'artistes qui manquent, et range tout par artiste, album, genre et année.</p>
          <div class="row g-4 mt-1">
            <div class="col-sm-6 fonction">
              <?= icone('etiquette') ?>
              <h4>Jusqu'à trois genres</h4>
              <p>Par artiste, trouvés sur Last.fm et MusicBrainz — et tu gardes toujours le dernier mot.</p>
            </div>
            <div class="col-sm-6 fonction">
              <?= icone('carte') ?>
              <h4>L'origine des artistes</h4>
              <p>Québec, Acadie, France… pour filtrer ta scène, ou lancer tout le folk acadien d'un tap.</p>
            </div>
            <div class="col-sm-6 fonction">
              <?= icone('image') ?>
              <h4>Pochettes nettes</h4>
              <p>Les jaquettes trop petites sont remplacées par une version haute définition.</p>
            </div>
            <div class="col-sm-6 fonction">
              <?= icone('boucle') ?>
              <h4>Tout se lance d'un tap</h4>
              <p>Un artiste, un genre, une année, une playlist : « Tout lire » ou en aléatoire.</p>
            </div>
          </div>
        </div>
        <div class="col-lg-6 order-lg-1">
          <div class="duo">
            <?= telephone('tel-albums', "La bibliothèque en grille d'albums, avec l'index alphabétique", 'duo-arriere') ?>
            <?= telephone('tel-artiste', "La page d'un artiste : genre, origine, albums et titres populaires", 'duo-avant') ?>
          </div>
        </div>
      </article>

      <!-- 02 Pour toi -->
      <article id="pour-toi" class="chapitre reveal">
        <div class="row g-4 g-lg-5 align-items-end">
          <div class="col-lg-5">
            <p class="chapitre-num">02 · Pour toi</p>
            <h3>Des mix faits chaque nuit, avec tes goûts</h3>
            <p class="chapitre-texte">GulliFY apprend de ce que tu écoutes — et de ce que tu sautes.
              Chaque matin, des mix neufs t'attendent sur l'accueil, au téléphone comme dans la voiture.</p>
          </div>
          <div class="col-lg-7">
            <div class="row g-4">
              <div class="col-sm-6 fonction">
                <?= icone('lune') ?>
                <h4>Ton mix de la nuit</h4>
                <p>Des titres aimés et d'autres à redécouvrir ; un artiste trop entendu prend une pause.</p>
              </div>
              <div class="col-sm-6 fonction">
                <?= icone('carte') ?>
                <h4>Mix par scène et par style</h4>
                <p>Mix Québécois, Mix France, Mix Ska, un mix doux pour le matin…</p>
              </div>
              <div class="col-sm-6 fonction">
                <?= icone('boussole') ?>
                <h4>À découvrir</h4>
                <p>Des artistes proches de tes favoris, et les nouveautés de ceux que tu suis.</p>
              </div>
              <div class="col-sm-6 fonction">
                <?= icone('etincelle') ?>
                <h4>La musique continue ailleurs</h4>
                <p>Ta bibliothèque est à sec ? La lecture enchaîne sur YouTube Music ou Bandcamp, d'un artiste proche.</p>
              </div>
            </div>
          </div>
        </div>
        <figure class="appareil-nav mt-5">
          <div class="nav-barre" aria-hidden="true">
            <span class="nav-points"><i></i><i></i><i></i></span>
            <span class="nav-adresse">ton-nom.gullify.app</span>
          </div>
          <img src="/assets/captures/pc-accueil.webp" width="1800" height="1125" loading="lazy" decoding="async"
               alt="L'accueil de GulliFY dans un navigateur : menu à gauche, Découvrir, et une rangée de mix Pour toi">
        </figure>
      </article>

      <!-- 03 Lecture -->
      <article id="lecture" class="chapitre reveal row align-items-center g-4 g-lg-5">
        <div class="col-lg-6">
          <p class="chapitre-num">03 · Lecture</p>
          <h3>Une lecture soignée, du premier au dernier titre</h3>
          <p class="chapitre-texte">Chaque morceau est mesuré sur le serveur : le volume s'égalise,
            les fondus tombent au bon moment, et rien ne saute d'un album à l'autre.</p>
          <div class="row g-4 mt-1">
            <div class="col-sm-6 fonction">
              <?= icone('onde') ?>
              <h4>Volume égalisé, fondus</h4>
              <p>Normalisation du volume, et des titres qui se croisent en fondu, sans blanc entre les deux.</p>
            </div>
            <div class="col-sm-6 fonction">
              <?= icone('curseurs') ?>
              <h4>Égaliseur</h4>
              <p>Des préréglages, ou tes propres curseurs ; le volume est compensé pour ne jamais saturer.</p>
            </div>
            <div class="col-sm-6 fonction">
              <?= icone('micro') ?>
              <h4>Paroles et karaoké</h4>
              <p>Les paroles défilent avec la chanson ; les accords se transposent pour jouer avec.</p>
            </div>
            <div class="col-sm-6 fonction">
              <?= icone('enceinte') ?>
              <h4>Écouter sur…</h4>
              <p>Envoie ta file vers une télé ou un autre appareil du Wi-Fi ; le téléphone devient la télécommande.</p>
            </div>
            <div class="col-sm-6 fonction">
              <?= icone('minuterie') ?>
              <h4>Minuterie et réveil</h4>
              <p>La musique baisse doucement avant de s'arrêter ; elle te réveille aussi le matin.</p>
            </div>
            <div class="col-sm-6 fonction">
              <?= icone('telecharger') ?>
              <h4>Hors ligne</h4>
              <p>Garde des titres ou des playlists entières sur le téléphone ; ils se mettent à jour sur le Wi-Fi.</p>
            </div>
          </div>
        </div>
        <div class="col-lg-6">
          <div class="duo">
            <?= telephone('tel-paroles', "Les paroles synchronisées dans le lecteur, avec le bouton Karaoké", 'duo-arriere') ?>
            <?= telephone('tel-lecteur', "Le lecteur : pochette, forme d'onde, commandes, minuterie et égaliseur", 'duo-avant') ?>
          </div>
        </div>
      </article>
    </div>
  </section>

  <!-- ===== Écrans ===== -->
  <section id="ecrans" class="section section-teinte">
    <div class="container">
      <div class="entete-section text-center">
        <p class="surtitre">04 · Écrans</p>
        <h2>Au salon, au bureau, au volant</h2>
        <p class="chapeau mx-auto">Le même code et la même bibliothèque sur chaque écran, avec une
          interface pensée pour chacun.</p>
      </div>

      <figure class="appareil-tele reveal">
        <div class="tele-cadre">
          <img src="/assets/captures/tv-accueil.webp" width="1600" height="900" loading="lazy" decoding="async"
               alt="GulliFY sur Google TV : le dernier ajout, une découverte, et les mix Pour toi en pochettes">
        </div>
        <span class="tele-pied" aria-hidden="true"></span>
      </figure>

      <div class="row g-4 mt-4">
        <div class="col-md-6 col-lg-3">
          <div class="carte-ecran reveal">
            <?= icone('tele') ?>
            <h3>Google TV</h3>
            <p>Faite pour la télécommande et lisible à trois mètres : pochettes en grand, paroles plein écran, jeux à plusieurs.</p>
          </div>
        </div>
        <div class="col-md-6 col-lg-3">
          <div class="carte-ecran reveal">
            <?= icone('voiture') ?>
            <h3>Android Auto</h3>
            <p>Tes mix Pour toi et toute la bibliothèque au tableau de bord. Le menu tient bon dans les tunnels.</p>
          </div>
        </div>
        <div class="col-md-6 col-lg-3">
          <div class="carte-ecran reveal">
            <?= icone('navigateur') ?>
            <h3>Navigateur</h3>
            <p>L'app complète sur ton serveur, à installer comme une app sur Windows, Mac ou iPhone.</p>
          </div>
        </div>
        <div class="col-md-6 col-lg-3">
          <div class="carte-ecran reveal">
            <?= icone('prise') ?>
            <h3>OpenSubsonic</h3>
            <p>Symfonium, DSub, Ultrasonic et les autres se branchent sur le même serveur.</p>
          </div>
        </div>
      </div>

      <div class="row g-4 mt-2">
        <div class="col-lg-6">
          <figure class="appareil-tele petit">
            <div class="tele-cadre">
              <img src="/assets/captures/tv-lecteur.webp" width="1600" height="900" loading="lazy" decoding="async"
                   alt="Le lecteur sur la télé : pochette, forme d'onde, commandes de la télécommande et titres à suivre">
            </div>
          </figure>
        </div>
        <div class="col-lg-6">
          <figure class="appareil-nav petit">
            <div class="nav-barre" aria-hidden="true">
              <span class="nav-points"><i></i><i></i><i></i></span>
              <span class="nav-adresse">ton-nom.gullify.app</span>
            </div>
            <img src="/assets/captures/pc-lecteur.webp" width="1800" height="1125" loading="lazy" decoding="async"
                 alt="Le lecteur dans le navigateur : grande pochette et file d'attente à droite">
          </figure>
        </div>
      </div>
    </div>
  </section>

  <!-- ===== Aussi inclus ===== -->
  <section class="section">
    <div class="container">
      <div class="entete-section text-center">
        <p class="surtitre">Aussi inclus</p>
        <h2>Et tout le reste</h2>
      </div>
      <div class="row g-4">
        <div class="col-sm-6 col-lg-3"><div class="inclus reveal"><?= icone('telecharger') ?><h3>Ajouter à ta bibliothèque</h3><p>Trouve un album sur YouTube Music ou Bandcamp : un tap, et il arrive dans tes dossiers.</p></div></div>
        <div class="col-sm-6 col-lg-3"><div class="inclus reveal"><?= icone('radio') ?><h3>Radios</h3><p>Les radios web, avec leur logo, et les tiennes en plus.</p></div></div>
        <div class="col-sm-6 col-lg-3"><div class="inclus reveal"><?= icone('podcast') ?><h3>Podcasts</h3><p>Cherche, abonne-toi, reprends l'épisode là où tu l'avais laissé.</p></div></div>
        <div class="col-sm-6 col-lg-3"><div class="inclus reveal"><?= icone('manette') ?><h3>Jeux musicaux</h3><p>Blind test, pochette mystère, frise des années : chacun son téléphone, la télé arbitre.</p></div></div>
        <div class="col-sm-6 col-lg-3"><div class="inclus reveal"><?= icone('personnes') ?><h3>Toute la maison</h3><p>Un compte par personne : sa musique, ses favoris, ses mix. L'aléatoire de toute la maison en voiture.</p></div></div>
        <div class="col-sm-6 col-lg-3"><div class="inclus reveal"><?= icone('stats') ?><h3>Statistiques</h3><p>Tes artistes, albums et titres les plus écoutés, en un coup d'œil.</p></div></div>
        <div class="col-sm-6 col-lg-3"><div class="inclus reveal"><?= icone('cloche') ?><h3>Nouveautés de tes artistes</h3><p>Un nouvel album de quelqu'un que tu écoutes ? Tu le sais.</p></div></div>
        <div class="col-sm-6 col-lg-3"><div class="inclus reveal"><?= icone('boucle') ?><h3>Mises à jour toutes seules</h3><p>L'app se met à jour d'elle-même ; le serveur, d'un tap depuis l'app.</p></div></div>
      </div>
    </div>
  </section>

  <!-- ===== Installation ===== -->
  <section id="installation" class="section section-teinte">
    <div class="container">
      <div class="row g-4 g-lg-5 align-items-center">
        <div class="col-lg-5">
          <p class="surtitre">Installation</p>
          <h2>Un fichier, et ton serveur tourne</h2>
          <p class="chapeau">L'installateur pose ce qu'il faut, te donne une adresse à toi, ouvre ton
            routeur et démarre ton serveur. Tu réponds à trois questions — ton adresse, ta musique,
            ton compte.</p>
          <div class="d-flex flex-wrap gap-3 mt-4">
            <a class="btn btn-gulli btn-lg" href="<?= INSTALLATEUR ?>windows-amd64.exe" id="pour-windows">
              <?= icone('telecharger') ?> Pour Windows
              <?php if ($p = poidsInstallateur('windows-amd64.exe')): ?><span class="poids"><?= $p ?> Mo</span><?php endif ?>
            </a>
            <a class="btn btn-contour btn-lg" href="<?= INSTALLATEUR ?>linux-amd64" id="pour-linux">
              Pour Linux
              <?php if ($p = poidsInstallateur('linux-amd64')): ?><span class="poids"><?= $p ?> Mo</span><?php endif ?>
            </a>
          </div>
          <p class="petit-texte mt-3">macOS : bientôt.</p>
        </div>
        <div class="col-lg-7">
          <ol class="etapes">
            <li>
              <span class="etape-num">1</span>
              <div><h3>Tu le lances</h3>
                <p>Une page s'ouvre dans ton navigateur. C'est elle qui te guide, du début à la fin.</p></div>
            </li>
            <li>
              <span class="etape-num">2</span>
              <div><h3>Tu choisis ton adresse</h3>
                <p>Un nom court, facile à dicter : il devient <em>ton-nom</em>.gullify.app, même quand ton
                  fournisseur change ton adresse IP.</p></div>
            </li>
            <li>
              <span class="etape-num">3</span>
              <div><h3>Tu montres ta musique</h3>
                <p>Le dossier où elle est rangée. Elle n'en bouge pas : GulliFY la lit, et y range ce que tu
                  télécharges.</p></div>
            </li>
            <li>
              <span class="etape-num">4</span>
              <div><h3>Le téléphone et la télé</h3>
                <p>Installe l'app Android et saisis ton adresse. Sur un téléviseur, tape
                  <kbd>gullify.app/tv</kbd> à la télécommande — <a href="/tv?page=1">la marche à suivre</a>.</p></div>
            </li>
          </ol>
          <div class="note-windows">
            <strong>Windows dira « Éditeur inconnu ».</strong> C'est normal : le programme n'est pas signé —
            une signature coûte quelques centaines de dollars par an, que GulliFY ne fait payer à personne.
            Clique sur <em>Informations complémentaires</em>, puis <em>Exécuter quand même</em>.
          </div>
        </div>
      </div>
    </div>
  </section>

  <!-- ===== Serveur ===== -->
  <section id="serveur" class="section">
    <div class="container">
      <div class="row g-4 g-lg-5">
        <div class="col-lg-6">
          <p class="surtitre">Le serveur</p>
          <h2>Le serveur aussi est à toi</h2>
          <p class="chapeau">Un vieil ordinateur, un petit serveur ou un VPS : la musique ne quitte pas ton
            disque, et le code est ouvert — tu peux le lire, le modifier, le faire tourner sans nous.</p>
          <ul class="faits">
            <li><?= icone('serveur') ?><div><h3>Trois conteneurs</h3><p>Docker Compose monte l'app, la base et Caddy, qui va chercher seul le certificat de ton domaine.</p></div></li>
            <li><?= icone('biblio') ?><div><h3>Tes dossiers, tels quels</h3><p>Un disque local ou un accès SFTP ; MP3, FLAC, M4A, Ogg, Opus, WAV, AIFF…</p></div></li>
            <li><?= icone('bouclier') ?><div><h3>Tes écoutes restent chez toi</h3><p>Pas de pistage : ta bibliothèque, tes favoris et ton historique vivent sur ton serveur.</p></div></li>
          </ul>
        </div>
        <div class="col-lg-6">
          <div class="console">
            <div class="console-barre" aria-hidden="true"><span class="nav-points"><i></i><i></i><i></i></span><span>Installation à la main</span></div>
<pre><code><span class="invite">$</span> git clone https://github.com/gullify/gullify.git
<span class="invite">$</span> cd gullify
<span class="invite">$</span> cp .env.example .env   <span class="commentaire"># domaine, mots de passe</span>
<span class="invite">$</span> docker compose up -d</code></pre>
            <p class="console-note">Ouvre ensuite ton domaine : l'assistant crée le premier compte et lance le premier scan.</p>
          </div>
          <div class="d-flex flex-wrap align-items-center gap-3 mt-4">
            <a class="btn btn-contour" href="https://github.com/gullify/gullify"><?= icone('code') ?> Le code sur GitHub</a>
            <span class="petit-texte">Logiciel libre — <a href="https://www.gnu.org/licenses/agpl-3.0.html">AGPL-3.0</a></span>
          </div>
        </div>
      </div>

      <div class="fiche mt-5">
        <h3 class="fiche-titre">Fiche technique</h3>
        <dl class="row g-0">
          <dt class="col-sm-4 col-lg-3">Apps</dt><dd class="col-sm-8 col-lg-9">Android (téléphone et tablette), Android Auto, Google TV, navigateur (installable sur Windows, macOS, iPhone)</dd>
          <dt class="col-sm-4 col-lg-3">Serveur</dt><dd class="col-sm-8 col-lg-9">PHP 8 et MySQL dans Docker ; installateur pour Windows et Linux</dd>
          <dt class="col-sm-4 col-lg-3">Formats</dt><dd class="col-sm-8 col-lg-9">MP3, FLAC, M4A/AAC, Ogg Vorbis, Opus, WAV, AIFF</dd>
          <dt class="col-sm-4 col-lg-3">Compatibilité</dt><dd class="col-sm-8 col-lg-9">API OpenSubsonic pour les lecteurs tiers</dd>
          <dt class="col-sm-4 col-lg-3">Prix</dt><dd class="col-sm-8 col-lg-9">Gratuit, sans publicité ni abonnement</dd>
          <dt class="col-sm-4 col-lg-3">Licence</dt><dd class="col-sm-8 col-lg-9">AGPL-3.0</dd>
          <?php if ($version): ?>
          <dt class="col-sm-4 col-lg-3">Dernière version</dt><dd class="col-sm-8 col-lg-9">App <?= e($version) ?><?= $dateVersion ? ', le ' . e($dateVersion) : '' ?></dd>
          <?php endif; ?>
        </dl>
      </div>
    </div>
  </section>

  <!-- ===== Nouveautés ===== -->
  <section id="nouveautes" class="section section-teinte">
    <div class="container">
      <div class="entete-section text-center">
        <p class="surtitre">Nouveautés</p>
        <h2>Une app qui bouge chaque semaine</h2>
        <p class="chapeau mx-auto">L'app se met à jour toute seule : les nouveautés arrivent sans rien faire.</p>
      </div>
      <div class="carte-version">
        <?php if ($version): ?>
          <p class="version-etiquette">Version <?= e($version) ?><?= $dateVersion ? ' · ' . e($dateVersion) : '' ?></p>
        <?php endif; ?>
        <?php if ($notesDetail): ?>
          <ul class="version-liste">
            <?php foreach ($notesDetail as $n): ?><li><?= e((string)$n) ?></li><?php endforeach; ?>
          </ul>
        <?php elseif ($notes): ?>
          <p class="version-notes"><?= e($notes) ?></p>
        <?php endif; ?>
        <?php if ($historique): ?>
          <details class="historique">
            <summary>Toutes les versions précédentes (<?= count($historique) ?>)</summary>
            <?php foreach ($historique as $v): ?>
              <div class="historique-version">
                <h3><?= e($v['version']) ?></h3>
                <ul class="version-liste">
                  <?php foreach ($v['notes'] as $n): ?><li><?= e((string)$n) ?></li><?php endforeach; ?>
                </ul>
              </div>
            <?php endforeach; ?>
          </details>
        <?php endif; ?>
      </div>
    </div>
  </section>

  <!-- ===== FAQ ===== -->
  <section id="faq" class="section">
    <div class="container">
      <div class="entete-section text-center">
        <p class="surtitre">Questions</p>
        <h2>Questions fréquentes</h2>
      </div>
      <div class="accordion faq mx-auto" id="questions">
        <?php
        $faq = [
            ["C'est vraiment gratuit ?",
             "Oui. L'app, le serveur et l'installateur sont gratuits, sans publicité ni abonnement. Le code est libre (AGPL-3.0)."],
            ["Ma musique part-elle sur internet ?",
             "Non. Elle reste sur ton disque ; tes appareils la lisent directement depuis ton serveur. Pour les pochettes, les genres et les paroles, le serveur interroge des services publics (MusicBrainz, Last.fm, Deezer…) avec des noms d'artistes, d'albums et de titres seulement."],
            ["Faut-il un ordinateur allumé en permanence ?",
             "Ton serveur doit être allumé pour qu'on l'écoute à distance : un vieil ordinateur, un petit serveur maison ou un VPS font l'affaire. Les titres gardés sur le téléphone, eux, s'écoutent sans lui."],
            ["Et sur iPhone ?",
             "Ouvre l'adresse de ton serveur dans Safari, puis « Sur l'écran d'accueil » : l'app web s'installe comme une app. Les lecteurs compatibles OpenSubsonic fonctionnent aussi."],
            ["Je peux garder mon lecteur préféré ?",
             "Oui. Le serveur parle OpenSubsonic : Symfonium, DSub, Ultrasonic et les autres s'y connectent, en même temps que les apps GulliFY."],
            ["Plusieurs personnes peuvent l'utiliser ?",
             "Oui. Chaque personne de la maison a son compte : sa bibliothèque, ses favoris, son historique et ses mix Pour toi."],
            ["Ça marche sans réseau ?",
             "Sur Android, oui : garde des titres ou des playlists entières sur le téléphone. Une playlist gardée se complète toute seule quand tu passes sur le Wi-Fi."],
            ["Comment se font les mises à jour ?",
             "L'app Android se met à jour d'elle-même, l'app web suit le serveur, et le serveur se met à jour depuis l'app, en un tap."],
        ];
        foreach ($faq as $i => [$q, $r]): ?>
          <div class="accordion-item">
            <h3 class="accordion-header">
              <button class="accordion-button collapsed" type="button" data-bs-toggle="collapse"
                      data-bs-target="#q<?= $i ?>" aria-expanded="false" aria-controls="q<?= $i ?>"><?= e($q) ?></button>
            </h3>
            <div id="q<?= $i ?>" class="accordion-collapse collapse" data-bs-parent="#questions">
              <div class="accordion-body"><?= e($r) ?></div>
            </div>
          </div>
        <?php endforeach; ?>
      </div>
    </div>
  </section>

  <!-- ===== Appel final ===== -->
  <section class="appel">
    <div class="container">
      <div class="appel-cadre">
        <div>
          <h2>Ta musique t'attend.</h2>
          <p>Installe ton serveur en quelques minutes, puis l'app sur tous tes écrans.</p>
        </div>
        <div class="d-flex flex-wrap gap-3">
          <a class="btn btn-gulli btn-lg" href="#installation">Installer mon serveur <?= icone('fleche') ?></a>
          <a class="btn btn-contour btn-lg" href="<?= APK_LATEST ?>"><?= icone('telecharger') ?> L'app Android</a>
        </div>
      </div>
    </div>
  </section>

</main>

<a class="haut" href="#contenu" aria-label="Revenir en haut de la page">
  <svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true" focusable="false"><path d="M12 19V6m0 0-6 6m6-6 6 6" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/></svg>
</a>

<footer class="pied">
  <div class="container">
    <div class="row g-4">
      <div class="col-lg-4">
        <a class="marque petite" href="/">
          <img class="marque-signe" src="/assets/gulli-mark.png" width="43" height="60" alt="" decoding="async">
          <span class="marque-mot">Gulli<span class="fy">FY</span></span>
        </a>
        <p class="pied-note">Ta musique, sur ton serveur<?= $version ? ' — app v' . e($version) : '' ?>.</p>
      </div>
      <div class="col-6 col-lg-2">
        <h2 class="pied-titre">L'app</h2>
        <ul class="pied-liens">
          <li><a href="#fonctions">Fonctions</a></li>
          <li><a href="#ecrans">Écrans</a></li>
          <li><a href="#nouveautes">Nouveautés</a></li>
          <li><a href="<?= APK_LATEST ?>">Télécharger l'APK</a></li>
        </ul>
      </div>
      <div class="col-6 col-lg-2">
        <h2 class="pied-titre">Installer</h2>
        <ul class="pied-liens">
          <li><a href="#installation">Ton serveur</a></li>
          <li><a href="/tv?page=1">Google TV</a></li>
          <li><a href="#faq">Questions</a></li>
        </ul>
      </div>
      <div class="col-6 col-lg-2">
        <h2 class="pied-titre">Code</h2>
        <ul class="pied-liens">
          <li><a href="https://github.com/gullify/gullify">GitHub</a></li>
          <li><a href="https://www.gnu.org/licenses/agpl-3.0.html">AGPL-3.0</a></li>
        </ul>
      </div>
      <div class="col-6 col-lg-2">
        <h2 class="pied-titre">La gamme</h2>
        <ul class="pied-liens">
          <li><span class="nom">Gulli<span class="fy">FY</span></span></li>
          <li><a href="https://vr.madeli.co"><span class="nom">Gulli<span class="suffixe-vr">VR</span></span></a></li>
        </ul>
      </div>
    </div>
  </div>
</footer>

</body>
</html>
