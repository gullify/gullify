/// Historique des versions, affiché dans Paramètres → Historique des versions.
/// Ajouter une entrée en tête à chaque nouvelle version livrée.
class ReleaseNote {
  const ReleaseNote(this.version, this.notes);

  final String version;
  final List<String> notes;
}

const kChangelog = <ReleaseNote>[
  ReleaseNote('3.110.0', [
    'Statistiques : choisis « Cette semaine », « Ce mois », « Cette année » ou « Depuis toujours » en haut de l\'écran pour voir tes titres, artistes et albums les plus écoutés de cette période, avec ses chiffres (serveur 1.28.0).',
  ]),
  ReleaseNote('3.109.0', [
    'App fermée, le bouton « lecture » du casque, de la montre ou de la voiture en Bluetooth reprend ta dernière écoute là où tu l\'avais laissée, avec la suite de la file. Avant, il ne se passait rien.',
  ]),
  ReleaseNote('3.108.0', [
    'Accueil : une carte « Reprendre ta musique » montre ce que tu écoutais avant de fermer l\'app (pochette, titre, où tu en étais). Un tap, et la musique repart au même titre, à la même seconde, avec la suite de la file — comme la carte des livres juste en dessous.',
    'Elle paraît seulement quand rien ne joue, sur le téléphone comme sur le web, et pas du tout si tu n\'as encore rien écouté.',
  ]),
  ReleaseNote('3.107.0', [
    'Quand la maison ne répond pas, l\'écran montre la mouette, le dit en mots simples (« La maison ne répond pas — vérifie qu\'elle est allumée ») et propose « Réessayer », au lieu d\'un message technique en anglais. Partout : accueil, bibliothèque, albums, artistes, playlists, recherche, radios, paroles, télé.',
    'Si c\'est le téléphone qui n\'a pas de réseau, l\'app le dit plutôt : « Ton téléphone n\'a pas de réseau ».',
    'Les petits messages du bas de l\'écran parlent aussi simplement : « Téléchargement non lancé : la maison ne répond pas. »',
  ]),
  ReleaseNote('3.106.1', [
    'Livres audio : avec un serveur pas encore à jour, l\'app le dit (« mets-le à jour ») au lieu d\'afficher « Unexpected response (HTTP 200) ».',
  ]),
  ReleaseNote('3.106.0', [
    'Livres audio : les livres de Radio-Canada OHdio (plus de 350, gratuits, d\'auteurs d\'ici lus par des comédiens) se trouvent d\'un tap dans « Trouver un livre », les livres en vedette d\'abord, avec une recherche par titre, auteur ou genre (serveur 1.27.0).',
    'Un livre OHdio s\'écoute en ligne seulement, directement chez Radio-Canada : rien ne se copie sur le serveur ni sur le téléphone. « Écouter » l\'ajoute à tes livres ; il se reprend où tu l\'avais laissé, comme les autres, au téléphone, en voiture et sur le web.',
    'LibriVox reste là, à côté (bouton en haut de « Trouver un livre ») : des classiques libres à télécharger dans ta bibliothèque.',
  ]),
  ReleaseNote('3.105.0', [
    'Nouveau : les livres audio. Pose tes livres dans le dossier « Livres audio » de ta musique (un dossier par livre, MP3 ou M4B) : ils ont leur bibliothèque à part (bouton livre en haut de la Bibliothèque, ou « Livres audio » dans Découvrir) et ne se mêlent jamais à la musique, aux mix ni à l\'aléatoire (serveur 1.26.0).',
    'Un livre se reprend où tu l\'avais laissé, sur le téléphone, la voiture ou le web : la carte « Reprendre ton livre » de l\'accueil le relance d\'un tap.',
    'Lecteur de livre : reculer de 15 s, avancer de 30 s, chapitres (ceux du M4B ou un par fichier), vitesse de 0,8× à 2× retenue pour chaque livre, sans fondu entre les pistes.',
    'LibriVox : cherche parmi des milliers de classiques libres (plus de 300 en français — Verne, Maupassant, Hugo, Leblanc…) et ajoute-les à ta bibliothèque d\'un tap ; le serveur les télécharge pour toi.',
    'Un livre se garde aussi sur le téléphone pour l\'écouter sans réseau, et Android Auto a ses « Livres audio » dans Bibliothèque, avec la barre d\'avancement de chacun.',
  ]),
  ReleaseNote('3.104.0', [
    'Minuterie d\'arrêt : la musique baisse doucement pendant les 20 dernières secondes au lieu de se couper net.',
    '« Fin du titre » : le titre s\'éteint sur ses dernières secondes puis la lecture s\'arrête, sans laisser entendre le début du suivant.',
  ]),
  ReleaseNote('3.103.0', [
    'Télé : tes listes « Pour toi » (mix de tes goûts, découvertes, en boucle, perles oubliées, mix du moment) ont leur rangée sur l\'accueil, juste avant les derniers ajouts. OK en lance une, en aléatoire.',
  ]),
  ReleaseNote('3.102.0', [
    'Playlists : un bouton « Télécharger » à côté de la lecture aléatoire garde la playlist sur le téléphone pour l\'écouter sans réseau. Les titres que tu y ajoutes ensuite se téléchargent aussi, seuls, quand tu es sur le Wi-Fi (à l\'ouverture de l\'app, de la playlist, et au retour du Wi-Fi) ; ceux que tu en retires s\'en vont, sauf si un autre téléchargement les garde.',
    'La playlist gardée s\'ouvre sans réseau, dans son ordre, et reste dans la liste des playlists de la bibliothèque. Une ligne dit où en est le téléchargement, et un titre qui échoue n\'arrête pas les autres.',
    'Téléchargements : « Tout supprimer » ne fait plus redescendre les playlists gardées ; un titre demandé en même temps à la main et par une playlist ne se télécharge qu\'une fois.',
  ]),
  ReleaseNote('3.101.0', [
    'Android Auto : une coupure de réseau (tunnel, coin de rang) ne vide plus le menu. La voiture garde le dernier accueil qui a marché — tes mix « Pour toi » compris — et chaque écran déjà ouvert, avec un bouton « Actualiser » en haut ; tout se recharge seul au retour du signal.',
    'Android Auto : « Pour toi » ne disparaît plus de l\'accueil quand le serveur tarde une fois ; les mix d\'avant restent et se mettent à jour d\'eux-mêmes. L\'accueil est aussi gardé sur le téléphone : relancée sans réseau, l\'app le retrouve entier.',
    'Android Auto : lancer un mix survit à une coupure d\'un instant (trois essais au lieu d\'un).',
    'Pour toi : des mix qui changent chaque jour (moins de répétitions, trois chansons par artiste au plus), le Québec, l\'Acadie et la France chacun dans son mix, des mix de style (ska, hip-hop…) et un mix du matin en douceur (serveur 1.24.1).',
  ]),
  ReleaseNote('3.100.2', [
    'Télé : la connexion demande le courriel et le mot de passe de la maison quand la maison a ses comptes communs (elle demandait toujours un nom d\'utilisateur), et un bouton « Changer de serveur » ramène au choix de la maison.',
    '« Écouter sur… » : un appareil vu sous deux noms n\'apparaît plus qu\'une fois et ne reçoit plus la musique en double ; retirer le dernier appareil d\'un groupe ne fait plus planter l\'app.',
  ]),
  ReleaseNote('3.100.1', [
    '« Écouter sur… » : après une pause ou un changement de titre, un poste GulliOS pas encore à jour restait muet ; il repart maintenant. Et un envoi lent n\'est plus pris pour un échec (il faisait renvoyer la file pendant qu\'elle se chargeait, d\'où des morceaux autres que ceux affichés ; GulliOS 1.142 corrige aussi ce mélange de son côté).',
  ]),
  ReleaseNote('3.100.0', [
    '« Écouter sur… » : coche plusieurs appareils — une télé GulliFY, des postes ou le serveur GulliOS — et ils jouent ensemble, partis à la même seconde. Pause, suivant et position valent pour tout le groupe, qui repart en même temps ; à chaque nouveau titre, il se recale s\'il s\'est écarté (GulliOS 1.140).',
    'Dans le lecteur : volume « Tous » et un volume par appareil (la télé garde sa télécommande) ; ✕ retire un appareil du groupe sans arrêter les autres. Chaque appareil affiche « Joue depuis le téléphone de … · avec … ».',
  ]),
  ReleaseNote('3.99.1', [
    '« Écouter sur… » ne trouvait aucun appareil sur certains Wi-Fi. Le téléphone pose maintenant lui-même la question sur le réseau, et à défaut demande à chaque adresse du réseau si un GulliOS ou une télé GulliFY écoute (quelques secondes).',
  ]),
  ReleaseNote('3.99.0', [
    'Nouveau : « Écouter sur… » (l\'enceinte, en bas du lecteur). Sur le Wi-Fi où tu es — chez toi ou ailleurs —, choisis une télé où GulliFY est ouvert, un poste ou un serveur GulliOS : il joue ta file lui-même, depuis ton serveur, et ton téléphone devient la télécommande (pause, suivant, position, volume). Toucher le bandeau « Joue sur… » ramène la musique sur le téléphone (serveur 1.23.0, GulliOS 1.139).',
    'Sur la télé : tant que GulliFY est ouvert, elle apparaît dans « Écouter sur… » des téléphones du Wi-Fi, et passe toute seule au lecteur avec « Joue depuis le téléphone de … ».',
  ]),
  ReleaseNote('3.98.0', [
    'Android Auto et lecture aléatoire de la maison : le son des bibliothèques des autres baissait de titre en titre jusqu\'à devenir inaudible. Avec l\'égaliseur réglé, chaque titre sans mesure de volume reprenait deux fois la compensation de l\'égaliseur. C\'est corrigé, et le serveur mesure maintenant aussi les titres des autres personnes de la maison (serveur 1.22.1).',
  ]),
  ReleaseNote('3.97.0', [
    'Android Auto : dans Bibliothèque, « Bibliothèques de la maison » lance d\'un tap la lecture aléatoire de toute la maison, ou celle d\'une autre personne du serveur (serveur 1.22.0).',
  ]),
  ReleaseNote('3.96.0', [
    'Accueil : le bouton « Tes goûts » est là même avant tes premiers mix. Tu peux y choisir tes artistes tout de suite — c\'est justement ce qui nourrit les mix.',
  ]),
  ReleaseNote('3.95.0', [
    'Lecture automatique : quand ta bibliothèque n\'a plus rien de proche de ce qui joue, la musique continue AILLEURS. Elle suit les liens de tes goûts (les artistes proches de « Tes artistes ») vers des artistes que tu n\'as pas, et en fait jouer un titre connu, à la pièce, depuis YouTube Music — ou Bandcamp s\'il n\'est pas sur YouTube. Ce qui est proche ET déjà chez toi passe toujours en premier (serveur 1.21.0).',
    'Une chanson lancée seule depuis la recherche (YouTube ou Bandcamp) a maintenant sa suite, elle aussi, d\'après son artiste.',
    'Lecteur : nouveau bouton « Télécharger » à la place du cœur, sur un titre qui n\'est pas dans ta bibliothèque. Tu l\'aimes ? Un tap, la même confirmation que dans la recherche, et il arrive dans ta bibliothèque.',
  ]),
  ReleaseNote('3.94.0', [
    'Lecteur : nouveau bouton « Garder l\'écran allumé » (le soleil, à côté de la minuterie). Tant que le lecteur est ouvert, l\'écran ne s\'éteint pas : pratique pour suivre les paroles ou les accords. Le choix est retenu, et l\'écran se remet en veille normale dès qu\'on referme le lecteur.',
  ]),
  ReleaseNote('3.93.0', [
    'Genres : un artiste peut maintenant en avoir jusqu\'à trois (Les Cowboys Fringants : Folk et Rock). Il apparaît dans chacun, et « Tout lire » d\'un genre joue aussi les artistes qui l\'ont en second (serveur 1.20.0).',
    'Nouveau : l\'origine, à part des genres — Québec, Acadie, Canada, France, États-Unis… Bibliothèque → Genres → « Origines » ouvre tout le Québec, avec des puces pour n\'en garder que le Rock ; et dans « Rock », des puces [Québec] [France] pour ne garder que le rock d\'ici. Les deux boutons de lecture suivent le filtre.',
    'La détection des genres demande d\'abord à Last.fm (bien meilleur sur la musique d\'ici que MusicBrainz), puis MusicBrainz, Deezer et Apple Music. Elle trouve aussi l\'origine, et range au passage les vieux genres bruts (« Music », « Other », « Indie »…). Paramètres → Bibliothèque → « Détecter les genres » repasse sur toute la bibliothèque une fois.',
    '« Définir le genre » : touche plusieurs genres (le premier choisi, étoilé, est le principal), choisis l\'origine, ou prends toute la suggestion d\'un tap. Ce que tu choisis à la main, la détection n\'y touche plus.',
  ]),
  ReleaseNote('3.92.1', [
    'Navigateur : lancer une file (album, liste, mix, Pour toi) après une autre rejouait la toute première écoutée — par exemple une pré-écoute choisie dans « Artistes suggérés » —, même si l\'écran affichait le bon titre. Chaque file joue maintenant ce qu\'elle annonce.',
    'Bandcamp : « Découvrir » remonte de nouveau ses sorties — Bandcamp a changé la forme de ses réponses (serveur 1.18.1).',
  ]),
  ReleaseNote('3.92.0', [
    'Nouveautés YouTube Music : par date de sortie, les plus récentes d\'abord, et chaque album dit sa date (« 6 nov. »). YouTube ne la donne pas : ton serveur la demande à Deezer (ou iTunes), une fois pour toutes (serveur 1.17.0).',
    '« Charger plus » va maintenant jusqu\'au bout de la liste, au lieu de s\'arrêter à 60 albums.',
  ]),
  ReleaseNote('3.91.0', [
    'Page d\'un artiste : les artistes similaires viennent maintenant de Last.fm quand ton serveur a une clé (sinon YouTube Music) ; ceux déjà dans ta bibliothèque ouvrent leur fiche (serveur 1.16.0).',
    'Accueil → Découvrir : « Artistes suggérés » remplace la suggestion d\'un seul artiste et mène à toute la liste — d\'abord les artistes que tu aimes dans tes goûts mais pas encore dans ta bibliothèque, puis ceux qui te sont proposés. Le cœur ajoute un artiste à tes goûts.',
  ]),
  ReleaseNote('3.90.0', [
    'Tes artistes : fini le gros paquet collé. Chaque artiste choisi a son propre petit arbre, avec ses satellites ; les arbres se rangent deux par rangée, en quinconce.',
    'Une branche ne se fait que par toi : aimer un satellite le garde sous l\'artiste d\'où il vient, et le serveur s\'en souvient d\'une visite à l\'autre (serveur 1.15.0).',
  ]),
  ReleaseNote('3.89.0', [
    'Tes artistes : un vrai arbre d\'artistes reliés, qu\'on déplie. Aimer un satellite ne le détache plus : il grossit sur sa branche et ses propres proches poussent autour de lui, en éventail vers l\'extérieur — et ainsi de suite.',
    'Deux artistes choisis proches l\'un de l\'autre se retrouvent sur la même branche ; un seul trait par bulle, vers celle d\'où elle pousse.',
    'Chaque artiste choisi se développe, même quand tu en as beaucoup : au moins deux proches chacun, et ceux qui n\'étaient pas encore décrits le sont en priorité la nuit (serveur 1.14.0).',
  ]),
  ReleaseNote('3.88.1', [
    'Tes artistes : fini la toile de fils — chaque artiste choisi devient un astre, d\'autant plus gros qu\'il a de connexions, et ses proches tournent lentement autour de lui en petits satellites, chacun relié à son astre par un rayon court. Aimer un satellite en fait un astre à son tour.',
  ]),
  ReleaseNote('3.88.0', [
    'Tes artistes : en revenant modifier, tes artistes ont déjà fait pousser leurs proches autour d\'eux — plus seulement la première fois (serveur 1.13.0).',
    'Un réseau, comme des neurones : un fil relie chaque artiste à ses proches, un influx court le long des fils de ceux que tu aimes, et chaque nouvel artiste ajoute un nœud.',
    'Aimer ou adorer un artiste, même choisi lors d\'une visite précédente, fait éclore ses proches ; garder le doigt → « Faire pousser ses proches » en ajoute d\'autres.',
  ]),
  ReleaseNote('3.87.3', [
    'Google TV : les barres d\'égaliseur battent toujours, même quand le téléviseur est réglé pour réduire les animations.',
  ]),
  ReleaseNote('3.87.2', [
    'Tes artistes : les bulles flottent toujours, même quand le téléphone est réglé pour réduire les animations.',
  ]),
  ReleaseNote('3.87.1', [
    'Tes artistes : de vraies bulles vivantes — elles éclosent, flottent, gonflent avec un rebond quand tu les aimes et poussent leurs voisines ; des cœurs jaillissent (une onde en plus pour « j\'adore »), et les artistes proches sortent de la bulle aimée. Avec « réduire les animations », elles restent sages.',
  ]),
  ReleaseNote('3.87.0', [
    'Tes goûts → Tes artistes : des bulles à la Spotify. Un toucher pour aimer, deux pour adorer, trois pour retirer ; aimer un artiste fait éclore ses proches à côté (serveur 1.12.0).',
    'On peut chercher et aimer un artiste qu\'on n\'a pas : ses voisins dans ta bibliothèque en profitent dans tes mix, ta lecture automatique et tes découvertes, et « À découvrir ailleurs » part de lui.',
    'Garder le doigt sur une bulle : ouvrir l\'artiste, le retirer, ou « Pas pour moi ».',
  ]),
  ReleaseNote('3.86.3', [
    'Pour toi : les mix, les Découvertes et le mix du moment partent toujours en aléatoire, avec un nouveau tirage à chaque fois (dans l\'app comme dans Android Auto) — fini les mêmes premières chansons à chaque court trajet. Toucher un titre le joue d\'abord, le reste mélangé derrière.',
  ]),
  ReleaseNote('3.86.2', [
    'Android Auto : le raccourci « Favoris en vrac » s\'appelle maintenant « Favoris ».',
  ]),
  ReleaseNote('3.86.1', [
    'Android Auto : une section « Pour toi » sur l\'accueil, avant les Nouveautés — le mix du moment, tes mix et les Découvertes de la semaine, chacun se lance d\'un toucher, et la lecture automatique continue au bout.',
  ]),
  ReleaseNote('3.86.0', [
    'Pour toi : sur l\'accueil, tes mix (regroupés par style), les Découvertes de la semaine, En boucle, les Perles oubliées, le mix du moment (matin, après-midi, soir, nuit) et des artistes à découvrir hors de ta bibliothèque — calculés chaque nuit d\'après ce que tu finis, sautes et aimes (serveur 1.11.0).',
    'Lecture automatique : au bout de la file, la musique continue avec des titres proches de ce qui vient de jouer. Elle apprend ce qui te réussit, et un artiste sauté deux fois disparaît pour la soirée.',
    'Radio de ce titre et « Pas pour moi » dans le menu d\'un titre.',
    'Tes goûts : ton portrait, ton ADN musical, tes repères, tes habitudes, et le niveau d\'aventure (du familier à l\'inconnu).',
  ]),
  ReleaseNote('3.85.1', [
    'Égaliseur : des profils nommés selon leur effet (Neutre, Chaleureux, Présence, Brillant, Voix claire, Casque), sans jamais dépasser +4 dB.',
  ]),
  ReleaseNote('3.85.0', [
    'Égaliseur : des préréglages plus sobres, et une baisse automatique du volume quand on relève une bande, pour que le son ne sature plus.',
    'Le volume se règle tout de suite quand on touche à l\'égaliseur.',
  ]),
  ReleaseNote('3.84.1', [
    'Les plantages de l\'app remontent à l\'atelier, pour être corrigés plus vite (le message d\'erreur n\'est jamais envoyé).',
  ]),
  ReleaseNote('3.84.0', [
    'Android Auto : l\'accueil remet les actions rapides en haut (Lecture '
        'aléatoire, Découverte, Favoris en vrac), puis les Nouveautés, et '
        'ce qu\'on écoutait dessous',
    'Pochettes et photos d\'artiste : réparées côté serveur (1.9.1)',
  ]),
  ReleaseNote('3.83.0', [
    'Maisons amies : la musique des autres maisons se trouve dans l\'onglet '
        'Recherche — « Autres maisons » quand le champ est vide, et les '
        'personnes dont le nom correspond en tête des résultats',
  ]),
  ReleaseNote('3.82.0', [
    'Maisons amies : Paramètres → Bibliothèque → « Partager ma musique avec '
        'les maisons amies », et « Autres maisons » pour écouter la musique '
        'qu\'elles partagent (lue chez elles, sans copie) (serveur 1.8.0, '
        'GulliOS 1.49)',
  ]),
  ReleaseNote('3.81.0', [
    'Comptes de la maison : quand la maison est passée à ses comptes communs, '
        'on se connecte avec son courriel et le mot de passe de la maison '
        '(10 caractères au moins pour un nouveau) (serveur 1.5.0)',
    'Paramètres → Clients Subsonic : un mot de passe d\'application pour '
        'DSub, Symfonium et les autres, montré une seule fois et révocable',
  ]),
  ReleaseNote('3.80.0', [
    'Un mot de passe reçu de la personne qui gère la maison est temporaire : '
        'à la connexion, l\'app demande d\'en choisir un nouveau avant tout '
        'le reste (serveur 1.4.0)',
    'Un compte désactivé le dit clairement à la connexion',
  ]),
  ReleaseNote('3.79.2', [
    'Un compte peut lire tout le dossier de musique : « Tout le dossier » '
        'dans la liste de sa fiche. Une bibliothèque à un seul occupant n\'a '
        'pas de dossier à son nom, et on ne pouvait plus revenir à la racine',
    'Avant de changer la racine, l\'écran Dossier de musique montre ce que '
        'chaque compte lira — et prévient quand son dossier n\'existe pas à '
        'la nouvelle place, en proposant de lui faire lire tout le dossier '
        '(serveur 1.3.1)',
  ]),
  ReleaseNote('3.79.1', [
    'Quand le serveur est trop ancien pour choisir son dossier de musique, '
        'l\'écran le dit et renvoie à sa mise à jour, au lieu d\'afficher '
        '« bad_response »',
  ]),
  ReleaseNote('3.79.0', [
    'Le dossier de musique du serveur se choisit depuis l\'app : Paramètres → '
        'Infos du serveur → Dossier de musique. On y parcourt les disques de '
        'la machine — un disque externe, une clé USB branchée — et le serveur '
        'se remonte tout seul sur le dossier choisi',
    'Les dossiers qui contiennent de la musique sont signalés, pour trouver '
        'sa bibliothèque sans la connaître par cœur',
    'Le conteneur ne voyant que ce qu\'on lui a monté, c\'est le compagnon '
        'GulliFY, sur la machine, qui regarde pour lui. Sans compagnon, l\'app '
        'le dit et renvoie au .env',
  ]),
  ReleaseNote('3.78.0', [
    'La fiche d\'un compte montre le vrai chemin de la machine — '
        '/media/musique/Maxime — au lieu de /music/Maxime, qui n\'existe que '
        'dans le conteneur Docker et ne mène nulle part chez soi',
    'Le dossier de musique ne se choisit plus dans une liste fermée : on y '
        'écrit le chemin voulu, même complet, et le serveur s\'y retrouve — '
        'un sous-dossier compris',
    'L\'écran dit aussi où se change la racine : sur la machine, par le '
        'dossier monté, pas dans l\'app',
    'Même correction dans l\'installateur, qui annonçait /music et n\'aurait '
        'pas su relire un vrai chemin collé dans son champ',
  ]),
  ReleaseNote('3.77.0', [
    'La fiche d\'un genre lance tout le genre : « Tout lire » dans l\'ordre, '
        'ou le bouton aléatoire à côté. Il n\'y avait que l\'aléatoire, et '
        'il ne tirait qu\'un échantillon',
    'Un genre que le serveur ne sait pas tirer se rassemble maintenant '
        'artiste par artiste plutôt que de ne rien jouer — comme au volant',
    'Une année a les deux gestes elle aussi : ses titres dans l\'ordre, ou sa '
        'radio « machine à remonter le temps »',
    'Les téléchargements se lancent d\'un tap, en ordre ou mélangés, au lieu '
        'de devoir choisir un titre',
  ]),
  ReleaseNote('3.76.0', [
    'Le menu d\'Android Auto est refait. La racine n\'a plus que quatre '
        'entrées — Accueil, Bibliothèque, Balados, Radios — parce que c\'est '
        'le nombre que la voiture demande : la cinquième, Favoris, était hors '
        'cadre et déjà dans Bibliothèque',
    'L\'accueil n\'est plus un menu vers d\'autres menus mais un seul '
        'écran à trois sections : ce qu\'on écoutait avec sa barre de '
        'progression et les derniers joués, trois façons de lancer la musique '
        'sans rien choisir, puis les nouveautés en pochettes. Un tap au lieu '
        'de trois, et il paraît même sans session',
    'Tout ce qui relève de la fouille est passé dans Bibliothèque : les plus '
        'populaires, les derniers joués, les nouveautés et Bandcamp',
    'Le champ de recherche de la voiture apparaît enfin : l\'app savait '
        'répondre depuis longtemps, mais ne l\'avait jamais déclaré',
    'Les épisodes de balado portent une vraie barre de progression, dessinée '
        'par la voiture, et albums, artistes et séries s\'affichent en '
        'grille de pochettes plutôt qu\'en liste grise',
  ]),
  ReleaseNote('3.75.0', [
    'Le carnet d\'idées sort de son serveur : ce qu\'on y écrit part chez '
        'le développeur de GulliFY, et l\'app le dit en toutes lettres au '
        'moment d\'écrire — avec le nom du serveur. Chacun garde sa copie '
        'dans son propre carnet',
    'Et lui reçoit : une boîte visible de lui seul, où les idées des autres '
        'attendent d\'être adoptées (versées dans son carnet, d\'où elles '
        'partent vers Claude) ou écartées',
  ]),
  ReleaseNote('3.74.0', [
    'Les balados arrivent dans Android Auto, où ils n\'avaient jamais eu '
        'leur place : « Balados » à la racine, les séries suivies, puis leurs '
        'épisodes. Chacun dit s\'il est écouté ou ce qu\'il reste à '
        'entendre, et reprend où on l\'avait laissé — c\'est tout l\'intérêt '
        'd\'un balado en voiture',
  ]),
  ReleaseNote('3.73.4', [
    'Les photos d\'artiste restaient floues même une fois le serveur à jour : '
        'l\'app garde les images sur le téléphone et les range par adresse, '
        'or l\'adresse ne changeait pas quand la photo changeait. Elle porte '
        'maintenant la date du fichier, et l\'en-tête d\'une fiche la reprend '
        'telle quelle',
  ]),
  ReleaseNote('3.73.3', [
    'La carte de mise à jour disait « le dépôt des versions n\'a pas '
        'répondu » alors qu\'il avait très bien répondu : c\'est le serveur '
        'qui ne disait pas son numéro, quand son image a été construite sur '
        'sa propre machine. Deux ignorances bien différentes, affichées '
        'pareil. Et le service qui construit grave maintenant le numéro dans '
        'l\'image, pour qu\'il n\'y ait plus d\'ignorance du tout',
  ]),
  ReleaseNote('3.73.2', [
    'Paramètres annonçait « Version 3.71.0 » quoi qu\'il arrive : le numéro '
        'était écrit à la main dans le code et n\'avait pas suivi. On croyait '
        'la mise à jour en panne alors qu\'elle était faite. L\'app demande '
        'maintenant sa version au système',
    'Cet historique-ci avait pris trois versions de retard pour la même '
        'raison — il est tenu à la main. Une version ne peut plus être '
        'publiée sans que sa note y soit écrite',
  ]),
  ReleaseNote('3.73.1', [
    'La carte de mise à jour du serveur restait figée sur la première ligne '
        'de son journal : pendant les quelques secondes où le serveur se fait '
        'remplacer, son silence passait pour une panne et l\'app cessait de '
        'le rappeler — même une fois revenu. Un serveur muet est maintenant '
        'une réponse comme une autre, et « Actualiser » réveille aussi cette '
        'carte',
  ]),
  ReleaseNote('3.73.0', [
    'Infos du serveur gagne deux boutons, pour les administrateurs : '
        'redémarrer le serveur, et le mettre à jour. Chacun demande '
        'confirmation — ils coupent la musique de tout le monde. Le serveur '
        'ne se remplace pas lui-même : un petit service posé sur sa machine '
        'exécute la demande, et l\'app montre son journal pendant ce temps',
    'Les boutons n\'apparaissent que si ce service est là. Sinon, la carte '
        'dit la commande à taper sur la machine plutôt qu\'un bouton sans '
        'effet',
  ]),
  ReleaseNote('3.72.0', [
    'La moitié des jaquettes étaient des vignettes de clip en 16:9 — la vraie '
        'pochette au milieu, des bandes de couleur peintes de chaque côté. Le '
        'web ne les montrait pas, Android si. Elles sont recadrées, et une '
        'vignette de cette forme ne peut plus entrer telle quelle',
    'Le grand portrait en tête d\'une fiche reprend la source entière : la '
        'réduire côté serveur pour la redessiner plus grand à l\'écran lui '
        'faisait traverser deux rééchantillonnages, et ça se voyait. Seules '
        'les vignettes sont réduites',
  ]),
  ReleaseNote('3.71.0', [
    'L\'app web (gullify.app/app/) suit maintenant chaque version (idée '
        '#121). C\'est le même code que l\'app Android, mais elle n\'était '
        'reconstruite qu\'à la main : elle en était restée à la 3.63, sans '
        'les podcasts en français, les nouveautés YouTube Music, le bloc '
        '« Découvrir », les erreurs de téléchargement expliquées ni les '
        'nouveaux graphiques. Chaque version publiée part désormais sur le '
        'téléphone ET sur le web, au même numéro',
    'Seule exception, voulue : « Ouvrir un dossier du téléphone » reste '
        'propre au téléphone — le navigateur n\'a pas de dossier de musique '
        'à parcourir, l\'app web vit de son serveur',
  ]),
  ReleaseNote('3.70.0', [
    'Accueil — le bloc « Découvrir » ne se voyait plus : sa teinte d\'accent '
        'était si pâle qu\'elle passait pour du blanc sali. Elle est '
        'maintenant franche (idée #120), et ce qui s\'écrit dessus est '
        'passé à l\'encre de l\'app : l\'accent écrit sur l\'accent ne se '
        'lisait plus dès que le lavis montait',
    'Les deux maisons du dehors montrent enfin leur VRAI logo, tracé d\'après '
        'leurs fichiers officiels : le disque rouge de YouTube Music, la '
        'plaque aqua de Bandcamp. C\'étaient jusqu\'ici deux icônes Material '
        'quelconques, seulement peintes à leur couleur',
    'Statistiques — les graphiques sont refaits. Les trente derniers jours '
        'sont une courbe (c\'est une évolution, pas trente barres), les '
        'heures et les jours des histogrammes à tête arrondie, avec une '
        'grille discrète et des graduations qui tombent sur des chiffres '
        'ronds. On touche — ou on glisse le long — n\'importe où : la valeur '
        's\'écrit dans l\'en-tête, et les autres barres reculent d\'un ton',
    'Les genres deviennent une barre de parts : les six premiers gardent leur '
        'teinte, le reste se replie sur « Autres ». Le serveur en envoyait '
        'jusqu\'à quatorze pour dix couleurs recyclées — deux genres '
        'finissaient de la même couleur, et quatorze teintes ne se '
        'distinguent de toute façon plus à l\'œil',
    'Les couleurs des graphiques sont vérifiées, pas choisies à vue : écart '
        'suffisant entre voisines y compris sous daltonisme, et une série '
        'lisible sur sa carte. En sombre, la teinte des graphiques monte '
        'd\'un cran — le vert de la marque y tenait 2,3:1 sur fond de nuit, '
        'il en tient 5,3:1',
  ]),
  ReleaseNote('3.69.0', [
    'Téléchargements — quand un album échoue, la file dit enfin POURQUOI '
        '(idée #119). « Échec du téléchargement (code: 1) » servait aussi '
        'bien pour un disque retiré de YouTube que pour un contrôle '
        'anti-robot, alors que seul le second vaut la peine d\'être '
        'réessayé tout de suite',
    'Le serveur souffle maintenant entre deux titres au lieu d\'attaquer '
        'l\'album d\'une traite : c\'est cette rafale de douze extractions '
        'qui faisait répondre à YouTube « prouvez que vous n\'êtes pas un '
        'robot », et l\'album entier repartait à vide',
    'Un redémarrage du serveur met désormais yt-dlp à jour, ce qu\'on '
        'croyait déjà acquis : il était figé dans l\'image docker, et seule '
        'une reconstruction complète le rafraîchissait. YouTube le casse '
        'régulièrement, le correctif arrive par une nouvelle version',
  ]),
  ReleaseNote('3.68.0', [
    'Accueil — les quatre façons de sortir de sa bibliothèque ne sont plus '
        'semées dans la page : l\'artiste voisin, les nouveautés de YouTube '
        'Music, Bandcamp et les podcasts tiennent maintenant dans un seul '
        'bloc « Découvrir », teinté de la couleur d\'accent (idée #118)',
    'Chaque porte a sa pastille, et les deux maisons du dehors gardent LEUR '
        'couleur — le rouge de YouTube Music, le bleu de Bandcamp : on les '
        'reconnaît sans avoir à lire',
    'Un filet d\'accent qui s\'éteint sur les bords sépare les rangées, '
        'plutôt qu\'une barre d\'un mur à l\'autre. Sous le rétro Winamp, '
        'le lavis s\'efface : un châssis de 1999 ne se teinte pas',
    'Nouvelle porte au passage : « Nouveautés YouTube Music » mène droit à '
        'la liste, en vidant la recherche — le champ ne garde plus le texte '
        'de la visite d\'avant quand l\'accueil l\'ouvre',
  ]),
  ReleaseNote('3.67.0', [
    'Recherche — « Nouveautés » montre enfin les nouveautés de YouTube Music '
        '(idée #116). La section servait d\'abord les sorties des artistes '
        'que tu as déjà, et la page de YouTube ne venait qu\'en remplissage : '
        'sous cet intitulé, ce n\'était pas ce qu\'on venait y chercher',
    'Ces sorties-là n\'ont rien perdu : elles ont leur propre section juste '
        'en dessous, « Sorties de tes artistes », avec leur année et, pour un '
        'album à deux noms, l\'artiste à cause de qui elle est proposée',
    'Albums seulement, des deux côtés : la recherche d\'albums de YouTube '
        'Music remonte aussi les singles et les EP, qui se glissaient dans '
        'les sorties de tes artistes. Ils sont écartés, et ceux déjà en liste '
        'partent au prochain balayage de nuit',
    'Google TV — la recherche à champ vide montre les deux listes elle '
        'aussi, chacune sur sa rangée',
  ]),
  ReleaseNote('3.66.0', [
    'Le dossier local marche enfin dans la voiture (idée #115) : Android Auto '
        'cherchait sans fin un serveur qui n\'existe pas, et n\'affichait le '
        'dossier que si la musique avait été lancée depuis le téléphone. '
        'L\'app sait maintenant, dès son démarrage et sans écran, qu\'il n\'y '
        'a pas de serveur à attendre',
    'Le dossier se parcourt dans la voiture comme une bibliothèque : '
        'artistes, albums et titres, chaque album avec ses pistes, et la '
        'lecture aléatoire du dossier à la racine',
    'La recherche est revenue : la loupe de l\'écran du dossier cherche dans '
        'tout le dossier à la fois — titres, albums et artistes —, et « joue '
        'X » au volant cherche lui aussi dans le dossier, accents compris',
    'Les titres téléchargés depuis un serveur restent écoutables en mode '
        'local, dans l\'app comme dans la voiture : ils se jouent depuis leur '
        'fichier, aucun réseau n\'est nécessaire. Le journal Android Auto est '
        'lui aussi accessible depuis le menu du dossier',
    'Chercher sur Bandcamp et télécharger de la musique restent, eux, des '
        'fonctions du serveur : c\'est lui qui va chercher les morceaux et '
        'les range',
  ]),
  ReleaseNote('3.65.0', [
    'Gullify s\'utilise sans serveur (idée #114) : sous le champ d\'adresse, '
        '« Ouvrir un dossier du téléphone » range la musique déjà sur '
        'l\'appareil — artistes, albums, titres — et la joue comme le reste, '
        'file d\'attente, notification, écran verrouillé et Android Auto '
        'compris',
    'Les étiquettes sont lues dans les fichiers eux-mêmes : titre, '
        'interprète, interprète de l\'album, album, numéro de piste, année, '
        'durée et pochette, en MP3, FLAC, M4A, OGG, Opus et WAV. Un fichier '
        'sans étiquette retombe sur son nom et ses dossiers — '
        '« Artiste/Album/03 - Titre.mp3 »',
    'Le dossier n\'est parcouru qu\'une fois, avec son avancement à '
        'l\'écran : il est ensuite retrouvé tel quel au démarrage. '
        '« Reparcourir le dossier » après avoir ajouté de la musique, '
        '« Changer de dossier » pour en prendre un autre, et le retour à un '
        'serveur à tout moment',
    'Ce mode ne prétend pas tout faire : favoris, playlists, radios, jeux, '
        'paroles, partage et statistiques vivent sur le serveur et '
        'n\'apparaissent pas. L\'égaliseur et les fondus, eux, restent '
        'réglables',
  ]),
  ReleaseNote('3.64.0', [
    'Podcasts : une bascule « Francophone seulement » au-dessus des listes. '
        'Cochée, la recherche et le palmarès ne proposent plus que des séries '
        'dont le flux se déclare en français — les abonnements et les '
        'épisodes en cours, eux, ne bougent pas',
    'Le palmarès francophone puise des deux côtés de l\'Atlantique, d\'ici '
        'd\'abord : le classement d\'Apple au Canada retient peu de séries '
        'en français, celui de France n\'en classe presque que',
  ]),
  ReleaseNote('3.63.0', [
    'Les podcasts arrivent dans Gullify — une nouvelle entrée sur l\'accueil. '
        'On y cherche une série par son nom, on parcourt le palmarès d\'une '
        'vingtaine de catégories (crimes réels, actualités, humour, '
        'musique…), et on s\'abonne d\'un appui : les abonnements s\'alignent '
        'en tête de l\'écran',
    'Une série s\'ouvre comme un artiste : sa pochette, sa présentation, et '
        'tous ses épisodes avec leur date et leur durée. Lancer un épisode '
        'pose la liste entière dans le lecteur — suivant, précédent, '
        'notification et écran verrouillé comme pour une chanson',
    'Chaque épisode se reprend là où on l\'a laissé, même en écoutant autre '
        'chose entre-temps : la position est retenue sur le serveur, donc '
        'd\'un appareil à l\'autre. La liste annonce ce qu\'il reste à '
        'écouter, et marque « Écouté » ce qui est terminé',
  ]),
  ReleaseNote('3.60.0', [
    'L\'app s\'appelle désormais GulliFY — sous l\'icône, au téléviseur, dans '
        'Android Auto et sur le web. Dans le logo, « Gulli » ne bouge pas : '
        'seul le suffixe porte la couleur de son entité, en prévision de '
        'GulliTV (lecteur IPTV) et GulliVR (casque)',
    'Le vert de l\'icône, celui du fond de son carré, colore le « FY » du '
        'logo. Il rejoint aussi les couleurs d\'apparence sous « Vert '
        'GulliFY », et devient celle par défaut — Paramètres → Apparence pour '
        'reprendre l\'indigo ou une autre',
    'La bannière du téléviseur reprend le nouveau nom',
  ]),
  ReleaseNote('3.59.0', [
    'Découvrir sur Bandcamp : une nouvelle entrée sur l\'accueil. On choisit '
        'un genre, puis un sous-genre (ou tout le genre), puis ses '
        'nouveautés, un tirage au hasard ou ses meilleures ventes — et '
        'Bandcamp en tire une liste de lecture qui se joue dans le lecteur, '
        'avec suivant, précédent et aléatoire comme partout',
    'Chaque titre de la liste désigne son album : un appui sur la flèche de '
        'téléchargement l\'ajoute à la bibliothèque, par la même file que '
        'la recherche',
    'Android Auto — « Découvrir sur Bandcamp » dans l\'onglet Accueil : un '
        'genre se lance tout de suite (nouveautés ou au hasard), ou l\'on '
        'descend dans ses sous-genres',
    'Google TV — un onglet « Bandcamp » dans le menu : un genre, un '
        'sous-genre, une pilule, et la musique part',
  ]),
  ReleaseNote('3.58.0', [
    'Bandcamp rejoint YouTube comme source de musique. Dans la recherche, un '
        'troisième bouton : « Bandcamp ». On y cherche des artistes, des '
        'albums et des titres, on les écoute avant, et on les télécharge dans '
        'la bibliothèque — même file d\'attente, même fenêtre de '
        'confirmation, même avertissement quand on possède déjà l\'album',
    'Taper un artiste Bandcamp ouvre sa discographie complète, la ville '
        'd\'origine sous son nom : de quoi distinguer deux groupes qui '
        'portent le même',
    'Un lien Bandcamp collé dans « Ajouter de la musique » se télécharge '
        'comme un lien YouTube. L\'artiste, l\'album et l\'année sont lus '
        'sur la page, sans attendre',
    'Les mots-clés de vente d\'une page Bandcamp ne deviennent plus le genre '
        'de l\'artiste : un disque post-rock montréalais n\'atterrit plus '
        'en « Kannada Devotional »',
  ]),
  ReleaseNote('3.57.0', [
    'Tablette et grand écran — l\'app se réorganise au lieu de s\'étirer. La '
        'navigation passe sur le côté : un rail d\'icônes sur tablette, une '
        'barre latérale avec vos playlists sur grand écran. La lecture passe '
        'dans une barre en bas de la fenêtre, le contenu prend toute la '
        'largeur et les titres étalent interprète et album en colonnes. Au '
        'téléphone, rien ne change',
    'Tablette et grand écran — le lecteur ouvert montre la pochette et, à '
        'côté, la file d\'attente et les paroles en onglets. Les commandes '
        'restent dans la barre du bas, toujours au même endroit',
    'Grand écran — les fiches album et artiste montrent de nouveau la '
        'pochette, à côté du titre : en pleine largeur, elle n\'était plus '
        'qu\'une bande rognée. La feuille des accords prend toute la largeur',
    'Paramètres → Utilisateurs, pour les administrateurs : créer, suspendre '
        'ou supprimer un compte, changer un mot de passe, régler le dossier de '
        'musique et le stockage SFTP — sans passer par le site',
    'Téléphone couché — le mini-lecteur ne déborde plus sous l\'encoche de '
        'la caméra : il s\'aligne sur le menu et la page',
    'Gullify s\'ouvre aussi dans un navigateur, sur gullify.app — la même '
        'app — et s\'installe comme une application sur Windows et iPhone',
  ]),
  ReleaseNote('3.56.0', [
    'Google TV — les paroles suivent enfin le titre suivant. Le panneau '
        'retenait le morceau sur lequel on l\'avait ouvert : la chanson '
        'changeait, l\'écran derrière aussi, mais les paroles restaient '
        'celles du début. Elles se renouvellent maintenant à chaque titre, et '
        'repartent du haut',
    'La feuille « Paroles » du téléphone avait le même travers, moins visible '
        'parce qu\'on la referme vite : elle suit maintenant le titre en '
        'cours, elle aussi',
  ]),
  ReleaseNote('3.55.0', [
    'Google TV — « Le chercher » cherche pour de bon. Il posait la requête et '
        'ouvrait l\'onglet Recherche, mais le champ de la page partait vide : '
        'on voyait les nouveautés, et rien n\'était cherché',
    'Google TV — les résultats YouTube apparaissent même quand la '
        'bibliothèque n\'a rien. Ils vivaient dans la branche « il y a des '
        'résultats locaux » et disparaissaient donc précisément quand ils '
        'servent : pour un artiste qu\'on ne possède pas encore. La section '
        'annonce maintenant sa recherche en cours, et le dit quand elle ne '
        'trouve rien',
    'Google TV — la recherche montre huit titres locaux à la fois, « Plus de '
        'titres » pour la suite. Une recherche large en alignait des dizaines, '
        'et YouTube se retrouvait à vingt appuis de croix directionnelle',
  ]),
  ReleaseNote('3.54.0', [
    'Google TV — « À découvrir » devient un bandeau encadré sur toute la '
        'largeur, ses commandes à l\'autre bout. Il reprenait la silhouette de '
        'la bannière juste au-dessus — pochette à gauche, texte à côté, moitié '
        'd\'écran vide à droite — et les deux se confondaient en un même bloc '
        'bancal',
    'Nouveautés — les rééditions ne passent plus pour des nouvelles sorties. '
        'Éditions anniversaire, « Oldies Selection », compilations d\'éditeur : '
        'elles portent l\'année de leur remise en vente alors que le disque '
        'd\'origine est déjà là. Et un même artiste ne prend plus que deux '
        'places, au lieu d\'occuper l\'écran entier à lui seul',
  ]),
  ReleaseNote('3.53.0', [
    'Nouveautés — la liste se renouvelle enfin. Elle venait de la page '
        'publique de YouTube Music, qui sans compte renvoie un fourre-tout '
        'mondial toujours identique, sans rapport avec ce qu\'affiche l\'app '
        'YouTube Music. À la place, Gullify parcourt chaque nuit la '
        'discographie des artistes que tu as déjà et te propose leurs sorties '
        'récentes qui te manquent — une liste qui bouge, et sur laquelle il y '
        'a une raison de cliquer',
    'Google TV — l\'artiste à découvrir remonte en haut de l\'accueil, au '
        'lieu d\'attendre tout en bas qu\'on descende jusqu\'à lui',
    'Google TV — « Le chercher », sur l\'artiste à découvrir, ouvre bien la '
        'recherche ; il rechargeait l\'accueil et ne faisait rien d\'autre',
    'La page d\'un artiste affiche son nombre de titres, qui restait à zéro '
        'pour tout le monde',
    'Google TV — descendre dans une rangée vise sa première carte, et non '
        'plus la deuxième. Faute de mieux, le focus suivait la géométrie : '
        'depuis le bouton de la bannière, qui commence après la pochette, on '
        'atterrissait une carte trop loin. Revenir dans une rangée ramène '
        'aussi sur la carte qu\'on y avait laissée',
    'Google TV — on peut revoir le haut d\'une page. En remontant, le '
        'défilement s\'arrêtait net au dernier élément visable : bannière et '
        'intitulés de rangées restaient hors champ, sans moyen d\'y revenir. '
        'Il dégage maintenant ce qui surplombe l\'élément visé, et revient '
        'franchement au début quand on n\'en est plus loin',
  ]),
  ReleaseNote('3.52.0', [
    'Google TV — l\'élément visé n\'est plus rogné. Il grossit quand on le '
        'vise, mais la grille le coupait à ses bords : l\'image et le texte se '
        'retrouvaient tronqués sur le premier et le dernier d\'une rangée, '
        'ceux du milieu ayant la gouttière de leurs voisins pour respirer. '
        'Grilles et rangées réservent maintenant la place du grossissement — '
        'albums, artistes, genres, playlists, radios et rangées d\'accueil',
  ]),
  ReleaseNote('3.51.0', [
    'Google TV — le panneau de mise à jour ne peut plus rester bloqué. Quand '
        'Android refusait le paquet, « Plus tard » et « Retour » n\'avaient '
        'plus prise et toute l\'app devenait inatteignable : le renvoi vaut '
        'désormais pour tous les états du panneau, pas seulement pour « une '
        'version est disponible »',
    'Le fichier téléchargé est vérifié avant d\'être confié à Android : taille '
        'annoncée par le serveur, et signature d\'archive. Un téléchargement '
        'tronqué — mémoire pleine sur le téléviseur, coupure réseau — est '
        'maintenant annoncé en clair, au lieu du « problème lors de l\'analyse '
        'du paquet » d\'Android, qui ne dit ni où ni pourquoi',
  ]),
  ReleaseNote('3.50.0', [
    'Google TV — la recherche ne s\'arrête plus à la bibliothèque : les albums '
        'et titres trouvés sur YouTube apparaissent dessous et se téléchargent '
        'sur le serveur d\'un appui, avec l\'avertissement quand il l\'a déjà. '
        'Champ vide, ce sont les nouveautés YouTube qui s\'affichent',
    'La bibliothèque gagne les genres et les playlists, en plus des albums et '
        'des artistes — avec leurs écrans de détail',
    'L\'accueil retrouve « À découvrir » : un artiste rapproché de ceux que tu '
        'écoutes, en disant à cause de qui',
    'Le lecteur gagne le bouton favoris, dont le libellé annonce l\'état avant '
        'l\'appui',
    'Le menu replié aligne ses icônes sur le logo, et « Retour » déploie '
        'd\'abord le menu : il faut maintenant trois appuis pour quitter, ce '
        'qui rend la sortie accidentelle très improbable',
  ]),
  ReleaseNote('3.49.0', [
    'Google TV — « Retour » ne ferme plus l\'application du premier coup : un '
        'bandeau prévient qu\'il faut réappuyer. Passé trois secondes, '
        'l\'avertissement s\'efface et il faut recommencer',
    'Et « Retour » annule d\'abord ce qu\'il y a de plus proche : il referme '
        'le panneau de mise à jour s\'il est ouvert, puis le menu s\'il a la '
        'main, et seulement ensuite propose de quitter',
  ]),
  ReleaseNote('3.48.0', [
    'Google TV — les paroles défilent au rythme de la chanson, la phrase en '
        'cours en surbrillance, exactement comme dans l\'app mobile : c\'est '
        'le même affichage, agrandi pour être lu de loin',
    'Quand le titre n\'a pas de paroles horodatées, le texte reste affiché en '
        'entier et se fait défiler à la main avec haut et bas',
  ]),
  ReleaseNote('3.47.0', [
    'Google TV — les cinq jeux se jouent enfin seul sur la télé : Chrono, '
        'Blind test, Pochette mystère, Duel d\'années et Défricheur. Mêmes '
        'règles, mêmes barèmes et mêmes records que sur téléphone — battre son '
        'score au salon compte aussi dans la poche',
    'L\'onglet Jeux devient un catalogue : la partie à plusieurs en tête, les '
        'jeux solo dessous avec leur meilleur score',
    'Tout se manœuvre à la croix : les propositions se visent et se valident '
        'avec « OK », les trous de la frise du Chrono aussi, et le Défricheur '
        'garde ou passe un titre avec les flèches gauche et droite',
    'Le lecteur gagne un bouton « Paroles » : elles s\'affichent en grand, se '
        'font défiler avec haut et bas, et se referment avec Retour',
  ]),
  ReleaseNote('3.46.0', [
    'Google TV — le panneau de mise à jour prend vraiment la main. La croix '
        'continuait de parcourir la page derrière lui : on voyait « Mettre à '
        'jour » sans jamais pouvoir l\'atteindre. Tout ce qui est derrière '
        'devient maintenant intouchable, et le premier bouton est visé d\'emblée',
    'Le menu se parcourt de bout en bout. Haut et bas s\'échappaient vers la '
        'page — qui vit juste derrière lui — et l\'on ressortait du menu avant '
        'd\'arriver aux réglages. Le menu et la page ont désormais chacun leur '
        'périmètre : haut et bas ne quittent jamais la liste, la flèche droite '
        'en sort, et la flèche gauche y entre depuis le début d\'une ligne',
    'Choisir une destination referme le menu et rend la main à la page : il '
        'restait ouvert par-dessus, sans qu\'on puisse rien y sélectionner',
    'Le menu porte le vrai logo de Gullify, avec le nom écrit à côté quand il '
        'est déployé',
  ]),
  ReleaseNote('3.45.0', [
    'Google TV — les écrans de connexion sont resserrés : mascotte, titre, '
        'champs et bouton reprennent des proportions de formulaire plutôt que '
        'd\'affiche. La colonne reste étroite et centrée',
  ]),
  ReleaseNote('3.44.0', [
    'Google TV — la saisie passe par un vrai champ Android, comme dans les '
        'autres applications de la télé. Flutter dessine ses propres champs et '
        'raccorde le clavier système à sa propre vue : celui-ci s\'affichait '
        'bien, mais ne recevait jamais la croix directionnelle. « OK » ouvre '
        'désormais une boîte de saisie native, où le clavier de Google se '
        'comporte exactement comme partout ailleurs',
    'Toute l\'interface téléviseur retrouve sa juste taille. Un téléviseur '
        '1080p ne rapporte pas 1920 points logiques mais 960 : tout '
        's\'affichait deux fois trop grand, et débordait de l\'écran. '
        'L\'interface est maintenant composée sur une toile de 1920 puis '
        'ramenée à l\'écran réel, quel que soit le boîtier',
    'Les écrans de connexion restent centrés autour de la mascotte, dans une '
        'colonne étroite',
  ]),
  ReleaseNote('3.43.0', [
    'Google TV — le clavier de la télé se pilote enfin à la croix. La cause '
        'était plus retorse qu\'il n\'y paraissait : quand un champ de texte a '
        'le focus, Flutter capte les flèches pour « déplacer le focus », puis '
        'cette action refuse d\'agir dans un champ. La touche était donc '
        'avalée pour rien — elle ne déplaçait pas le focus ET n\'atteignait '
        'jamais le clavier. Pendant la frappe, ces touches sont maintenant '
        'rendues intégralement au système',
    'Les écrans de connexion retrouvent leur mise en page d\'origine : la '
        'mascotte, le titre et les champs centrés dans une colonne étroite, '
        'au lieu d\'être étalés sur toute la largeur de l\'écran',
    'Le Journal du téléviseur note désormais chaque touche reçue. Si la '
        'télécommande semble encore ignorée quelque part, il dira en une '
        'ligne si la touche atteint l\'app, et sous quel nom',
  ]),
  ReleaseNote('3.42.0', [
    'Google TV — retour au clavier de Google. Le clavier maison de la 3.41.0 '
        'était une mauvaise réponse : c\'est celui du téléviseur qu\'on veut, '
        'avec sa disposition connue et sa dictée vocale',
    'Le vrai problème était ailleurs, et il est réglé : un champ de texte qui '
        'garde le focus après la fermeture du clavier accapare la croix '
        'directionnelle pour déplacer le curseur. Les champs fonctionnent '
        'maintenant en deux temps — au repos ce sont de simples éléments que '
        'la croix traverse, « OK » ouvre le clavier, et dès qu\'il se referme '
        'le focus revient à l\'élément. Il n\'existe aucun champ de texte à '
        'l\'écran en dehors de la frappe',
    'La recherche suit la même règle : le clavier du téléviseur s\'ouvre sur '
        '« OK », et les résultats suivent la saisie',
  ]),
  ReleaseNote('3.41.0', [
    'Google TV — l\'adresse du serveur et les identifiants se tapent enfin. '
        'Gullify n\'utilise plus le clavier d\'Android sur téléviseur : il '
        'affiche le sien, dont chaque touche se vise à la croix '
        'directionnelle et se tape avec « OK ». Le clavier système laissait '
        'la moitié des boîtiers sans navigation possible',
    'L\'adresse est pré-remplie avec « https:// », et le bouton de '
        'validation dit ce qui manque au lieu de sembler mort quand un champ '
        'est vide',
    'Écran de connexion : on choisit le champ (utilisateur ou mot de passe) '
        'puis on tape, le mot de passe s\'affichant en points',
  ]),
  ReleaseNote('3.40.0', [
    'Google TV — connexion débloquée : les flèches sortent enfin des champs '
        'de saisie. Un champ de texte Android accapare la croix '
        'directionnelle pour déplacer le curseur ; on ne pouvait donc plus '
        'atteindre le champ suivant ni le bouton, et l\'app semblait figée '
        'juste après avoir tapé ses identifiants',
    'Google TV — les pochettes ne sont plus chargées en pleine résolution. '
        'Le serveur les rend désormais déjà réduites à la taille affichée, et '
        'elles sont décodées à cette taille : un écran d\'accueil qui en '
        'montre soixante ne dévore plus la mémoire du boîtier, ce qui finissait '
        'par faire fermer l\'app',
    'Google TV — le focus ne se perd plus. Au tout premier démarrage, quand '
        'la bibliothèque n\'est pas encore chargée, un bouton reste visé : '
        'sans cible, la télécommande ne répondait à rien',
    'Nouveau « Journal du téléviseur » (Paramètres → Développement) : le fil '
        'des écrans et les erreurs, gardés sur le disque pour survivre à une '
        'fermeture. De quoi dire ce qui s\'est passé sans brancher '
        'd\'ordinateur sur la télé',
  ]),
  ReleaseNote('3.39.0', [
    'Sur Google TV, Gullify se met à jour tout seul : il vérifie au démarrage '
        'et à chaque retour au premier plan, et propose la nouvelle version en '
        'grand, sur place. Télécharger et installer se fait à la '
        'télécommande, sans passer par le téléphone',
    'Le panneau explique l\'écran d\'Android qui demande l\'autorisation '
        'd\'installer depuis Gullify — c\'est le seul moment où l\'on sort de '
        'l\'app, et savoir que c\'est normal évite de croire à une panne. Un '
        'échec se dit, avec sa cause, et se réessaie',
    'Une adresse courte pour la première installation : gullify.app/tv sert '
        'directement le dernier APK, assez court pour se taper à la '
        'télécommande dans une app de téléchargement',
  ]),
  ReleaseNote('3.38.0', [
    'Gullify s\'installe maintenant sur Google TV. Le même fichier sert le '
        'téléphone et le téléviseur : l\'app demande à Android sur quoi elle '
        's\'ouvre et bascule toute seule vers une interface prévue pour être '
        'lue à trois mètres et manœuvrée à la croix directionnelle',
    'Six écrans pensés pour le salon : accueil en rangées, bibliothèque en '
        'grille, recherche avec clavier à l\'écran, favoris, radios, et les '
        'jeux à plusieurs. L\'élément visé grossit et s\'auréole d\'indigo — '
        'sur un téléviseur, le focus tient lieu de curseur',
    'L\'écran de lecture prend enfin toute la place : la pochette floutée '
        'occupe le fond, le panneau de verre flotte dessus, et les flèches '
        'gauche et droite avancent de dix secondes quand la barre de '
        'progression est visée',
    'Les jeux à plusieurs trouvent leur écran : la télé affiche le code et '
        'son QR, chacun rejoint depuis son téléphone, et le son sort des '
        'haut-parleurs du salon. Rien à changer côté serveur — la télé est un '
        'joueur hôte de plus',
    'Le rail de navigation ne s\'ouvre qu\'en recevant le focus : le reste du '
        'temps il se réduit à une bande d\'icônes et laisse la place à la '
        'musique',
    'Paramètres → Développement → « Interface téléviseur » permet d\'essayer '
        'cette interface depuis un téléphone, sans attendre d\'être devant '
        'la télé',
  ]),
  ReleaseNote('3.37.0', [
    'Dans Android Auto, un genre se lance mélangé d\'un seul geste : '
        '« Lecture aléatoire — Punk » est la PREMIÈRE entrée du genre, avant '
        'ses artistes. Elle portait jusqu\'ici le même libellé que celle du '
        'cran au-dessus, qui lance toute la bibliothèque ; les deux se '
        'nomment désormais, on ne peut plus les confondre au volant',
    'Un genre reste jouable même quand sa liste d\'artistes ne vient pas. Le '
        'moindre accroc réseau sur cette liste faisait basculer l\'écran '
        'entier sur le repli hors ligne : le genre devenait injouable alors '
        'que le serveur savait très bien quoi jouer. Les deux entrées de '
        'lecture restent en place, avec de quoi réessayer',
    'Et quand le vivier d\'un genre revient vide, on va le chercher artiste '
        'par artiste plutôt que de laisser le silence. Un genre qui ne rend '
        'rien ne laisse plus non plus la voiture sur un chargement sans fin — '
        'c\'était l\'« Impossible de charger votre sélection » qui ne partait '
        'jamais',
  ]),
  ReleaseNote('3.36.0', [
    'Le volume est normalisé : tous les titres jouent au même niveau, quel que '
        'soit celui auquel ils ont été gravés. Le volume d\'un morceau est posé '
        'à sa première note, tenu jusqu\'à la dernière, et le même d\'une '
        'écoute à l\'autre quoi qu\'on ait entendu avant',
    'C\'est le renversement que réclamait l\'augmentation qui restait. Depuis '
        'l\'idée #101, le titre entrant était mis au niveau du SORTANT : une '
        'correction relative, décidée au passage, transmise de titre en titre. '
        'Or un volume ne peut que descendre — au-delà du plein volume, un '
        'lecteur sature. Le premier titre d\'une file joue donc à fond, et la '
        'chaîne n\'a plus qu\'un sens pour se rattraper',
    'Ce que la mesure dit, files de quarante titres tirés au sort dans les 581 '
        'profils de la bibliothèque : la correction butait sur une de ses '
        'bornes 38 % du temps, et chaque fois qu\'elle butait, l\'écart passait '
        'tel quel dans les oreilles. Un passage sur douze faisait entrer le '
        'titre suivant plus de deux décibels au-dessus du précédent, et le '
        'centile 99 montait à ONZE décibels. L\'enflure n\'était pas dans la '
        'forme des rampes : elle était dans le principe',
    'Chaque titre est donc désormais amené sur un niveau de référence FIXE, '
        '−18 dB, le décile inférieur de la bibliothèque : neuf titres sur dix '
        'y arrivent exactement. L\'étalement de ce qu\'on entend (centiles 10 '
        'à 90) tombe de 4,8 décibels à ZÉRO. Deux titres qui se croisent sont '
        'alors déjà à niveau — le passage n\'a plus rien à corriger, et rien ne '
        'vient passer au-dessus de celui qui s\'achève',
    'Ce que ça coûte, dit franchement : l\'ensemble joue 2,3 décibels moins '
        'fort qu\'avant. On ne sait que retenir un morceau, jamais le pousser '
        'sans le faire saturer. Un niveau global plus bas se rattrape une fois '
        'avec le bouton de volume ; un écart entre deux titres se subit à '
        'chaque passage. Le réglage se coupe dans Paramètres → Lecture → Fondu',
    'Et le titre sortant est mis en sourdine AVANT qu\'on arrête son lecteur, '
        'jamais après. Reprendre la main en plein croisement — saut, pause, '
        'arrêt — pouvait lui laisser le temps d\'un éclat à plein volume : une '
        'augmentation de la chanson qui termine, très exactement',
  ]),
  ReleaseNote('3.35.0', [
    'Le lecteur ne touche plus au volume en dehors des transitions. C\'est là '
        'qu\'était l\'augmentation qui restait : pas dans le croisement, mais '
        'dans la remise à niveau qui le suivait. Un titre entrant retenu se '
        'voyait rendre ses décibels par une lente remontée — six secondes '
        'd\'abord, une vingtaine ensuite —, et une dérive de volume sous une '
        'musique installée s\'entend comme quelqu\'un qui monte le son, si '
        'lente soit-elle',
    'La mise à niveau se compare maintenant aux niveaux des MORCEAUX et non à '
        'ceux de leurs bords. Se caler sur la fin du sortant revenait à '
        'prendre son dernier soupir pour sa voix : un titre finit six décibels '
        'et demi sous son propre niveau, si bien qu\'une transition sur trois '
        'réclamait plus de douze décibels de correction. On retenait l\'entrant '
        'du maximum permis — six décibels — sans rien égaler pour autant, et '
        'il fallait bien les lui rendre ensuite',
    'Le volume posé pendant le croisement est désormais celui que le titre '
        'garde jusqu\'à sa dernière note : c\'est le niveau exact de celui '
        'qu\'il remplace, une fois pour toutes. Une pause, une reprise, un '
        'retour de fondu de fin ne l\'effacent plus',
    'Et la correction va dans les deux sens. Elle ne savait que retenir : une '
        'file de morceaux gravés fort ne pouvait que s\'enfoncer. Un morceau '
        'gravé bas fait maintenant remonter le niveau — jamais au-delà du '
        'plein volume, jamais plus de six décibels en dessous',
  ]),
  ReleaseNote('3.34.0', [
    'Le verre d\'Apple arrête d\'en faire trop. La disposition ne bouge pas '
        'd\'un pixel — c\'est la MATIÈRE qui se reprend. La fois d\'avant, '
        'pour répondre à « je ne vois aucune différence », tous les curseurs '
        'étaient montés à fond : un verre poussé à fond ne fait pas plus de '
        'verre, il fait du plastique irisé sur fond de taches grises',
    'Le flou descend de 28 à 10, la fourchette où le moteur travaille. À 28, '
        'le fond derrière une barre n\'était plus qu\'un aplat — et un aplat '
        'plié reste un aplat : la lentille n\'avait plus rien à réfracter et '
        'redevenait le panneau laiteux qu\'on lui reproche depuis le début. On '
        'lit de nouveau ce qui passe dessous, et la lisibilité du texte est '
        'reprise par le voile d\'iOS 26, qui blanchit le verre sans toucher à '
        'l\'encre',
    'Les ombres redeviennent celles d\'Apple : 6 % de noir sur 8 px, au lieu '
        'de 52 px de flou décalés de 22. Chaque vitre traînait un halo gris — '
        'sur le dock, sur les cartes, sous la pochette du lecteur',
    'Les cartes qui défilent ne clignotent plus. Le rendu le plus fin '
        'photographie le fond pour le plier : dans une liste qui bouge, cette '
        'photo montre ce qui était là juste avant. Il reste donc aux surfaces '
        'qui ne défilent pas (barres, lecteur, boutons flottants) ; le reste '
        'passe au rendu prévu pour le mouvement',
    'Et sur les appareils où le shader ne tourne pas, on n\'empile plus deux '
        'vitres l\'une sur l\'autre — c\'est ce qui donnait, là, un panneau '
        'blanc opaque à la place d\'une lentille. Épaisseur, prisme, éclat et '
        'fond d\'écran redescendent eux aussi aux valeurs de la matière',
  ]),
  ReleaseNote('3.33.0', [
    'Le verre d\'Apple se voit enfin. La réfraction livrée la fois d\'avant '
        'tournait bien — mais on la repeignait aussitôt : la vitre dessinée à '
        'la main, son reflet et son éclat d\'angle s\'empilaient à près de '
        'trois quarts de blanc dans le coin haut-gauche, c\'est-à-dire pile là '
        'où le fond se plie et se sépare en couleurs. La peinture s\'efface '
        'donc là où le shader tourne, et lui laisse la place',
    'La vitre est aussi plus épaisse et son prisme plus franc : la bande où le '
        'fond se déforme est maintenant assez large pour se voir sans la '
        'chercher, sur le dock comme sur le mini-lecteur. Là où le shader ne '
        'peut pas tourner, la vitre dessinée se peint en entier, comme avant — '
        'aucune barre ne peut disparaître',
    'Le lecteur plein écran a enfin du verre, lui aussi. Il était le seul '
        'écran à n\'en avoir aucun : des commandes nues posées sur un voile '
        'presque opaque. Le titre et la forme d\'onde se rangent maintenant '
        'sur une vitre, le transport et les actions sur une seconde, la flèche '
        'de fermeture devient un disque de verre, et le voile s\'allège pour '
        'qu\'il reste quelque chose à laisser passer',
    'Au passage, la pochette du lecteur rétrécit au lieu de pousser les '
        'commandes hors de l\'écran sur un petit téléphone',
  ]),
  ReleaseNote('3.32.0', [
    'Le thème Apple Liquid Glass réfracte enfin. C\'était ce qui lui manquait '
        'pour « vraiment » y ressembler : une lentille ne floute pas ce qu\'il '
        'y a derrière elle, elle le PLIE. Le fond se resserre et se décale sur '
        'tout le pourtour des barres, et ses couleurs s\'y séparent comme dans '
        'un prisme — c\'est cette déformation, bien plus que le liseré, qui '
        'fait la différence entre du verre et un rectangle flouté',
    'La déformation se calcule dans un shader, pixel par pixel, à partir du '
        'moteur de rendu liquid_glass_widgets. Sur les appareils où il ne peut '
        'pas tourner, la vitre dessinée d\'avant reprend la main : rien ne '
        'disparaît nulle part',
    'Le flou du thème redescend de 48 à 28. À 48, le fond n\'était plus qu\'une '
        'bouillie de couleurs : la lentille n\'avait plus rien à plier. Le '
        'givre reste plus profond que celui du verre Gullify, mais on '
        'reconnaît de nouveau ce qui passe dessous',
  ]),
  ReleaseNote('3.31.0', [
    'Le son ne remonte plus après un croisement. C\'est là que se cachait ce '
        'qui restait d\'enflure : un morceau finit presque toujours plus bas '
        'qu\'il n\'a joué, donc presque TOUS les passages retenaient le titre '
        'entrant de quelques décibels — et les lui rendaient six secondes plus '
        'tard. Une seconde transition, celle-là bien audible',
    'La remise à niveau prend maintenant tout son temps : un quart de décibel '
        'par seconde, le temps d\'un couplet pour retrouver le plein volume. '
        'À cette vitesse l\'oreille ne suit plus le niveau, elle entend la '
        'musique — et elle avance en décibels plutôt qu\'en amplitude, parce '
        'que c\'est ce que l\'oreille mesure',
    'Deux titres qui s\'enchaînent vite ne s\'empilent plus. Le titre entrant '
        'se cale désormais sur ce que le sortant fait VRAIMENT entendre, et '
        'plus seulement sur le niveau auquel il est gravé : un morceau encore '
        'en train de remonter de son propre croisement joue sous son niveau, '
        'et le suivant arrivait par-dessus',
    'Le medley des genres croisait ses extraits selon la loi qui fait enfler '
        'le passage de deux décibels — celle-là même qu\'on avait corrigée '
        'dans le lecteur. Il suit maintenant la même règle que le fondu '
        'enchaîné : le passage ne sonne ni plus fort ni plus faible que les '
        'extraits qu\'il relie',
  ]),
  ReleaseNote('3.30.0', [
    'Android Auto n\'affiche plus « Impossible de charger votre sélection » '
        'sur l\'écran d\'accueil de la voiture. Android demande au démarrage '
        'une liste à part, celle de la reprise, et y attend UN morceau '
        'jouable : Gullify répondait une liste vide, et c\'était l\'erreur',
    'Il y a maintenant une vignette « reprendre » : le dernier titre écouté, '
        'avec sa pochette et sa barre de progression. On le touche, et la file '
        'repart où on l\'avait laissée — à la piste et à la seconde près, même '
        'après que le téléphone a fermé l\'app',
    'Ce qu\'on écoutait est gardé sur le téléphone : la question arrive dans '
        'la voiture avant que la session ne soit rétablie, souvent sans '
        'réseau. Tant qu\'on n\'a encore rien écouté, la vignette propose la '
        'lecture aléatoire plutôt que de laisser un écran vide',
    'Le diagnostic Android Auto note aussi, désormais, ce qu\'on a demandé à '
        'jouer et pourquoi ça n\'a pas marché — il ne montrait jusqu\'ici que '
        'les listes affichées',
  ]),
  ReleaseNote('3.29.0', [
    'La chanson qui se termine n\'a plus l\'air de remonter le son pendant le '
        'croisement. La mise à niveau du passage comparait le volume MOYEN des '
        'deux morceaux ; or un croisement ne fait pas jouer des moyennes, il '
        'fait jouer la FIN de l\'un et le DÉBUT de l\'autre',
    'Et une chanson finit presque toujours plus bas qu\'elle n\'a joué : sur '
        'ta bibliothèque, cinq décibels de moins en médiane, cinquante-six '
        'titres sur soixante. Le titre suivant arrivait donc au volume moyen '
        'du précédent — plus fort que ce que le précédent faisait encore '
        'entendre',
    'Le serveur mesure maintenant les deux bords qui se croisent vraiment, et '
        'c\'est là-dessus que le titre entrant se cale. Rien d\'autre ne '
        'change : toujours six décibels de rattrapage au plus, jamais de '
        'poussée vers le haut, et le retour au volume normal une fois le '
        'passage terminé',
    'Chaque morceau se remesure une fois de plus, tout seul, à sa première '
        'lecture',
  ]),
  ReleaseNote('3.28.0', [
    'Le passage d\'un titre à l\'autre n\'enfle plus du tout : le titre '
        'suivant, quand il est GRAVÉ PLUS FORT que celui qui s\'achève, monte '
        'jusqu\'au niveau de ce dernier et pas au-dessus. Il retrouve son '
        'propre volume ensuite, tout doucement, une fois le passage terminé',
    'Le serveur mesurait déjà le niveau de chaque morceau sans que personne '
        's\'en serve : c\'est lui qui règle maintenant la hauteur du '
        'croisement, jusqu\'à six décibels de rattrapage',
    'La courbe du croisement a changé de loi : chaque titre passe à −4,5 dB '
        'au milieu du fondu au lieu de −3 dB. Deux musiques différentes qui '
        'jouent ensemble s\'entendent plus fort que la somme de leurs '
        'puissances — le passage compense désormais cet écart, sans creuser '
        'de trou pour autant',
  ]),
  ReleaseNote('3.27.0', [
    'Les paroles ne sont plus tranchées par des « … » : une phrase trop '
        'longue s\'étale d\'abord sur DEUX LIGNES, et ne rétrécit que si deux '
        'lignes ne suffisent toujours pas',
    'La place réservée à chaque phrase suit sa vraie hauteur : les phrases à '
        'deux lignes ne se marchent plus dessus et le défilement tombe pile '
        'sur la phrase chantée',
    'La mesure tient compte de la largeur de la feuille et de la taille de '
        'texte réglée dans le téléphone : à l\'horizontale ou en gros '
        'caractères, chaque phrase reste entière',
  ]),
  ReleaseNote('3.26.0', [
    'Le thème « Apple Liquid Glass » se voit enfin : il repeint aussi le FOND '
        'D\'ÉCRAN. De grands halos colorés, tirés de ta couleur d\'accent, '
        'remplacent le gris perle — sans rien dessous, la vitre la plus fine '
        'ne rendait qu\'un gris',
    'La vitre a maigri de moitié et le flou a doublé de profondeur : les '
        'barres, le dock et le mini-lecteur laissent désormais passer la '
        'couleur du dessous au lieu de la masquer',
    'Les arêtes accrochent bien plus la lumière : on voit la tranche du '
        'verre, un reflet rasant en haut à gauche et l\'éclat dans l\'angle',
    'Le verre déborde des barres : les gélules de filtre, les champs de '
        'recherche, les feuilles et les boîtes de dialogue deviennent du '
        'verre eux aussi',
    'Ta couleur et le clair/sombre restent les tiens, et le verre de toujours '
        'ne bouge pas d\'un pixel quand le thème est éteint',
  ]),
  ReleaseNote('3.25.0', [
    'Un thème « Apple Liquid Glass » rejoint le rétro Winamp dans les thèmes '
        'à part : Paramètres → Apparence, l\'interrupteur juste au-dessus du '
        'rétro. Les deux s\'excluent, et l\'éteindre ramène le verre de '
        'toujours',
    'C\'est le verre d\'iOS 26 : une vitre bien plus fine (on lit au '
        'travers), un flou plus profond qui ravive les couleurs du dessous, '
        'des arêtes qui accrochent la lumière et des angles en superellipse — '
        'les commandes deviennent des gélules, les boutons ronds de vraies '
        'lentilles',
    'À la différence du rétro, il ne confisque rien : ta couleur d\'accent et '
        'le clair/sombre restent les tiens. Chez Apple, le verre est une '
        'matière, pas une palette',
    'La mise en page ne bouge pas d\'un pixel : mêmes écrans, mêmes gestes, '
        'seule la peinture change',
  ]),
  ReleaseNote('3.24.0', [
    'Il n\'y a plus de catalogue public : le catalogue a été transféré dans '
        'ta liste, telle que tu la voyais. Tes favoris et tes dossiers ont '
        'suivi, et ce que tu avais déjà supprimé n\'est pas revenu',
    'Chaque utilisateur a désormais sa propre liste : renommer, changer '
        'l\'icône ou supprimer une station ne regarde plus que toi. Une '
        'suppression est définitive — il n\'y a plus de station « masquée »',
    'Les jumelles du catalogue ont fondu au passage : une centaine de '
        'stations servaient le même flux sous deux noms, il n\'en reste '
        'qu\'une de chaque',
    'Le menu « … » propose « Importer le catalogue Radio Browser » pour '
        'reprendre les stations canadiennes quand tu veux, sans jamais '
        'dupliquer celles que tu as déjà',
  ]),
  ReleaseNote('3.23.0', [
    'La liste de radios est la tienne : ce que tu y supprimes s\'en va pour '
        'de bon, station du catalogue public comprise. Ta liste n\'est plus '
        'celle de tout le monde',
    'Pour épurer vite : « Sélectionner », puis « Tout sélectionner » — qui ne '
        'prend que ce qui est affiché. Filtre par genre ou cherche un mot, et '
        'tout ce lot part d\'un seul geste',
    'Le catalogue public s\'éteint dans le menu « … » : il ne reste alors que '
        'tes stations. Tes favoris peuvent être recopiés dans ta liste avant '
        'la fermeture, et « Copier dans ma liste » fait de même pour '
        'n\'importe quelle station du catalogue',
    'Rien n\'est perdu : « Restaurer les stations supprimées » ramène tout le '
        'catalogue, et le rallumer se fait au même endroit',
  ]),
  ReleaseNote('3.22.0', [
    'L\'accueil ne dit plus bonjour : la mouette et le nom « Gullify » '
        'prennent toute la place en haut de l\'écran',
  ]),
  ReleaseNote('3.21.0', [
    'Un album rangé sous le mauvais nom se corrige depuis sa fiche : '
        '« Corriger l\'artiste ou le titre » dans le menu. Les deux noms '
        'arrivent déjà remplis — il n\'y a que la faute à réparer',
    'L\'album va REJOINDRE l\'artiste ainsi nommé, celui qui existe déjà avec '
        'ses autres albums, sa photo et ses favoris ; s\'il s\'y trouve un '
        'album du même titre, les deux n\'en font plus qu\'un. L\'artiste '
        'laissé sans rien s\'en va',
    'Les tags des fichiers sont corrigés au passage — sinon le prochain scan '
        'ramènerait l\'erreur — sans toucher à la pochette ni au reste du '
        'tag. Les fichiers ne changent pas de dossier',
  ]),
  ReleaseNote('3.20.0', [
    'La jaquette d\'un album se choisit maintenant à la main : « Changer la '
        'jaquette » dans le menu de la page d\'album. Les pochettes que '
        'YouTube Music et Deezer ont sous « artiste titre » s\'affichent avec '
        'leur titre et leur artiste — de quoi repérer la compilation ou '
        'l\'album homonyme avant de choisir',
    'Rien ne convient ? Le texte cherché se change (titre original, '
        'réédition, album mal taggé), un lien se colle, ou une image du '
        'téléphone fait l\'affaire',
    'La jaquette choisie passe devant le folder.jpg du dossier et devant la '
        'pochette des tags, jusque dans Android Auto — sans jamais toucher '
        'aux fichiers de musique. « Jaquette automatique » rend la main à ce '
        'que le serveur trouve tout seul',
  ]),
  ReleaseNote('3.19.0', [
    'Correctif du fondu enchaîné : le passage d\'un titre à l\'autre enflait, '
        'parce que le titre qui arrive commençait à monter pendant que le '
        'précédent jouait encore à plein volume. Les deux musiques '
        's\'ajoutaient — maintenant le suivant attend sagement, muet, le temps '
        'de son intro, et les deux volumes réunis ne pèsent jamais plus qu\'un '
        'seul titre',
    'Accueil : la mouette et « Gullify » en en-tête, à la place du mot '
        '« Accueil » — l\'onglet disait déjà où on est',
  ]),
  ReleaseNote('3.18.0', [
    'Le tampon d\'avance : les prochains titres de la file descendent sur le '
        'téléphone pendant que tu écoutes celui d\'avant, et se jouent depuis '
        'là. Un tunnel, un ascenseur ou un bout de campagne ne coupent plus '
        'la musique — il n\'y a plus rien à demander au réseau au moment de '
        'l\'entendre',
    'Réglable dans Paramètres → Lecture → Tampon d\'avance : de un titre à '
        'toute la file, avec la place que tu lui accordes. Trois titres et '
        '512 Mo par défaut',
    'Le tampon se garde d\'une écoute à l\'autre et s\'efface tout seul : '
        'les plus vieux titres partent quand la place est pleine, jamais ceux '
        'de la file en cours. Rien à voir avec les téléchargements, qui '
        'restent tant que tu ne les supprimes pas',
    'Un titre à la fois, en arrière-plan, pour ne pas gêner ce qui joue. Les '
        'titres déjà téléchargés ne sont pas repris ; le karaoké et la '
        'lecture aléatoire, eux, continuent de passer par le serveur',
  ]),
  ReleaseNote('3.17.0', [
    'Un album entier se prête maintenant comme une chanson : « Partager '
        'l\'album » dans le menu de la page d\'album donne un lien de 24 h '
        'qui s\'ouvre sur la pochette et la liste des titres, à écouter d\'un '
        'bout à l\'autre sans compte',
    'Un artiste se prête pareil, avec toute sa discographie dans l\'ordre des '
        'albums — du plus récent au plus ancien',
    'La page du lien enchaîne les titres toute seule et laisse choisir '
        'lequel écouter ; l\'aperçu envoyé par SMS annonce le nombre de '
        'titres et le temps qu\'il reste au lien',
    'Le lien n\'ouvre que ce qui a été partagé : un titre qui n\'est pas dans '
        'l\'album ou chez l\'artiste prêté reste inaccessible, et tout '
        's\'efface au bout de 24 h comme avant',
  ]),
  ReleaseNote('3.16.0', [
    'Les deux pages ouvertes hors de l\'app portent enfin la nouvelle '
        'mascotte : celle d\'une chanson prêtée (le lien de 24 h) et celle '
        'où les invités rejoignent une partie. Elles montraient encore '
        'l\'ancienne mouette de profil',
    'La marque y est refaite en deux morceaux — la mouette détourée, puis '
        '« Gullify » écrit à côté — au lieu de l\'ancienne image d\'un seul '
        'tenant, dont le mot manuscrit ne se sépare pas du dessin',
    'Une chanson prêtée sans pochette montre la mascotte plutôt qu\'une note '
        'de musique, dans la page comme dans l\'aperçu du lien envoyé par '
        'SMS',
  ]),
  ReleaseNote('3.15.0', [
    'Le rétro Winamp prend le design que tu as dessiné : « chrome & LCD ». '
        'Le gris du châssis devient un vrai chrome en dégradé, les vitres '
        'passent au noir verdâtre et le vert au phosphore',
    'Deux polices bitmap embarquées : Silkscreen pour tout ce qui est GRAVÉ '
        'dans la tôle (titres de section, libellés de boutons, nom de '
        'l\'écran), VT323 pour tout ce qui s\'AFFICHE derrière une vitre. '
        'C\'est le lettrage, plus que la couleur, qui date l\'objet',
    'La barre de navigation devient la rangée de boutons d\'un lecteur de '
        '1999 : des plaques de chrome gravées LIB, SRC, VID, RAD, FAV, JEU, '
        'enfoncées et allumées en vert quand on y est (l\'appui long donne '
        'toujours le nom complet)',
    'Chaque onglet se coiffe de la réglette du châssis : « GULLIFY », les '
        'hachures, et le nom de l\'écran en phosphore à droite',
    'Tout champ de saisie devient un afficheur : recherche, filtres, tout ce '
        'qui se tape s\'écrit en vert sur noir. Les filtres de genre et '
        'd\'année deviennent des onglets de chrome carrés',
    'Dans le lecteur : la pochette est sertie dans une plaque de chrome, la '
        'forme d\'onde passe derrière une vitre (vert vif pour ce qui est '
        'joué, vert éteint pour la suite), et les actions du bas prennent '
        'chacune leur case',
    'L\'ambre rejoint le vert comme seconde couleur du châssis, et la barre '
        'de titre du lecteur passe du bleu au chrome, nom d\'album gravé en '
        'phosphore',
    'Le mini-lecteur affiche le titre et l\'artiste derrière une vitre, comme '
        'la ligne défilante de l\'original',
  ]),
  ReleaseNote('3.14.0', [
    'Une idée peut désormais porter des pièces jointes : captures d\'écran, '
        'maquettes, logs, n\'importe quel fichier (10 Mo chacun, 20 par '
        'idée). Le trombone est à côté du champ de saisie pour une nouvelle '
        'idée, et sous chaque idée déjà notée',
    'Les fichiers joints se revoient dans l\'app (aperçu des images), '
        's\'ouvrent hors de l\'app d\'un appui, et se retirent un par un',
    'Claude LIT ces fichiers avant de coder quand tu lui confies l\'idée : '
        'une capture de ce qui cloche vaut mieux qu\'un paragraphe',
  ]),
  ReleaseNote('3.13.0', [
    'Le rétro Winamp ressemble enfin à un Winamp : ce qui manquait n\'était '
        'pas la couleur mais le relief. Les plaques ont un vrai biseau à deux '
        'traits (clair puis très clair en haut, sombre puis très sombre en '
        'bas) et le gris a le grain de la tôle brossée',
    'Le lecteur a sa barre de titre bleu nuit hachurée, avec le nom de '
        'l\'album gravé au milieu (toujours cliquable) et la petite croix '
        'carrée à droite',
    'Le temps n\'est plus écrit mais DESSINÉ, segment par segment, segments '
        'éteints visibles en filigrane comme sur un vrai afficheur',
    'L\'analyseur de spectre passe en colonnes de blocs, du vert à l\'ambre, '
        'avec le plot de crête gris qui retombe',
    'Deux cases creuses à côté du temps : le format du fichier (MP3, FLAC…) '
        'et le rang du titre dans la file, plus les voyants MONO/STEREO',
    'Boutons de transport gravés à la place des ronds : précédent, '
        'lecture/pause, suivant, et les bascules aléatoire/répétition qui '
        'restent enfoncées quand elles sont actives',
    'La barre de position devient une rainure creuse avec son bloc '
        'coulissant, la pochette s\'encastre dans un cadre creux, et le '
        'bouton d\'accueil du dock devient une plaque carrée',
    'Correction : un titre assez court pour ne pas défiler pouvait faire '
        'râler l\'afficheur au moment de quitter le lecteur',
  ]),
  ReleaseNote('3.12.0', [
    'Un thème rétro Winamp, à part des autres : Paramètres → Apparence → '
        '« Rétro Winamp ». Châssis gris métal, plaques biseautées (lumière en '
        'haut, ombre en bas), angles carrés, pochettes carrées et vert '
        'd\'afficheur partout',
    'Le lecteur retrouve son afficheur : temps en gros chiffres verts (les '
        'deux points clignotent à la pause, comme avant), titre qui défile '
        'quand il est trop long, et l\'analyseur de spectre qui saute à côté',
    'Le mini-lecteur passe lui aussi en chasse fixe verte',
    'Rien n\'a bougé d\'un pixel : mêmes écrans, même mise en page, mêmes '
        'gestes — seule la peinture change. En l\'éteignant, le verre revient '
        'exactement comme il était, avec ta couleur et ton mode',
    'Tant qu\'il est levé, l\'accent et le mode clair/sombre n\'ont pas de '
        'prise : Winamp n\'a qu\'une seule tête',
  ]),
  ReleaseNote('3.11.0', [
    'Un réveil matinal : Paramètres → Lecture → « Réveil ». Une heure, des '
        'jours, et la musique de ton choix — le réveil pioche dans toute la '
        'bibliothèque, un genre, une playlist ou tes favoris, comme les jeux',
    'Le son monte doucement : la musique démarre à volume nul et met le temps '
        'réglé (5 min par défaut, jusqu\'à 20) à atteindre son niveau. Le '
        'volume média est monté tout seul au réveil, puis remis comme il était '
        'quand tu arrêtes',
    'À l\'heure dite, Android réveille le téléphone et Gullify s\'ouvre tout '
        'seul, par-dessus l\'écran verrouillé : « Encore 9 min », « Garder la '
        'musique » ou « Arrêter », les trois dans le bas de l\'écran',
    'Ou un buzz, au choix : une sonnerie embarquée dans l\'app. Elle prend '
        'aussi le relais toute seule si le serveur est injoignable au petit '
        'matin — un réveil ne dépend pas du réseau',
    'Et un filet : si l\'app ne démarrait pas, la sonnerie du système se '
        'déclenche 90 secondes plus tard. L\'alarme se repose seule après un '
        'redémarrage du téléphone',
    'Avant de lui faire confiance : « Sonner dans une minute », en bas de '
        'l\'écran du réveil — écran éteint, téléphone posé, pour vérifier une '
        'bonne fois que la sonnerie ouvre bien l\'app',
  ]),
  ReleaseNote('3.10.0', [
    'La bibliothèque se parcourt aussi par année : nouvel onglet « Années », '
        'entre Genres et Favoris. Les millésimes sont rangés par décennie, du '
        'plus récent au plus ancien, avec la mosaïque de leurs pochettes',
    'Chaque année a sa radio : « Radio 1994 » lance les titres sortis cette '
        'année-là, mélangés — une machine à remonter le temps qui ne pioche '
        'que dans ta collection',
    'La page d\'une année montre aussi tous ses albums, comme une page de '
        'genre',
    'L\'année vient de l\'album : un album sans date n\'apparaît nulle part '
        'ici. Sa date se complète depuis l\'éditeur de tags',
  ]),
  ReleaseNote('3.9.0', [
    'Le fondu enchaîné se cale enfin sur la musique et non sur le chronomètre : '
        'le serveur écoute les bords de chaque titre (son niveau, une demi-'
        'seconde à la fois) et le lecteur taille son passage dessus',
    'Un titre qui finit sur un blanc de fichier ne fait plus attendre : le '
        'suivant démarre avant le silence, jamais de trou entre deux morceaux',
    'Un titre qui s\'éteint tout seul se fait couvrir pendant toute sa '
        'descente — jusqu\'au double de la durée réglée. Un titre qui s\'arrête '
        'net, lui, garde le croisement réglé : c\'est là qu\'il sert vraiment',
    'Un morceau qui met du temps à démarrer part en avance, pour que sa '
        'première vraie note tombe pile à la fin de la précédente. Celui qui '
        'joue, lui, garde son volume tant que rien ne vient le remplacer',
    'Réglable dans Paramètres → Lecture → Fondu → « Croisement intelligent ». '
        'Sans réseau, ou sur un titre que le serveur ne sait pas mesurer, le '
        'croisement reprend simplement la durée réglée',
  ]),
  ReleaseNote('3.8.0', [
    'La photo d\'un artiste se change à la main : page de l\'artiste → les '
        'trois points en haut à droite → « Changer l\'image », au même endroit '
        'que le genre',
    'Le dialogue montre d\'abord ce que YouTube Music et Deezer ont sous ce '
        'nom : une tape sur la bonne photo, c\'est réglé',
    'Chaque proposition porte le nom que le service lui donne — c\'est là '
        'qu\'on voit que c\'est l\'homonyme qui avait été trouvé. Le nom '
        'cherché se change alors dans le champ du haut, pour tomber sur le bon '
        'artiste',
    'Sinon : coller un lien vers n\'importe quelle image du web, ou choisir '
        'une photo du téléphone',
    '« Image automatique » défait le choix : l\'image du dossier de l\'artiste, '
        'ou celle trouvée sur le web, reprend la main',
  ]),
  ReleaseNote('3.7.0', [
    'Les jeux ressemblent enfin à des jeux : un vinyle tourne pendant '
        'l\'extrait, le chrono fait le tour du disque et rougit sur la fin, et '
        'une onde sonore montre que ça joue même le son au minimum',
    'Bonne réponse : la carte s\'illumine, des étincelles partent et le '
        'téléphone donne une petite tape. Mauvaise réponse : l\'écran encaisse '
        'le coup. La pochette, elle, se retourne pour se montrer',
    'Tout ce sur quoi on tape vite est descendu dans la zone du pouce, en plus '
        'gros : réponses franches qui s\'enfoncent sous le doigt, et zones de '
        'dépôt de la frise Chrono deux fois plus larges et lumineuses',
    'Le score saute quand il monte, le record se porte en médaille dorée, et '
        'la fin de partie fête les records comme il se doit',
    'La page des invités d\'une partie reçoit le même traitement : vinyle, '
        'onde, chrono en anneau, vibrations et étincelles — sans rien alourdir '
        'au chargement',
  ]),
  ReleaseNote('3.6.0', [
    'Le fondu entre les titres devient un vrai fondu enchaîné : le titre '
        'suivant démarre et monte pendant que celui en cours descend, les deux '
        'dans les oreilles en même temps. Plus de silence au milieu du passage',
    'Le croisement dure la durée réglée dans Paramètres → Lecture → Fondu, sans '
        'jamais prendre plus du tiers d\'un titre : un interlude de vingt '
        'secondes s\'entend encore tout seul',
    'Le titre suivant se charge dix secondes à l\'avance : il part à l\'heure, '
        'même en 4G. Le dernier titre d\'une file, lui, n\'a personne avec qui '
        'se croiser — il s\'éteint seul, comme avant',
    'Pause, saut, retour en arrière ou nouvelle file en plein croisement : le '
        'titre sortant se tait aussitôt, jamais deux musiques qui traînent '
        'ensemble. L\'ordre aléatoire en cours est conservé d\'un titre à '
        'l\'autre',
  ]),
  ReleaseNote('3.5.0', [
    'Le fondu du lecteur se règle enfin : Paramètres → Lecture → Fondu. Le '
        'son monte au démarrage et descend avant la pause, sur la durée que '
        'tu choisis — d\'une demi-seconde à huit secondes',
    'Nouveau : le fondu entre les titres (à activer dans le même écran). '
        'Chaque titre s\'efface sur sa fin et le suivant se lève, sans trou '
        'entre les deux; ça vaut aussi pour un titre rejoué en boucle',
    'Le fondu ne peut plus rester coincé : reprise en arrière, saut au titre '
        'suivant, fin de la file ou réglage éteint en cours de route, le '
        'volume revient toujours. Et une radio, qui n\'a pas de fin, n\'est '
        'jamais fondue',
    'Appuyer sur lecture pendant le fondu de la pause annule la pause au lieu '
        'de couper le son au milieu',
  ]),
  ReleaseNote('3.4.0', [
    'Les nouveautés de la recherche ne sont plus un fourre-tout : elles sont '
        'reclassées pour toi, avec en tête les sorties des artistes que tu '
        'écoutes déjà — c\'est écrit sous leur titre',
    'Les pièces radiophoniques allemandes, les mixes de DJ, la musique de gym '
        'et les sorties écrites dans un alphabet qu\'on ne lit pas descendent '
        'au fond de la liste, et les albums déjà rangés dans la bibliothèque '
        'avec eux',
    'Gullify annonce maintenant le Canada à YouTube Music, pour que la '
        'recherche parle du bon marché (la page des nouveautés, elle, est la '
        'même partout dans le monde : le pays n\'y change rien)',
  ]),
  ReleaseNote('3.3.0', [
    'L\'onglet Recherche, champ vide, affiche maintenant les nouveautés de '
        'YouTube Music : les sorties du moment, prêtes à télécharger d\'un tap '
        'comme n\'importe quel résultat',
    'Seuls les ALBUMS sont listés — les singles et les EP, qui noyaient la '
        'liste, sont écartés',
    'La liste montre douze sorties, « Charger plus » en révèle davantage; les '
        'albums déjà dans la bibliothèque portent leur pastille',
  ]),
  ReleaseNote('3.2.0', [
    'La mouette du médaillon des pages vides — celle qu\'on voit quand il n\'y '
        'a aucune notification — n\'est plus teintée de la couleur d\'accent '
        'choisie : elle est gravée en noir et blanc sur un disque de verre '
        'neutre',
    'Elle est aussi recentrée : elle était calée vers le bas du disque et '
        's\'y dissolvait, elle est maintenant posée bien au milieu',
  ]),
  ReleaseNote('3.1.0', [
    'Dans Android Auto, un genre s\'écoute maintenant d\'un seul geste : '
        '« Tout lire » et « Lecture aléatoire » attendent en tête de la liste '
        'des artistes du genre. Plus besoin de choisir un artiste, puis un '
        'album, puis un titre au volant',
    'Les listes « Genres » et « Albums » ont elles aussi leurs deux entrées '
        'de lecture en tête, comme « Artistes » : partout où il y a plusieurs '
        'choix, la musique peut partir tout de suite',
    'Le « Tout lire » d\'un genre suit l\'ordre artiste, album, piste ; '
        '« Lecture aléatoire » brasse tout le genre',
  ]),
  ReleaseNote('3.0.0', [
    'La mouette a un nouveau visage : elle regarde droit devant, casque sur '
        'les oreilles et grosses lunettes. C\'est elle qu\'on retrouve '
        'maintenant sur l\'icône de l\'app, sur l\'écran de démarrage, à la '
        'connexion et sur les pages vides',
    'Le fond de l\'icône passe au bleu-vert de la nouvelle mascotte, et '
        'l\'icône des notifications de lecture suit la même silhouette',
    'Le site et les pages de partage arborent la nouvelle frimousse : '
        'favicon, icône d\'écran d\'accueil et pochette par défaut des albums '
        'sans jaquette',
  ]),
  ReleaseNote('2.99.0', [
    'Les albums téléchargés dernièrement avaient chaque titre en double : deux '
        'téléchargements qui se terminaient en même temps lançaient deux '
        'analyses du même artiste, et chacune inscrivait le même fichier. Les '
        'doublons déjà en base ont été fusionnés — favoris, listes de lecture '
        'et compteurs d\'écoute conservés — et la base refuse maintenant '
        'd\'inscrire deux fois le même fichier',
    'Un album (ou un titre) déjà dans la bibliothèque porte la pastille '
        '« Déjà là » dans la recherche YouTube Music, et la fenêtre de '
        'téléchargement le rappelle avant de lancer quoi que ce soit. Un '
        '« Télécharger quand même » reste là pour reprendre un album '
        'incomplet',
    'Un album déjà en cours de téléchargement ne se relance plus du tout : '
        'deux téléchargements dans le même dossier, c\'est exactement ce qui '
        'fabriquait les doublons',
  ]),
  ReleaseNote('2.98.0', [
    'Une chanson se prête : « Partager » — dans le menu d\'un titre (appui '
        'long) comme dans le lecteur — tire un lien à envoyer par SMS. La '
        'personne qui le reçoit écoute la chanson dans son navigateur, sans '
        'compte et sans installer quoi que ce soit, exactement comme une '
        'invitation à une partie',
    'Le lien s\'efface tout seul au bout de 24 h : passé ce délai la page ne '
        'montre plus rien. « Désactiver le lien » le coupe avant l\'heure si '
        'on se ravise',
    'Un lien n\'ouvre qu\'une seule chanson — jamais la bibliothèque, jamais '
        'le fichier d\'origine. La page d\'écoute a le visage de l\'app '
        '(verre nuit, pochette, bouton d\'accent) et l\'aperçu du SMS montre '
        'déjà la pochette et le titre',
  ]),
  ReleaseNote('2.97.0', [
    'La page d\'un artiste qui vient d\'entrer dans la bibliothèque ne reste '
        'plus sur le logo Gullify : le serveur va chercher sa photo au moment '
        'où la page s\'ouvre, sur YouTube Music d\'abord (le catalogue '
        'québécois et francophone y est bien mieux servi), sur Deezer ensuite. '
        'Une fois trouvée, elle est gardée — et l\'artiste l\'a aussi dans les '
        'listes, la voiture et la notification',
    'La photo n\'est prise que si le nom correspond vraiment : YouTube et '
        'Deezer répondent toujours quelque chose, même à un nom qui n\'existe '
        'pas, et coller le visage d\'un autre est pire que pas de photo du '
        'tout. Un artiste que personne n\'a n\'est pas redemandé avant une '
        'semaine, et les fourre-tout (« Unknown Artist », « Various Artists ») '
        'sont écartés',
    'La recherche ne part que depuis la page d\'un artiste, une à la fois : '
        'ouvrir la liste des artistes n\'en déclenche aucune',
  ]),
  ReleaseNote('2.96.0', [
    'Le mini-lecteur répond au pouce : un balayage vers le haut ouvre le '
        'lecteur complet, un balayage vers le bas ferme le lecteur — le son '
        's\'arrête, la file se vide et la carte disparaît du bas de l\'écran',
    'Fermer reste rattrapable : « Annuler » rouvre la file à la piste et à la '
        'seconde où elle s\'était arrêtée. Le balayage vers le bas demande un '
        'geste un peu plus franc que vers le haut, tant qu\'à couper la musique',
    'Le balayage horizontal ne change pas : à gauche la piste suivante, à '
        'droite la précédente',
  ]),
  ReleaseNote('2.95.0', [
    'Les écrans vides (aucune notification, aucun favori, aucun téléchargement, '
        'aucun résultat…) changent de visage : la mouette y est gravée en '
        'monochrome — une seule teinte, tirée de la couleur d\'accent — au '
        'creux d\'un médaillon de verre, et se dissout vers le bas au lieu de '
        's\'arrêter net',
    'Le trou de transparence en pleine poitrine de la mascotte est bouché : le '
        'fond se voyait à travers elle, et ça se remarquait surtout sur base '
        'sombre. La correction profite aussi aux écrans de connexion et de '
        'serveur, qui l\'affichent en couleurs',
  ]),
  ReleaseNote('2.94.0', [
    'Un bouton « micro barré » s\'ajoute en haut des paroles : il passe le '
        'titre en cours en version karaoké, voix atténuée, sans perdre une '
        'seconde de lecture — même file, même piste, même endroit. Rebasculer '
        'le bouton rend la voix',
    'Comment ça marche, et ce que ça vaut : il n\'existe aucune API de '
        'versions karaoké, et une vraie séparation des pistes demanderait un '
        'modèle de plusieurs gigaoctets. Le serveur fait donc l\'autre chose '
        'que la technique sait faire vite et bien : il annule le centre du '
        'mixage, là où la voix lead se trouve presque toujours, en gardant '
        'les graves. Ce n\'est pas un instrumental de studio — les chœurs '
        'centrés et une partie de la caisse claire partent avec la voix — '
        'mais c\'est de quoi chanter dessus',
    'Le rendu se fait une fois par titre, en quelques secondes, et le serveur '
        'le garde. Le bouton attend qu\'il soit prêt avant de basculer, et '
        'prépare d\'avance le titre suivant pour que le mode tienne d\'un '
        'morceau à l\'autre. Un titre mixé trop au centre (vieux '
        'enregistrements, mono) est refusé en disant pourquoi : il n\'y a '
        'rien à retirer sans effacer le reste',
    'Un titre téléchargé continue de jouer depuis le téléphone quand une file '
        'se construit : le karaoké vit sur le serveur, il ne doit jamais '
        'ramener la voiture sans réseau vers le réseau',
  ]),
  ReleaseNote('2.93.0', [
    'Dans le lecteur, le nom de l\'album (en haut) et celui de l\'artiste '
        '(sous le titre) mènent maintenant à leur page : un petit chevron '
        'indique qu\'on peut y aller, et le lecteur se referme en passant la '
        'main — on revient donc de l\'artiste à la page d\'où l\'on écoutait, '
        'mini-lecteur toujours là, plutôt que de rouvrir le plein écran',
    'Si le lecteur avait justement été ouvert depuis cet album (ou cet '
        'artiste), il se contente de se refermer : plus de doublons empilés '
        'derrière le bouton retour. Les titres sans album ni artiste connus '
        '(radio, pré-écoute YouTube) gardent un texte simple',
  ]),
  ReleaseNote('2.92.0', [
    'La page des accords a maintenant son accordeur : le bouton en forme de '
        'cadran, à côté des boutons de transposition, ouvre un accordeur qui '
        'écoute la guitare au micro. La note entendue s\'affiche en grand, '
        'l\'aiguille dit de combien on est trop grave ou trop aigu, et la '
        'corde visée s\'allume — verte quand elle est juste',
    'L\'accordeur part sur l\'accordage annoncé par la grille du titre '
        '(Drop D, demi-ton plus bas…) et huit accordages sont proposés, du '
        'standard au DADGAD. La musique se met en pause le temps d\'accorder '
        '— sans quoi le micro entendrait le haut-parleur avant la corde — et '
        'repart à la fermeture, l\'écran restant allumé pendant ce temps',
  ]),
  ReleaseNote('2.91.0', [
    'Un bouton guitare rejoint les paroles dans le lecteur : il ouvre la '
        'grille d\'accords du titre en cours, accords en couleur au-dessus '
        'des paroles, avec le capo, la tonalité et l\'accordage annoncés en '
        'haut. Les grilles viennent d\'Ultimate-Guitar, et le serveur garde '
        'celles qu\'il a déjà trouvées',
    'Chaque accord de la grille est dessiné : un petit manche avec les cases, '
        'les cordes à vide et les cordes étouffées, pour ne pas avoir à '
        'chercher le doigté ailleurs',
    'Deux boutons pour jouer avec : « + » et « − » transposent toute la '
        'grille sans décaler les accords au-dessus des syllabes, et le '
        'défilement automatique — quatre vitesses — fait avancer la page '
        'pendant qu\'on a les deux mains sur la guitare. Si aucune grille '
        'n\'existe, l\'app propose d\'aller chercher soi-même',
  ]),
  ReleaseNote('2.90.0', [
    'Android Auto sans réseau ne reste plus sur « Aucune sélection ». La '
        'vraie raison : au démarrage dans la voiture, l\'app demandait au '
        'serveur de confirmer la session; sans réseau elle la jetait, et la '
        'bibliothèque n\'avait plus rien à répondre — même une fois le signal '
        'revenu. Le jeton est maintenant gardé : les listes se remplissent '
        'toutes seules dès que le serveur répond de nouveau',
    'À la place d\'un écran vide, chaque liste qui n\'a pas pu se charger '
        'propose « Réessayer » et affiche les titres téléchargés sur le '
        'téléphone, jouables sans réseau. Le réessai automatique, lui, ne '
        'baisse plus les bras au bout de deux minutes : il attend le retour du '
        'signal aussi longtemps qu\'il faut, et recharge l\'écran de la voiture '
        'sans qu\'on ait à y toucher',
    'Nouvelle entrée « Téléchargements » dans la Bibliothèque d\'Android '
        'Auto : tout lire, en aléatoire ou un titre précis, sans la moindre '
        'connexion. La recherche, vocale ou au clavier, y pioche aussi quand '
        'le serveur est injoignable',
  ]),
  ReleaseNote('2.89.0', [
    'Écouter un titre trouvé dans la recherche YouTube, c\'est maintenant le '
        'lecteur de Gullify qui le fait. Cette pré-écoute avait le sien, à '
        'l\'écart : le lecteur ne s\'ouvrait pas, la notification ne disait '
        'rien, et l\'écran éteint coupait le son au bout de quelques secondes. '
        'Elle part désormais comme une chanson — mini-lecteur, écran '
        'verrouillé, veille — et remplace la file d\'attente, comme une radio',
    'Du coup, plus jamais deux sons à la fois. Une pré-écoute lancée puis un '
        'medley de genre ouvert dans la foulée jouaient l\'un par-dessus '
        'l\'autre : chacun ne faisait taire que le lecteur principal, qui ne '
        'jouait pas. Le medley coupe maintenant la pré-écoute, et la '
        'pré-écoute coupe le medley',
    'Le medley de genre, lui, garde son lecteur à part et s\'arrête toujours '
        'à la fermeture du dialogue : il croise deux extraits à la fois pour '
        'ses fondus, ce qu\'un lecteur unique ne sait pas faire, et il ne doit '
        'pas jeter la file d\'attente en cours à chaque artiste rangé. Il sert '
        'à choisir un genre, pas à écouter',
  ]),
  ReleaseNote('2.88.0', [
    'Les lecteurs de Gullify ne sont plus « chacun le sien ». La version '
        'précédente leur donnait le même réglage, mais chacun gardait le sien '
        'allumé dans son coin pour la vie de l\'app. Ils se passent maintenant '
        'les mêmes : la pré-écoute YouTube, le medley de genre, les extraits '
        'des manches et les messages vocaux des parties en empruntent un le '
        'temps de faire du son, et le rendent en se taisant. Le medley qui '
        's\'arrête laisse ses deux lecteurs à la manche de jeu suivante, qui les '
        'reprend tels quels',
    'Au repos, l\'app n\'en garde donc plus un seul allumé — un lecteur qui ne '
        'joue pas tient quand même un décodeur du téléphone, et il y en avait '
        'jusqu\'à cinq. Un lecteur rendu est arrêté et remis à plein volume '
        'avant d\'être reprêté : un fondu de medley ne peut plus laisser la '
        'manche suivante muette',
    'Le lecteur principal, lui, reste à part : c\'est le seul qui tient la file '
        'd\'attente et la notification, et le seul qu\'on ne prête à personne',
  ]),
  ReleaseNote('2.87.0', [
    'Tous les lecteurs de Gullify sortent maintenant du même moule. La '
        'pré-écoute YouTube, le medley de genre, les extraits des jeux et les '
        'messages vocaux des parties gardaient chacun un lecteur brut, sans '
        'rien du réglage patiemment mis au point pour le lecteur principal. Ils '
        'tiennent désormais eux aussi le verrou qui garde la Wi-Fi et le '
        'processeur actifs pendant la lecture — c\'est ce qui évitait déjà les '
        '« mise en tampon » écran éteint',
    'Et les extraits partent plus vite. Un medley ou une manche de jeu n\'a pas '
        'besoin du même tampon qu\'un morceau écouté d\'un bout à l\'autre : on '
        'télécharge moins d\'avance pour vingt-six secondes de musique, et la '
        'première note arrive en une seconde et demie au lieu de deux et demie',
  ]),
  ReleaseNote('2.86.0', [
    'Ranger les genres se fait maintenant à la chaîne. Le dialogue offre deux '
        'boutons : « Enregistrer », qui range et referme, et « Enregistrer et '
        'suivant », qui range et rouvre aussitôt le choix sur l\'artiste '
        'suivant sans genre — plus de proposition à attraper au vol avant '
        'qu\'elle ne disparaisse',
    'Et le medley part tout seul à l\'ouverture : entendre l\'artiste est ce '
        'qui aide le plus à le ranger, et le demander à chaque fois faisait un '
        'tap de trop sur une série entière. En enchaînant, il passe à '
        'l\'artiste suivant sans un instant de silence',
  ]),
  ReleaseNote('2.85.0', [
    'Le medley enchaîne enfin ses extraits. Les fondus ne s\'entendaient pas : '
        'ils ne laissaient qu\'un blanc entre chaque titre. Gullify tient '
        'maintenant deux lecteurs, et le titre suivant se charge et démarre '
        'pendant que le précédent joue encore — l\'un monte pendant que '
        'l\'autre descend, sans jamais un instant de silence',
    'Et les extraits durent plus longtemps : vingt-six secondes au lieu de '
        'dix-huit, de quoi reconnaître un titre avant qu\'il ne passe',
  ]),
  ReleaseNote('2.84.0', [
    'La suggestion de genre ne dépend plus de MusicBrainz seul. Quand il ne '
        'dit rien de l\'artiste — ce qui arrivait presque à tout coup sur la '
        'musique d\'ici — Gullify demande à Deezer, qui compte le genre de '
        'chacun de ses albums, puis à Apple Music. Le dialogue dit de quel '
        'catalogue vient la suggestion',
    'Et il ne suggère plus n\'importe quoi : « Anonyme Introuvable XYZ » '
        'ramenait le groupe « XYZ », que MusicBrainz notait pourtant 100. Un '
        'nom court avalé par un nom long n\'est plus le même artiste',
    'Le medley donne toujours cinq extraits. Un artiste d\'un seul album n\'en '
        'avait qu\'un, qui tournait en rond : Gullify va maintenant chercher '
        'plusieurs titres du même disque, étalés du début à la fin',
    'Le choix du genre tient dans l\'écran. Les tuiles, plus petites, sont les '
        'seules à défiler : la suggestion et le medley restent en tête, le '
        'champ « Autre genre » et les boutons sous la main — plus rien n\'est '
        'poussé hors de l\'écran',
  ]),
  ReleaseNote('2.83.0', [
    'On peut enfin ajouter des genres. « Gérer les genres » (Paramètres) a un '
        'bouton « Ajouter » : le genre créé rejoint la liste proposée au '
        'moment de ranger un artiste, et se choisit d\'un tap comme les 21 '
        'autres — plus besoin de le retaper à chaque fois pour ce que la '
        'liste ne couvre pas',
    'Un genre ajouté reste dans la liste même si personne ne le porte encore. '
        'Il apparaît alors avec « Aucun artiste », et se renomme ou se '
        'supprime comme les autres',
  ]),
  ReleaseNote('2.82.0', [
    'Le medley s\'entend enfin. Il avait tout l\'air de tourner — le titre '
        'défilait, les barres bougeaient — mais pas une note n\'en sortait : '
        'Gullify attendait la fin du morceau avant de monter le son, et un '
        'extrait ne finit jamais. Le fondu d\'entrée restait donc à zéro, et '
        'l\'extrait suivant n\'arrivait pas davantage. Les extraits '
        's\'enchaînent maintenant en fondu, d\'un album à l\'autre, comme '
        'promis',
  ]),
  ReleaseNote('2.81.0', [
    'Ranger la bibliothèque se fait maintenant par séries : une fois le genre '
        'd\'un artiste enregistré, Gullify propose d\'enchaîner sur le suivant '
        'qui n\'en a pas. Un tap sur « Ranger » rouvre le choix sur place, '
        'avec sa suggestion et son medley — sans repasser par la '
        'bibliothèque à chaque fois',
    'Le dialogue dit désormais de quel artiste il s\'agit, et quand il ne '
        'reste plus personne à ranger, il le dit aussi',
  ]),
  ReleaseNote('2.80.0', [
    'Choisir le genre d\'un artiste commence par une suggestion : Gullify '
        'demande à MusicBrainz ce qu\'on sait de lui, la ramène à la liste des '
        '21 genres et la propose d\'un tap, en montrant les étiquettes qui '
        'l\'ont dictée. Elle ne décide rien — le choix reste entier, et quand '
        'rien n\'est sûr elle le dit plutôt que de ranger de travers',
    'Le temps de se décider, un medley : quelques extraits pris sur plusieurs '
        'albums de l\'artiste, enchaînés en fondu, en boucle. Il s\'arrête '
        'tout seul en refermant le dialogue, et laisse la lecture en cours '
        'reprendre sa place',
  ]),
  ReleaseNote('2.79.0', [
    'Une idée confiée à Claude prévient quand elle est faite : la cloche de '
        'l\'accueil s\'allume, la notification rappelle l\'idée et la version '
        'qui la livre, et un tap ouvre le carnet d\'idées. Si Claude a préféré '
        'ne pas s\'y risquer, il le dit là aussi plutôt que de laisser l\'idée '
        'traîner sans nouvelle',
    'Les notifications se lisent enfin : cartes de verre, icône et couleur '
        'selon ce qu\'elles annoncent, âge en clair (« il y a 5 min »), et le '
        'compteur de la cloche se met à jour tout seul pendant que l\'app est '
        'ouverte',
  ]),
  ReleaseNote('2.78.0', [
    'Changer le genre d\'un artiste ne finit plus sur un message d\'erreur : '
        'le dialogue se refermait avant que le serveur ait répondu, et '
        'Gullify perdait le fil de ce qu\'il était en train d\'enregistrer. '
        'Le genre est bien enregistré et les listes se rafraîchissent, même '
        'quand le serveur prend son temps',
  ]),
  ReleaseNote('2.77.0', [
    'La musique repart : plus aucune chanson ne démarrait et le lecteur '
        'répondait toujours la même erreur, à cause de l\'égaliseur — il '
        'demandait ses réglages au lecteur avant que celui-ci n\'ait ouvert '
        'sa sortie audio, et l\'échec bloquait tout le reste',
    'L\'égaliseur ne vit plus à l\'intérieur du lecteur : Gullify le branche '
        'lui-même sur le son en cours, une fois la lecture partie. S\'il est '
        'refusé par le téléphone, il le dit — la musique, elle, continue',
    'Sa page marche de nouveau : les bandes de l\'appareil, les presets '
        '(Rock, Jazz, Basses +…) et les réglages retrouvés au lancement. '
        'Avant la première chanson, elle invite simplement à en lancer une, '
        'le temps qu\'Android ouvre la sortie audio',
  ]),
  ReleaseNote('2.76.0', [
    'La bibliothèque se range enfin dans une liste courte de 21 genres '
        'principaux — Chanson québécoise/francophone, Traditionnel québécois, '
        'Acadien, Folk, Country, Pop, Rock, Alternatif / Indie, Punk, Métal, '
        'Hip-hop / Rap, R&B / Soul, Reggae, Jazz, Blues, Électronique, '
        'Classique, Musique du monde, Gospel / Spirituel, Trames sonores et '
        'Musique pour enfants — sans sous-genres',
    'Les 90 étiquettes qui traînaient dans la bibliothèque (« Melodic Death '
        'Metal », « Punk Rock », « Music », « Special Purpose Artist »…) ont '
        'été ramenées à ces genres ; celles qui ne disent rien de la musique '
        'ont été effacées pour laisser la détection refaire le travail',
    'La détection de genre ne retient plus la première étiquette venue : elle '
        'pèse toutes celles de MusicBrainz et garde celle qui range vraiment, '
        'en laissant passer devant les genres d\'ici (« néo-trad » ne se dit '
        'pas par hasard) sans pour autant transformer un groupe punk '
        'québécois en chanson',
    'Elle sait aussi retrouver les artistes dont le nom traîne un préfixe '
        '(« (50 First Dates) Bob Marley »), vérifie que l\'artiste trouvé est '
        'bien le bon, et réessaye quand MusicBrainz refuse une requête au '
        'passage',
    'Le genre d\'un artiste se choisit maintenant d\'un tap dans la liste, au '
        'lieu de se retaper à la main — avec un champ libre pour les cas à '
        'part et un bouton pour le retirer',
  ]),
  ReleaseNote('2.75.0', [
    'La bibliothèque a un nouvel onglet « Genres » : tous les genres en '
        'grille, chacun avec une mosaïque de quatre pochettes, son nombre '
        'd\'artistes et d\'albums, le filtre instantané et la barre A-Z '
        'comme pour les artistes et les albums',
    'Un genre s\'ouvre maintenant sur sa propre page : lecture aléatoire du '
        'genre en un geste, puis tous ses albums en grille et tous ses '
        'artistes en liste',
    'Le bouton « Gérer » (renommer, supprimer un genre) est à portée de main '
        'depuis le nouvel onglet',
  ]),
  ReleaseNote('2.74.0', [
    'Nouvel écran « Infos du serveur » (Paramètres → Compte) : l\'espace '
        'disque restant s\'affiche en gros, avec une jauge qui passe à '
        'l\'orange puis au rouge quand le disque se remplit',
    'On y voit aussi ce qui occupe la place — le poids de la musique et celui '
        'des données (cache, journaux) — ainsi que la taille de la '
        'bibliothèque : titres, albums, artistes, genres, durée cumulée, '
        'taille de la base et date du dernier scan',
    'Et de quoi savoir sur quoi tourne le serveur : système, serveur web, '
        'version de PHP, processeurs, charge, mémoire libre, temps de marche '
        'et heure du serveur',
    'La mesure du poids des dossiers est mise en cache côté serveur : la page '
        's\'ouvre vite même avec des dizaines de milliers de fichiers',
  ]),
  ReleaseNote('2.73.0', [
    'Parties à plusieurs : les invités peuvent enfin écrire leur prénom. Leur '
        'page se rafraîchissait toutes les secondes en refaisant la carte à '
        'neuf — le champ était détruit et recréé, si bien que le clavier se '
        'refermait dès qu\'on touchait la case',
    'La page ne se reconstruit plus que lorsqu\'il se passe vraiment quelque '
        'chose : l\'arrivée des autres joueurs et le compteur du salon se '
        'mettent à jour sur place, sans rien effacer. Et si une '
        'reconstruction s\'impose, la saisie en cours garde son curseur',
  ]),
  ReleaseNote('2.72.0', [
    'Le Défricheur juge maintenant des CHANSONS, pas des albums entiers : '
        'chaque carte est un titre que tu n\'as jamais joué, avec sa pochette, '
        'son album et son année — et toujours trente secondes pour te '
        'décider',
    'Ce que tu gardes rejoint la playlist « Défricheur » titre par titre : '
        'plus d\'album complet ajouté pour une seule chanson qui t\'a plu',
    'Le vivier s\'ouvre du même coup : un album déjà entamé garde ses titres '
        'jamais écoutés à défricher, alors qu\'il disparaissait entièrement '
        'avant. Les extraits trop courts (jingles, interludes) sont écartés',
    'La mémoire du jeu repart à zéro — elle retenait des albums, elle retient '
        'désormais des titres',
  ]),
  ReleaseNote('2.71.0', [
    'La « bande vide » en bas de l\'écran, revenue malgré le correctif de la '
        '2.65.0 : l\'app ne se contente plus de demander la fermeture du '
        'clavier — quand la place reste réservée sans clavier à l\'écran, elle '
        'la reprend d\'elle-même. Le contenu retrouve aussitôt toute la '
        'hauteur',
    'Un champ de saisie resté sélectionné dans un onglet qu\'on a quitté (ou '
        'sur un écran recouvert) ne réserve plus la place de son clavier : '
        'l\'app fait désormais la différence entre un champ à l\'écran et un '
        'champ qui n\'y est plus',
  ]),
  ReleaseNote('2.70.0', [
    'Nouveau jeu, « Défricheur » : l\'app vous sert trente secondes d\'un '
        'album de votre bibliothèque dont vous n\'avez jamais écouté le '
        'moindre titre. Glissez la carte à droite pour garder, à gauche pour '
        'passer (les deux boutons font la même chose)',
    'Tout album gardé rejoint la playlist « Défricheur », en entier — elle se '
        'remplit tournée après tournée, et c\'est elle qu\'on écoute ensuite '
        'pour de bon',
    'Un album déjà jugé ne revient plus, même s\'il n\'a toujours pas été '
        'écouté. Quand il n\'y a plus rien à défricher, un bouton permet de '
        'tout remettre à zéro',
    'Dix albums par tournée, et le vivier choisi dans l\'onglet « Jeux » '
        's\'applique aussi (un genre, une playlist, les favoris)',
  ]),
  ReleaseNote('2.69.0', [
    'Les jeux ne piochent plus forcément dans toute la bibliothèque : on '
        'choisit désormais le vivier depuis l\'onglet « Jeux » — tout, un ou '
        'plusieurs genres, une ou plusieurs playlists, ou les favoris',
    'Le réglage vaut pour les quatre jeux et se garde d\'une partie à '
        'l\'autre. En cours de partie, le bouton en haut de l\'écran permet '
        'd\'en changer : la partie repart aussitôt sur la nouvelle matière',
    'Les parties à plusieurs suivent le même réglage : les manches sont '
        'tirées du vivier choisi par l\'hôte au moment de créer le salon',
    'Quand le vivier retenu ne suffit pas à un jeu, l\'écran le dit '
        'clairement au lieu de laisser croire que la bibliothèque est vide',
  ]),
  ReleaseNote('2.68.0', [
    'On peut se parler pendant une partie à plusieurs : une barre « talkie-'
        'walkie » apparaît en bas de l\'écran. Maintenez le bouton, parlez, '
        'relâchez — votre message part et les autres joueurs l\'entendent '
        'aussitôt, où qu\'ils soient',
    'Les invités ont le même bouton dans leur navigateur : aucun compte ni '
        'installation, juste l\'autorisation du micro demandée au premier '
        'appui. Chacun peut couper les voix de son côté avec l\'icône '
        'haut-parleur',
    'L\'extrait de la manche se met tout seul en sourdine pendant qu\'on parle '
        'ou qu\'on écoute quelqu\'un : la voix passe devant la musique. Les '
        'messages s\'enchaînent dans l\'ordre où ils ont été dits',
    'Un message dure quinze secondes au plus, n\'est écoutable qu\'une minute '
        'et demie, et disparaît du serveur avec la partie — rien n\'est '
        'conservé après le salon',
  ]),
  ReleaseNote('2.67.0', [
    'Les quatre jeux se jouent maintenant à plusieurs. Depuis l\'onglet '
        '« Jeux », créez un salon : Gullify génère un code court et un lien '
        '(gullify.app/j/XXXX) que vous envoyez par SMS. Vos invités l\'ouvrent '
        'dans leur navigateur, donnent leur prénom et jouent — sans compte, '
        'sans rien installer',
    'Deux façons d\'écouter, au choix à la création : « ensemble » (les '
        'extraits ne sortent que de votre appareil, les invités ne font que '
        'répondre) ou « chacun sur son appareil », pour jouer à distance — '
        'chaque invité reçoit alors l\'extrait dans son navigateur',
    'Le serveur mène la partie : c\'est lui qui tire les manches, tient le '
        'chrono et compte les points, identiquement pour tout le monde. '
        'Personne ne reçoit la bonne réponse avant la révélation, et les '
        'points du blind test, de la pochette mystère et du duel récompensent '
        'la rapidité',
    'Chrono à plusieurs : chacun sa frise et ses trois vies, chacun son tour, '
        'et la partie s\'arrête dès qu\'un joueur place sa dixième carte',
    'Le lien meurt avec la partie : dès que vous la fermez il ne répond plus, '
        'et un salon oublié est supprimé au bout de six heures',
  ]),
  ReleaseNote('2.66.0', [
    'Nouvel onglet « Vidéos » dans la barre du bas : cherchez des clips, des '
        'concerts et des lives sur YouTube et regardez-les directement dans '
        'l\'app. Le serveur relaie le flux (les liens YouTube ne sont valables '
        'que depuis la machine qui les demande)',
    'Chaque vidéo peut être gardée sur le serveur : le téléchargement se fait '
        'en pleine qualité (jusqu\'en 1080p, image et son fusionnés) et la '
        'vidéo se relit ensuite depuis le serveur, sans repasser par YouTube. '
        'La progression du téléchargement s\'affiche dans la liste',
    'Lecteur vidéo plein écran : commandes qui s\'effacent, barre de '
        'progression, bascule en mode paysage et écran maintenu allumé. La '
        'musique en cours se met en pause à l\'ouverture d\'une vidéo',
  ]),
  ReleaseNote('2.65.0', [
    'Correction du bug de la « bande vide » en bas de l\'écran : l\'espace du '
        'clavier restait parfois réservé alors que le clavier avait disparu — '
        'plus rien ne s\'affichait dans cette zone, seule la barre du bas '
        'paraissait normale. L\'app referme maintenant le clavier quand on '
        'change d\'onglet ou d\'écran, et rattrape automatiquement l\'espace '
        'resté réservé sans clavier',
    'Recherche et filtres de la bibliothèque : faire défiler la liste referme '
        'le clavier, qui masquait la moitié des résultats',
  ]),
  ReleaseNote('2.64.0', [
    'Compilations (Various Artists) : le lecteur affiche enfin l\'interprète '
        'de la chanson en cours — dans le mini-lecteur, l\'écran de lecture, '
        'la notification et Android Auto — au lieu de « Various Artists ». '
        'Vaut aussi pour les titres joués depuis les favoris, une playlist, '
        'la recherche, les populaires ou la lecture aléatoire',
    'Recherche : les titres de compilations se trouvent maintenant par le '
        'nom de leur interprète',
    'Page album : les rangées de titres sont plus compactes (l\'artiste '
        'n\'est plus répété sous chaque piste, l\'entête le donne déjà)',
  ]),
  ReleaseNote('2.63.0', [
    'Nouvel onglet « Jeux » dans la barre du bas : quatre jeux musicaux qui '
        'se jouent entièrement avec votre propre bibliothèque. Les règles et '
        'le but s\'affichent à la première ouverture de chaque jeu, puis ne '
        'reviennent plus (le bouton « ? » en haut les rappelle à tout moment). '
        'Chaque jeu garde votre meilleur score',
    '« Chrono » : le principe de Hitster, en solo. Un extrait mystère est '
        'joué — aucun titre, aucune pochette — et il faut le glisser au bon '
        'endroit de votre frise chronologique. Bien placé, il rejoint la '
        'frise ; mal placé, vous perdez une vie sur trois',
    '« Blind test » : dix extraits, quatre réponses, quinze secondes par '
        'manche. Plus vous répondez vite, plus vous marquez',
    '« Pochette mystère » : une pochette très floue se précise seconde après '
        'seconde, à vous de reconnaître l\'album le plus tôt possible',
    '« Duel d\'années » : deux albums s\'affrontent, désignez le plus ancien '
        'et enchaînez la plus longue série possible',
    'Les extraits des jeux sont joués à part, sans notification ni '
        'mini-lecteur, pour ne jamais dévoiler la réponse — et la lecture en '
        'cours se met en pause quand une partie commence',
  ]),
  ReleaseNote('2.62.0', [
    'Les paroles reviennent : depuis quelques temps, plus aucune chanson ne '
        'trouvait ses paroles. En cause, une panne du service LRClib.net '
        '(utilisé jusque-là) qui ne répondait plus, et la source de secours '
        'Musixmatch était elle aussi hors service. Gullify va désormais aussi '
        'chercher les paroles sur YouTube Music quand LRClib ne répond pas — '
        'souvent avec la synchronisation ligne par ligne en prime. Aucune '
        'action de votre part : les paroles réapparaissent automatiquement',
  ]),
  ReleaseNote('2.61.0', [
    'Android Auto : les pochettes d\'album qui s\'affichaient toutes petites, '
        'entourées de bandes noires, remplissent maintenant correctement leur '
        'tuile. En cause : beaucoup de jaquettes récupérées sur le web sont des '
        'vignettes non carrées (format 16:9). L\'app les recadrait déjà en carré '
        'à l\'écran, mais Android Auto affichait l\'image brute. Le serveur '
        'fournit désormais une version carrée recadrée (centrée) pour Android '
        'Auto et la notification système, sans changer l\'affichage dans l\'app',
  ]),
  ReleaseNote('2.60.0', [
    'La musique ne cale plus toute seule quand l\'écran est éteint : Gullify '
        'maintient désormais actifs le Wi-Fi et le processeur pendant la '
        'lecture (comme le font Spotify ou YouTube Music). Sans cela, la radio '
        'Wi-Fi se mettait en veille écran éteint et le flux se figeait en '
        '« mise en tampon » au bout de quelques minutes, pour ne repartir '
        'qu\'au réveil du téléphone. Ces protections ne sont tenues que pendant '
        'la lecture et relâchées dès la pause pour préserver la batterie',
  ]),
  ReleaseNote('2.59.0', [
    'Diagnostic de lecture enrichi : un en-tête « État actuel » montre en '
        'direct ce que fait le lecteur (lecture ou pause, piste, position et '
        'tampon) — le journal, lui, ne notait que les changements. L\'app note '
        'aussi désormais un « démarrage de l\'app », signe qu\'Android l\'a '
        'tuée puis relancée en veille (la cause n°1 des arrêts écran éteint), '
        'affiche le titre de la piste sur chaque pause / reprise, et n\'inonde '
        'plus le journal des passages « inactif / masqué » sans intérêt',
  ]),
  ReleaseNote('2.58.0', [
    'Nouveau « Diagnostic de lecture » dans Paramètres → Développement : un '
        'journal consultable directement dans l\'app qui note tout ce qui '
        'touche la lecture — pauses, coupures de flux, interruptions audio, '
        'mises en tampon réseau et passages en veille. Quand la musique '
        's\'arrête toute seule écran éteint, ouvre cet écran, copie les '
        'dernières lignes et envoie-les : on pourra enfin voir ce qui s\'est '
        'passé juste avant',
  ]),
  ReleaseNote('2.57.0', [
    'Android Auto : quand la voiture perd le signal et affiche « Aucun '
        'élément », l\'app réessaie maintenant toute seule en arrière-plan et '
        'recharge la catégorie dès que le réseau revient — plus besoin de '
        'ressortir et rentrer dans le menu',
  ]),
  ReleaseNote('2.56.0', [
    'Apparence : quatre nouvelles couleurs d\'accent à choisir dans les '
        'Paramètres — Turquoise, Fuchsia, Rubis et Graphite — en plus des '
        'teintes existantes, et les pastilles sont réordonnées en un dégradé '
        'plus naturel',
  ]),
  ReleaseNote('2.55.0', [
    'Pré-écoute YouTube Music : l\'écran ne s\'éteint plus pendant qu\'un '
        'extrait joue, donc la lecture ne se coupe plus quand le téléphone '
        'tombait en veille — l\'appareil se remet en veille normalement dès '
        'que tu mets en pause ou que tu arrêtes la pré-écoute',
  ]),
  ReleaseNote('2.54.0', [
    'Recherche YouTube Music : tu peux maintenant écouter un extrait d\'un '
        'titre avant de le télécharger — touche la pochette (ou la ligne) '
        'pour lancer la pré-écoute, une barre de progression apparaît et le '
        'bouton de téléchargement reste à droite',
  ]),
  ReleaseNote('2.53.0', [
    'Recherche YouTube Music : quand tu touches un artiste, l\'app affiche '
        'maintenant sa vraie discographie (ses propres albums) au lieu d\'une '
        'simple recherche d\'albums par nom qui mélangeait d\'autres artistes',
    'Android Auto : plusieurs jaquettes d\'album floues ou manquantes ont été '
        'récupérées en haute définition (1000×1000) côté serveur',
  ]),
  ReleaseNote('2.52.0', [
    'Recherche YouTube Music : les artistes apparaissent maintenant dans les '
        'résultats, en plus des titres et des albums. Touche un artiste pour '
        'voir sa discographie et télécharger ses albums',
  ]),
  ReleaseNote('2.51.0', [
    'Recherche : un bouton « Charger plus » apparaît maintenant aussi bien '
        'dans ta bibliothèque que sur YouTube Music quand il reste des '
        'résultats à afficher',
    'Recherche : en mode « Tout », les résultats sont désormais séparés en '
        'sections « Artistes », « Albums » et « Titres » pour t\'y retrouver '
        'plus facilement',
  ]),
  ReleaseNote('2.50.0', [
    'Ajouter de la musique : tu peux maintenant coller un lien YouTube '
        '(vidéo, album ou playlist) directement dans la recherche pour le '
        'télécharger — pratique quand le bon groupe n\'apparaît pas dans les '
        'résultats',
    'Recherche d\'albums : un bouton « Charger plus » affiche davantage de '
        'résultats au lieu de se limiter aux 10 premiers',
  ]),
  ReleaseNote('2.49.0', [
    'Accueil : nouvelle carte « À découvrir » qui te propose un artiste que '
        'tu n\'as pas encore, choisi parmi les artistes similaires suggérés '
        'par YouTube Music à partir d\'un artiste de ta bibliothèque — avec '
        'le « parce que tu as … dans ta bibliothèque ». Touche la carte pour '
        'l\'explorer, ou le bouton pour une autre suggestion',
  ]),
  ReleaseNote('2.48.0', [
    'Notification de lecture et Android Auto : le bouton stop (carré) en bas '
        'à droite est remplacé par un cœur pour ajouter ou retirer la piste '
        'de tes favoris d\'un seul geste ; l\'icône se remplit quand le titre '
        'est en favori',
  ]),
  ReleaseNote('2.47.0', [
    'Android Auto : les pochettes d\'albums et les images d\'artiste '
        's\'affichent sur les listes d\'albums et d\'artistes ; les longues '
        'listes de pistes (album, playlist, favoris, populaires) restent '
        'légères, sans recharger une pochette par titre',
  ]),
  ReleaseNote('2.46.0', [
    'Paramètres → Bibliothèque : « Gérer les genres » (renommer/supprimer) et '
        '« Scanner la bibliothèque » sont désormais accessibles depuis les '
        'réglages',
    'Scan : lance un scan complet ou rapide du serveur pour détecter les '
        'nouveaux titres, et une détection automatique des genres manquants, '
        'avec suivi de l\'avancement',
  ]),
  ReleaseNote('2.45.0', [
    'Découverte : dans Recherche, une section « Autres utilisateurs » '
        'permet d\'explorer et d\'écouter les bibliothèques des autres '
        'comptes du serveur',
    'Photo de profil : dans Paramètres → Compte, choisis (ou supprime) ta '
        'photo ; elle s\'affiche dans la découverte',
  ]),
  ReleaseNote('2.44.0', [
    'Compilations (Various Artists) : chaque piste affiche « Interprète — '
        'Titre » (lu depuis les tags), au lieu du seul titre',
  ]),
  ReleaseNote('2.43.0', [
    'Correctif : les statistiques comptent TES écoutes (les écoutes d\'un '
        'autre utilisateur sur ta bibliothèque ne s\'y ajoutent plus)',
    'Correctif : logo de connexion propre (mascotte détourée sans trous)',
    'Correctif : télécharger une compilation n\'inonde plus les Nouveautés '
        'de vieux albums (dates réelles préservées)',
  ]),
  ReleaseNote('2.42.0', [
    'Idées : bouton crayon pour modifier le texte d\'une idée existante',
  ]),
  ReleaseNote('2.41.0', [
    'Idées : bouton « Confier à Claude » — Claude réalise l\'idée sur le '
        'serveur et la coche une fois faite (à activer côté serveur)',
  ]),
  ReleaseNote('2.40.0', [
    'Android Auto : menu calqué sur l\'app mobile — Accueil (Aléatoire, '
        'Découverte, Nouveautés, Populaires, Derniers joués), Bibliothèque '
        '(Artistes, Albums, Favoris, Playlists, Genres), Radios, Favoris',
    'Correctif : la réinitialisation des statistiques rafraîchit bien les '
        'chiffres à l\'écran',
    'Mascotte Gullify sur les écrans de connexion',
  ]),
  ReleaseNote('2.39.0', [
    'Statistiques : graphiques repensés (barres en dégradé sur piste douce, '
        'plus lisibles et cohérents avec le style)',
  ]),
  ReleaseNote('2.38.0', [
    'Statistiques : les « Top titres » reflètent enfin tes écoutes réelles '
        '(fini les titres jamais joués en tête)',
    'Bouton de réinitialisation des statistiques',
  ]),
  ReleaseNote('2.37.0', [
    'Android Auto : bouton de recherche (vocal + clavier) avec résultats',
    'Android Auto : menu réordonné + Playlists, et « Tout lire / aléatoire » '
        'sur Nouveautés et sur toute la bibliothèque',
  ]),
  ReleaseNote('2.36.0', [
    'Icône d\'app : mascotte encore agrandie pour bien couvrir la tuile '
        '(headroom réduit)',
  ]),
  ReleaseNote('2.34.0', [
    'Android Auto : initialisation blindée (le menu ne peut plus rester '
        'vide au démarrage voiture) + journal de diagnostic dans l\'app '
        '(Paramètres → Diagnostic Android Auto)',
  ]),
  ReleaseNote('2.33.0', [
    'Android Auto : si la recherche vocale ne trouve rien en local, repli '
        'YouTube — télécharge puis joue',
    'Le genre s\'affiche sur la page de l\'artiste',
  ]),
  ReleaseNote('2.32.0', [
    'Correctif : les menus (feuilles) s\'affichent au-dessus du dock et du '
        'mini-lecteur, plus derrière',
    'Messages (SnackBars) flottants au-dessus de la barre',
  ]),
  ReleaseNote('2.31.0', [
    'Accueil : bouton « Aléatoire » (toute la bibliothèque)',
    'Accueil : bouton « Découverte » (titres jamais joués)',
  ]),
  ReleaseNote('2.30.0', [
    'Attribution du genre avec autocomplétion sur tous les genres',
    'Écran de gestion des genres : renommer ou supprimer (Bibliothèque → '
        'Artistes → Gérer)',
  ]),
  ReleaseNote('2.29.0', [
    'Carnet d\'idées directement dans l\'app (Paramètres → Mes idées)',
    'Synchronisé côté serveur : notées sur mobile, lues par Claude',
  ]),
  ReleaseNote('2.28.0', [
    'Historique des versions dans les Paramètres',
    'Carnet d\'idées de développement (IDEAS.md)',
  ]),
  ReleaseNote('2.27.0', [
    'Onglet Radio : recherche par nom et filtre par genre',
  ]),
  ReleaseNote('2.26.0', [
    'Artistes similaires via YouTube Music sur la page artiste',
  ]),
  ReleaseNote('2.25.0', [
    'Définir le genre d\'un artiste (avec suggestions)',
    'Filtre par genre dans la bibliothèque',
  ]),
  ReleaseNote('2.24.0', [
    'Suppression définitive d\'une piste, d\'un album ou d\'un artiste',
  ]),
  ReleaseNote('2.23.0', [
    'Gestion des web radios : ajout, édition, suppression',
    'Icône de radio par URL ou fichier local; sélection multiple',
  ]),
  ReleaseNote('2.22.0', [
    'Correctif : le téléchargement d\'un album YouTube ne fait plus tout '
        'disparaître',
    'Recherche filtrable par source (bibliothèque / YouTube) et par type',
  ]),
  ReleaseNote('2.21.0', [
    'Listes de titres plus aérées et uniformes; menu par appui long partout',
    'Barre de navigation présente en permanence',
    'Correctif : la bibliothèque affiche enfin tous les albums',
  ]),
  ReleaseNote('2.20.0', [
    'En-têtes artiste et album fondus dans le décor',
    'Listes de titres avec séparateurs et surlignage de la piste en cours',
  ]),
  ReleaseNote('2.19.0', [
    'Nouvelle navigation : dock avec orbe d\'accueil central',
    'Favoris devient un onglet',
  ]),
  ReleaseNote('2.18.0', [
    'Thèmes : une structure de verre + choix de couleur d\'accent et de '
        'base claire/sombre',
  ]),
  ReleaseNote('2.15.0', [
    'Police du design (Hanken Grotesk) et mascotte Gullify',
  ]),
  ReleaseNote('2.14.0', [
    'Retour aux 4 onglets, installeur de mise à jour natif',
    'Correctif du lecteur en plein écran sur les pages de détail',
  ]),
];
