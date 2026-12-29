# GulliFY — notes pour Claude

Serveur de musique (PHP 8.2 + MySQL, sans framework) et app Flutter `app/` (APK + web servi dans
`public/app`). Lire aussi `~/cerveau/AGENTS.md` (l'atelier) et `~/gullios/CONTRAT-GESTION.md`.

- Schéma : `setup/schema.sql` (installations neuves) + `AppConfig::runMigrations()` (colonnes ajoutées
  aux bases existantes, à la première connexion). Toute colonne nouvelle va aux DEUX endroits.
- Publication : `./build-app.sh "notes"` (APK + `version.json` sur download.gullify.app, puis le web),
  et pour le serveur : monter `VERSION`, puis `./scripts/publier-image.sh "notes"` (image + `serveur.json`).
  Toute commande qui lance Gradle passe par `flock ~/.verrou-gradle …`.
- Vitrine (gullify.app, `public/index.php`) : « Nouveautés » lit `public/download/version.json` et
  `historique.json` (exporté de `app/lib/changelog.dart` par `build-app.sh`). `public/download` et
  `public/app` sont montés dans le conteneur (override = lien vers `~/gullify-server/`) : ils suivent
  chaque version sans rebuild ; `index.php` et `assets/`, eux, sont dans l'image.
  Depuis la refonte (déc. 2026) : Bootstrap 5.3.9 servi d'ici (`assets/vendor/`), styles dans
  `assets/vitrine.css`, VRAIES captures dans `assets/captures/*.webp` (bibliothèque de la maison, accord
  de Maxime ; `site.css` ne sert plus qu'à `confirmer-serveur.php`). Mettre la page en ligne =
  `docker compose build app && docker compose up -d --no-deps --no-build app`.
- Essais : `scripts/test-*.php`. Le contrat de gestion : `scripts/test-maison-gestion.php`, sur une base
  MySQL JETABLE seulement (il efface des comptes ; exige `TEST_JETABLE=oui`, voir son en-tête).

## « Ma maison » — contrat de gestion v2 (`scripts/maison-gestion.php`)
- On se connecte par NOM D'UTILISATEUR : pas de courriel. `modifier` accepte `nom=` (nom affiché,
  `full_name`) ; `courriel=` répond une erreur. Le nom d'utilisateur ne change jamais (il range les
  favoris, listes, historique).
- Secret temporaire (`creer`, `reinitialiser`, `definir`) → `users.must_change_password = 1` :
  la connexion réussit avec `doit_changer: true`, puis tout répond 403 `changement_requis`
  (API v2, points d'entrée historiques via `auth_required.php`, `stream.php`) sauf
  `auth.php?action=me|logout|change_password`. Subsonic (`public/rest`) refuse ce compte
  et ne retient jamais le mot de passe temporaire. Nouveau mot de passe : 8 caractères au moins.
- Compte désactivé : connexion refusée (« Ce compte est désactivé. », seulement si le mot de passe
  est bon), sessions et mot de passe Subsonic révoqués, Subsonic refusé.

### Politique de `supprimer`
Supprimés : le compte, ses sessions (appareils), sa photo, ses listes de lecture, ses favoris (titres,
artistes, albums), son historique d'écoute, ses notifications, genres perso, radios perso et réglages
radio, abonnements et progression de podcasts, liens de partage, son profil de goûts « Pour toi » (`gouts_*`), et l'INDEX de sa bibliothèque en base
(`artists`/`albums`/`songs`/`library_stats` à son nom — reconstruit par un scan, comme le fait déjà
un rescan complet). La MUSIQUE (les fichiers) n'est JAMAIS touchée. Refusé pour le dernier
administrateur. GulliFY n'a pas de « données précieuses orphelines » : rien d'autre n'est refusé.

## Comptes de la maison (`~/gullios/CONTRAT-COMPTES.md`, serveur 1.5.0, app 3.81.0)
- Double mode, côté SERVEUR seulement : `COMPTES_URL` (+ `COMPTES_JETON`) absent du `.env` → tout
  comme avant. Présent → `auth.php?action=login` prend `{courriel, password}` et passe par Comptes
  (`src/Comptes.php`) ; la connexion par nom d'utilisateur est refusée partout (`Auth::verifyPassword`).
  `ping.php` dit au client le mode : `connexion: courriel | nom_utilisateur`.
- Compte local trouvé par `users.compte_id` (+ `email` recopié), créé à la 1re connexion : non admin,
  `music_directory = '.'`, nom d'utilisateur tiré du nom, mot de passe local aléatoire inutilisé.
  Photo de Comptes recopiée si `photo: true` (jamais retirée localement).
- `change_password` → POST `/changer` (10 car.), lève `must_change_password`, ferme les autres sessions.
- Gestion : `lier <id> <compte_id>` (efface l'ancien mot de passe Subsonic retenu), `personnes` rend
  `compte_id` et `courriel` ; `creer` / `reinitialiser` / `definir` → erreur « gérés par les comptes ».
- Subsonic en mode Comptes : SEUL le mot de passe d'application (`auth.php?action=subsonic`,
  `subsonic_generer` — montré une fois —, `subsonic_revoquer` ; colonne `subsonic_password`) ouvre
  `/rest` ; `u` = nom d'utilisateur GulliFY ou courriel. Écran app : Paramètres → Clients Subsonic.
- `empreinte <id>` (contrat v1.1, serveur 1.6.0) : `password_hash` tel que stocké, pour l'import dans Comptes à la
  bascule (jamais affiché ; refusé si `must_change_password` ou format ni bcrypt ni argon2). Essais dans
  `scripts/test-maison-gestion.php`.
- Essais : `scripts/test-comptes.php` (faux Comptes `scripts/test-comptes-faux.php`), base jetable.

## Genres multiples et origine (serveur 1.20.0, app 3.93.0)
- Un artiste a jusqu'à 3 genres (`artiste_genres`, rang 0 = principal, recopié dans `artists.genre` pour
  Subsonic, les jeux et les vieux écrans) et une ORIGINE à part (`artists.origine` : liste fermée de
  `src/Origine.php` — Québec, Acadie, Canada, France…). Helper : `src/ArtisteGenres.php`.
- Sources (`GenreLookup::suggest`) : Last.fm d'abord (clé `LASTFM_API_KEY`), puis MusicBrainz, Deezer,
  Apple Music. Origine : étiquettes Last.fm, sinon région MusicBrainz (on remonte la ville → province).
  « canadian » et « french » sont ambigus (langue, Québec) : MusicBrainz tranche quand il sait.
- `scan-genres.php` sans `--force` : artistes sans genre + ceux pas encore analysés (`genres_analyse`) ;
  garde le principal, ajoute secondaires et origine, nettoie les genres bruts (« Music », « Indie »).
  `genres_manuel` / `origine_manuelle` (posés par l'app) : jamais touchés, même avec `--force`.
- API : `get_artists_by_genre` (+ `origine=`), `get_origines`, `get_all_albums&origine=`,
  `set_artist_genres` (genres JSON + `origine`), `GameSource` accepte `origines` (croisé au vivier).

## Lecture automatique hors de la bibliothèque (serveur 1.21.0, app 3.95.0)
- `pour-toi.php?action=suite&ailleurs=1` (+ `artistes=` noms séparés par `\n`, `exclus_ext=yt:ID,bc:ID`) :
  `GoutsRadio::suite` sans replis (genre/favoris) ; si la bibliothèque est « à sec » (`etat.sec` :
  moins de 4 artistes proches) ou ne remplit pas `n`, `src/GoutsAilleurs.php` ajoute jusqu'à 5 titres
  d'artistes proches qu'on n'a pas (`artistes_similaires` + `gouts_choix`), un par artiste, YouTube Music
  (`ytmusic_search.py top_songs`, artiste vérifié) puis Bandcamp. Cache par artiste dans
  `/tmp/gullify-ailleurs` (14 j, 1 j si vide). Fiche d'ailleurs = `externe` au lieu d'`id`.
  Rien du tout → l'ancienne suite avec replis. Sans `ailleurs=1` (vieilles apps) : inchangé.
- App : `suiteMixte`, fiches `ailleursMediaItem` (extras `previewVideoId` ou `bandcampTrack`, `bcUrl`,
  `sourceAlbum`), `ailleursKeyOf`. Un titre d'ailleurs (pré-écoute de la recherche comprise) a sa suite.
  Bouton « Télécharger » du lecteur (`widgets/download_ailleurs_button.dart`) à la place du cœur.
- Essais : `scripts/test-gouts.php` (section « Ailleurs »), `app/test/ailleurs_test.dart`.

## Aléatoire de la maison en voiture (serveur 1.22.0, app 3.97.0)
- `users.php?action=random&user=X` (une autre personne, compte actif) ou `user=*` (toute la maison, la sienne
  comprise, dédoublonnée par `file_path`) : même forme que `library.php random_songs`.
- Android Auto : Bibliothèque → « Bibliothèques de la maison » (`BrowseIds.maison`), éléments jouables
  `MAISON_SHUFFLE_<username|*>`. Essai : `app/test/aa_play_all_test.dart`.

## Normalisation et titres des autres (serveur 1.22.1, app 3.98.0)
- `song_transitions` mesure aussi les titres des autres comptes ACTIFS de la maison, sous la racine de leur
  propriétaire (`TransitionAnalysis::forSongs`). Sans ça, l'aléatoire de la maison jouait sans mesure.
- App : un titre sans mesure reprend `_normBase` (volume normalisé SANS `headroomGain`), jamais `_trackVolume`
  (qui contient déjà la compensation : la remultiplier faisait fondre le son titre après titre).

## Mix « Pour toi » variés (serveur 1.24.0)
- `GoutsRayons::remplirMix` : ~45 % de connus ; un titre entendu depuis < 21 jours recule (jusqu'à −0,8),
  un titre déjà dans les mix/moments d'hier aussi (−0,35, `titresDejaProposes`) ; 3 titres par artiste
  au plus (desserré si le mix ferait < 15) ; « à redécouvrir » = jamais joué OU score ≤ 0,15.
- Origine (`artists.origine`, 1.24.1) : seules les SCÈNES francophones coupent un groupe (`SCENES` : Québec,
  Acadie, France = France/Belgique/Suisse ; ≥ 3 artistes) → « Mix Québécois », « Mix France », « Mix Folk · Acadie ».
  « Canada » est ambigu (souvent du Québec ou d'Acadie) : il suit ses voisins et passe dans un mix QC/Acadie
  (`memeLieu`). États-Unis, Scandinavie… ne coupent rien (le punk suédois reste avec le californien).
  Un mix nommé d'une étiquette de lieu (`origineDuTag`) ne garde que ce lieu, et ses voisins ajoutés aussi.
  `contenu.origine` passé au modèle qui nomme les mix. Vérifié sur une COPIE de la base de la maison
  (mysqldump vers un MySQL jetable) : 0–16 % de titres repris d'une nuit à l'autre, Mix Québécois pur.
- Mix de style (`mixesDeStyle`, `contenu.style`) : jusqu'à 3, pour les étiquettes du profil (pas larges,
  pas de lieu, pas « punk » si « punk rock » existe) portées (≥ 0,25) par ≥ 5 artistes de la bibliothèque, même jamais écoutés, sans voisins.
- Mix du matin : sans artistes « intenses » (`GoutsRayons::intense` sur genres + étiquettes ≥ 0,4 :
  métal, hardcore, punk…) ; repli sur l'ancien mix si ça ne fait pas 12 titres.
- Fatigue d'ARTISTE (serveur 1.25.0, `GoutsRayons::fatigue`, 0..1 : écoutes des 10 derniers jours pondérées + titres dans les mix
  d'hier, 8 écoutes = 1) : −0,6 au score, 3/2/1 titre par mix, et plafond sur la NUIT tous mix confondus
  (`$ctx['servis']` : 6/4/2). Un mix trop court se desserre (fatigué : +1). Mix du moment : 12 artistes de l'heure
  + jusqu'à 12 autres non fatigués. Sous-titre/images (`vedettes`) : les moins entendus d'abord. Sur la copie de la
  maison : 174 → 214 artistes sur 3 nuits, Plume 44 → 6 titres.
- Essais : `scripts/test-gouts.php`, section « Mix variés ».

## Android Auto : le menu survit aux coupures (app 3.101.0)
- `lib/audio/menu_cache.dart` (`handler.menus`) : chaque catégorie réussie (`_getCategory`) est retenue ;
  un échec ressert la dernière réponse avec « Actualiser » (`RETRY_<id>`) en tête (`_repliGarde`), au lieu du
  seul « Réessayer » + téléchargements. L'accueil et la section Pour toi (`SECTION_POURTOI`) sont aussi sur le
  disque (`aa_menu.json`) : app relancée sans réseau = accueil entier.
- Pour toi qui échoue SEUL : section gardée + `_rechargerPourToi` (boucle de réessai → `notifyChildrenChanged(home)`).
  Avant, un délai de 8 s une seule fois faisait disparaître la section jusqu'au lendemain.
- `_playPourToi` : trois essais (`rayonReessai`). Cache oublié à la déconnexion (jeton parti, PAS sur
  `needsLogin` avec jeton = hors réseau) et au changement serveur ↔ dossier local.
- Essais : `app/test/aa_menu_garde_test.dart`.

## Playlists gardées sur le téléphone (app 3.102.0)
- `state/offline.dart` : chaque titre téléchargé porte ses RAISONS (`OfflineSong.sources` : `manual` ou
  `pl:<id>`) ; il ne quitte le téléphone que quand plus aucune ne le retient (`release`). Un index d'avant =
  tout `manual`. `_commit` pose l'état AVANT d'écrire le fichier (sinon deux téléchargements voisins se
  perdent une raison) ; `offlineDirProvider` / `offlineFetcherProvider` se remplacent dans les essais.
- `state/offline_playlists.dart` (`offlinePlaylistsProvider`, fichier `offline/playlists.json`) : la liste
  ordonnée de chaque playlist suivie + `suivre` / `oublier` / `serveurDit` / `toutMettreAJour` / `completer`.
  Ajouts auto SEULEMENT sur Wi-Fi ou câble (`OfflineNetwork`, connectivity_plus) ; la liste, elle, se met à
  jour toujours. `offlineAutoSyncProvider` (watché dans `shell_screen`) : à l'ouverture et à chaque
  changement de réseau. Playlist supprimée ailleurs (`not_found`) → plus suivie.
- `playlistSongsProvider` / `playlistsProvider` : sans réseau, la copie gardée ; une playlist supprimée
  (404) ou une session perdue ne passe PAS par la copie.
- Écran : bouton à 3 états (pas gardée / incomplète / complète) + ligne d'état (`playlist_screen.dart`).
- Choix : un titre retiré de la playlist est supprimé ; « Tout supprimer » (Téléchargements) oublie aussi les
  playlists ; supprimer UN titre depuis Téléchargements ne le retire pas de la playlist (il redescend au
  prochain passage sur Wi-Fi). Pas de mise à jour app fermée (il faudrait WorkManager).
- Essais : `app/test/offline_playlists_test.dart` (20), `app/test/playlist_telecharger_test.dart` (2).

## Livres audio (serveur 1.26.0, app 3.105.0)
- Dossier `Livres audio` à la RACINE de la musique de chacun (`Maxime/Livres audio/…`) : le scan de la musique le
  saute (`Scanner::scanDirectoryRecursive`, `countFilesRecursive`) et appelle `Livres::scanner($user)` à la fin.
  Index à part (`src/Livres.php`) : `livres`, `livre_pistes`, `livre_chapitres`, `livre_progression` (schema.sql +
  `runMigrations`). Un livre = un dossier qui contient de l'audio (sous-dossiers « CD 1 », « Disque 2 »… = disques),
  sinon on descend (Auteur/Titre, 3 niveaux) ; un fichier posé seul à la racine = un livre. Métadonnées :
  `livre.json` > tags (ffprobe : album, artist, chapitres M4B) > nom « Auteur - Titre ». Signature (noms, tailles,
  dates) : un livre inchangé n'est pas relu. Pochette : image du dossier, sinon extraite dans `DATA/cache/livres`.
- Jamais dans Subsonic, les mix, l'aléatoire ni la suite. `stream.php` trouve le propriétaire par `livre_pistes`
  (+ MIME `m4b`). API `api/v2/livres.php` (en-tête du fichier) ; la pochette accepte `?token=` (Android Auto).
- LibriVox (`src/Librivox.php`) : l'API ne filtre pas la langue et est lente → catalogue entier en cache
  (`DATA/cache/librivox/catalogue.json`, ~22 500 livres dont ~320 en français, ~80 s à ~20 min selon LibriVox),
  cron du dimanche 9 h 20 UTC + au premier besoin en arrière-plan ; en attendant, recherche directe (titre sans
  article, auteur). Téléchargement : `scripts/livre-librivox.php <user> <id>` en arrière-plan, état dans
  `DATA/cache/librivox/travaux/<md5(user)>-<id>.json`, range `Livres audio/<Auteur> - <Titre>/NN - <section>.mp3`
  + `cover.jpg` + `livre.json`. `supprimer` ne retire QUE les livres `source = librivox` (fichiers compris).
- `supprimer` d'un compte (maison-gestion) : index et progression des livres ; les fichiers restent.
- App : `kLivre`/`kLivrePiste` dans les extras = « mode livre » du lecteur (vitesse par livre, −15/+30 s =
  `rewind`/`fastForward`, suivant/précédent par chapitre dans un M4B, pas de fondu ni de normalisation, pas de
  suite). `livreProgressionSyncProvider` (coque) : toutes les 20 s, recul, pause, changement de piste ; fini =
  moins de 30 s à la fin de la dernière piste. Livres gardés sur le téléphone : `offline/livres/<id>/` (à part des
  titres). Android Auto : Bibliothèque → « Livres audio » (`LIVRE_<id>` jouable).
- Essais : `scripts/test-livres.php` (base jetable, ffmpeg, faux LibriVox `scripts/test-librivox-faux.php`),
  `app/test/livres_test.dart`.

## Livres de Radio-Canada OHdio (serveur 1.27.0, app 3.106.0)
- ÉCOUTE EN LIGNE SEULEMENT (choix de Maxime) et pour toutes les installations : rien n'est copié sur le serveur ni
  sur le téléphone. Un livre ajouté = une ligne `livres` `source = 'ohdio'` (`chemin` `ohdio/<id>`, `source_id` = id
  OHdio, `couverture` = adresse publique) ; ses pistes ont `chemin = 'ohdio:<idMedia>'`, un chapitre par piste.
  `Livres::scanner` ne les voit ni ne les retire ; `supprimer` les retire de la liste (rien d'autre).
- `src/Ohdio.php` lit les PAGES de Radio-Canada (pas d'API publique) : catalogue = cartes de la catégorie
  « Tous les livres » 1003063 (~360, une page) + ordre de « En vedette » 1011881, cache `DATA/cache/ohdio/catalogue.json`
  1 jour (l'ancien sert si la page change ou tombe) ; fiche = JSON-LD `Audiobook` de la page du livre (`hasPart`, id de
  média à la fin de l'adresse `…/<idMedia>-0`), n'importe quel slug marche. Flux : `services.radio-canada.ca/media/
  validation/v2/?appCode=medianet…&tech=hls` → liste maîtresse (cache 7 j par média).
- `detail` d'un livre OHdio ajoute `url` (HLS, Android/ExoPlayer) et `url_web` à chaque piste : le fichier AAC entier
  quand la meilleure variante n'est qu'un fichier découpé par octets (livres récents, ~70 %), sinon null → le web
  reprend la liste HLS (Safari, Chrome récent ; pas Firefox). Akamai et images.radio-canada.ca : CORS `*`.
- API : `ohdio_chercher` (q, offset, max ≤ 500), `ohdio_livre` (parties sans id de média), `ohdio_ajouter` → `livre_id`.
- App : « Trouver un livre » = `OhdioScreen` (`/livres/ohdio`, LibriVox en bouton), `OhdioFicheScreen`
  (`/livres/ohdio/:id`) ; `GullifyAudioHandler.livrePisteUrl` choisit l'adresse ; pas de « Garder sur le téléphone ».
- Essais : `scripts/test-livres.php` section « OHdio » (faux Radio-Canada `scripts/test-ohdio-faux.php`),
  `app/test/livres_test.dart` groupe « OHdio ».

## Erreurs en mots simples (app 3.107.0)
- Jamais `Text('Erreur: $e')` : `lib/widgets/erreur_lisible.dart`. Écran ou section en erreur →
  `ErreurMouette(erreur: e, onReessayer: () => ref.invalidate(...))` (`compacte: true` dans une rangée) ;
  snackbar → `messageLisible(e)` ou `messageLisible(e, contexte: 'Téléchargement non lancé')`.
- `network` → « La maison ne répond pas », ou « Ton téléphone n'a pas de réseau » (`ReseauTelephone`, suivi
  depuis `main`) ; message du serveur gardé s'il est en français (`ressembleAuFrancais`), sinon phrase générique.
- Laissés exprès : le détail technique d'un téléchargement d'APK raté (`app_update.dart`, diagnostic à distance)
  et les erreurs du dossier local. Essais : `app/test/erreur_lisible_test.dart`.

## « Reprendre ta musique » sur l'accueil (app 3.108.0)
- `widgets/musique_reprendre.dart` (`MusiqueReprendre`, `repriseMusiqueProvider`), placée au-dessus de `LivresReprendre`.
  Lit la reprise d'Android Auto (`ResumeStore`, seule la musique de `playSongs` y entre) par
  `handler.pointDeReprise()` et relance par `handler.reprendreMusique()` (= `_playResume`, `false` si rien n'est reparti).
  Visible SEULEMENT lecteur vide (`currentMediaItemProvider` nul) ; se relit sur `ResumeStore.changements`.
- Web : la reprise est gardée dans `localStorage` (`gullify.reprise`, `audio/resume_web.dart`, import conditionnel).
- Essais : `app/test/musique_reprendre_test.dart`.
- Bouton « lecture » sur un lecteur vide (app 3.109.0) : `play()` (casque, montre, voiture Bluetooth, notification)
  appelle `_playResume` quand `queue` est vide et `mediaItem` nul ; `_repriseParBouton` évite le double
  lancement. Tout lancement interne pose sa file AVANT `play()` : garder cette règle. Essais : `app/test/bouton_reprise_test.dart`.

## Statistiques par période (serveur 1.28.0, app 3.110.0)
- `stats.php?depuis=<secondes Unix>` : seulement `general` et les trois tops depuis cet instant, et `depuis` répété
  dans la réponse (un serveur d'avant ne le répète pas : l'app dit « mets-le à jour » au lieu de montrer des totaux
  faux). Sans `depuis` : la réponse d'avant, inchangée.
- C'est l'APP qui calcule le début (`PeriodeStats.debut`, `api/stats_repository.dart`), à l'heure du téléphone :
  semaine du DIMANCHE au samedi (Maxime), 1er du mois, 1er janvier. L'écran s'ouvre sur « Cette semaine » ; les graphiques, les genres et
  l'historique restent ceux de `statsProvider` (depuis toujours), relu à l'ouverture.
- Essais : `scripts/test-stats.php` (base jetable), `app/test/stats_charts_test.dart` groupe « la période ».

## DrumiFY : les notes de batterie (serveur 1.29.0)
- L'app du casque (`~/projets/batterie-vr`) demande les notes d'une chanson ; `api/v2/batterie.php` (liste, demander,
  partie, son) les rend. Table `batterie_notes` (`Batterie::assurerTable`, aussi dans `schema.sql`), une ligne par
  FICHIER : deux comptes qui demandent la même chanson partagent le calcul, chacun ne voit que ce qui est à lui.
- GulliFY ne calcule RIEN : un service hors du conteneur (`~/projets/batterie-notes/maison/`, sur la maison seulement)
  prend les demandes par `docker exec … scripts/batterie-file.php attendre` et rend le résultat par `finir`. Sans
  service vivant (`moteur` faux depuis 180 s), l'app ne montre pas le bouton. Rien à faire pour les autres serveurs.
- Résultats : `data/batterie/<clé>/{partie.json,sans.mp3,batteur.mp3}`, environ 8 Mo pour 3 minutes. La musique n'est
  jamais touchée. Le calcul (ADTOF, Demucs) est sous licence non commerciale : ne pas le mettre dans l'image publique.
- Essais : `scripts/test-batterie.php` (base jetable, sans calcul).

## PianiFY : les partitions en PDF (serveur 1.30.0)
- Même chemin que DrumiFY : `api/v2/partitions.php` (demander = le PDF tel quel dans le corps, liste, mxl, retirer), `src/Partitions.php`,
  table `partitions_pdf` (`assurerTable`, aussi dans `schema.sql`), propre à chaque compte. GulliFY ne convertit RIEN : le service
  de la maison (`~/projets/pianify/partitions/maison/`) passe par `docker exec … scripts/partitions-file.php`.
- Rien ne reste : le PDF part dès la conversion finie, le résultat dès que l'app l'a pris, les oubliés après 30 jours.
  20 Mo au plus, 5 demandes en attente par personne. Audiveris (AGPL) n'est pas dans l'image publique.
- Essais : `scripts/test-partitions.php` (base jetable, en `www-data`, sans conversion).

## PianiFY : les chansons sur tous les appareils (serveur 1.31.0)
- `api/v2/chansons.php` (liste, ajouter = le fichier tel quel dans le corps, fichier, retirer), `src/Chansons.php`, table `pianify_chansons`
  (fichier en base, propre à chaque compte, 8 Mo et 500 chansons au plus). Une chanson retirée laisse une ligne vide : les autres appareils
  la retirent alors aussi. Essais : `scripts/test-chansons.php` (base jetable, en `www-data`).

## Accords : la bonne chanson ou rien (serveur 1.32.0)
- `get_chords.php` : titre ET artiste doivent correspondre (`chords_same_song`), sinon pas de grille ; avant, la plus populaire de l'artiste
  l'emportait (« Help! » recevait « Let It Be » : 15 titres sur 53 à la maison). Recherche artiste + titre, puis titre seul. Une vieille
  grille fausse gardée en base est redemandée. GuitariFY (`~/projets/guitarify`) s'en sert. Essai : `scripts/test-accords.php` (sans réseau ni base).
