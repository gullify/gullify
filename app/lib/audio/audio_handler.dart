import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../api/bandcamp_repository.dart';
import '../api/library_repository.dart';
import '../api/livres_repository.dart';
import '../api/playlist_repository.dart';
import '../api/podcasts_repository.dart';
import '../api/pour_toi_repository.dart';
import '../api/radio_repository.dart';
import '../api/yt_downloads_repository.dart';
import '../models/song.dart';
import '../state/collection_play.dart';
import 'equalizer.dart';
import 'fade.dart';
import 'autoplay.dart';
import 'local_mode.dart';
import 'menu_cache.dart';
import 'prefetch.dart';
import 'resume_store.dart';
import 'tuned_player.dart';

export 'equalizer.dart' show equalizerSupported;

Future<GullifyAudioHandler> initAudioHandler() {
  return AudioService.init(
    builder: GullifyAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'app.gullify.audio',
      androidNotificationChannelName: 'Lecture Gullify',
      // Icône monochrome dédiée : le mipmap adaptatif du launcher (défaut)
      // est refusé silencieusement comme petite icône par plusieurs
      // appareils → aucune notification média, app gelée en veille.
      androidNotificationIcon: 'drawable/ic_notification',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      // Ce que la voiture a besoin de savoir avant d'afficher quoi que ce
      // soit. Sans la première clé, toutes les indications de présentation
      // (grille, liste, titres de section) sont ignorées en silence : l'arbre
      // repart alors en liste grise uniforme, ce qu'il était jusqu'ici.
      androidBrowsableRootExtras: {
        AndroidContentStyle.supportedKey: true,
        AndroidContentStyle.browsableHintKey:
            AndroidContentStyle.listItemHintValue,
        AndroidContentStyle.playableHintKey:
            AndroidContentStyle.listItemHintValue,
        // Le champ de recherche de l'autoradio. search() y répond depuis
        // longtemps ; faute de cette déclaration, le bouton n'apparaissait
        // jamais et tout ce travail restait hors d'atteinte.
        'android.media.browse.SEARCH_SUPPORTED': true,
      },
    ),
  );
}

/// L'ordre aléatoire tel qu'il est, repris d'un lecteur par l'autre au moment
/// du fondu enchaîné (idée #76). just_audio retire les titres au sort dès qu'on
/// lui pose une file : le lecteur qui prend l'antenne se retrouverait avec un
/// ordre tout neuf, et rejouerait des titres déjà entendus. Ici le premier tirage
/// est déjà fait — les suivants (bouton aléatoire) retombent sur le tirage
/// normal.
class _KeptShuffleOrder extends DefaultShuffleOrder {
  _KeptShuffleOrder(this._kept);

  final List<int> _kept;
  bool _restored = false;

  @override
  void insert(int index, int count) {
    if (!_restored && index == 0 && indices.isEmpty && count == _kept.length) {
      _restored = true;
      indices.addAll(_kept);
      return;
    }
    super.insert(index, count);
  }
}

/// Marque, dans les extras d'une fiche du lecteur principal, la pré-écoute
/// d'un titre YouTube (idée #59) : c'est à ça que la recherche reconnaît « son »
/// titre dans ce que joue le lecteur principal.
const kPreviewVideoId = 'previewVideoId';

/// Marque, dans les extras d'une fiche, un titre venu de « Découvrir sur
/// Bandcamp » (idée #111) : `bc:<id du titre>`.
const kBandcampTrack = 'bandcampTrack';

/// Dans les extras d'un titre YouTube ou Bandcamp : son album tel que la
/// source le nomme (le téléchargement du lecteur le range là ; sinon
/// « Singles »). La fiche, elle, peut afficher autre chose (« Pré-écoute… »).
const kSourceAlbum = 'sourceAlbum';

/// Dans les extras d'un titre d'ailleurs ajouté par la lecture automatique :
/// pourquoi il est là (« Proche de …, hors de ta bibliothèque »).
const kAilleursRaison = 'ailleursRaison';

/// L'identité d'un titre d'ailleurs dans la file : `yt:<id>` ou `bc:<id>`,
/// `null` pour tout le reste (bibliothèque, radio, podcast).
String? ailleursKeyOf(Map<String, dynamic>? extras) {
  final yt = extras?[kPreviewVideoId];
  // La pré-écoute d'un titre Bandcamp de la recherche porte déjà « bc:… ».
  if (yt is String && yt.isNotEmpty) return yt.startsWith('bc:') ? yt : 'yt:$yt';
  final bc = extras?[kBandcampTrack];
  if (bc is String && bc.isNotEmpty) return bc;
  return null;
}

/// Marque, dans les extras d'une fiche, un épisode de podcast (idée #112) :
/// son `guid` dans le flux. C'est à ça que la liste des épisodes reconnaît
/// celui qui joue, et que l'app sait quoi retenir comme position d'écoute.
const kPodcastEpisode = 'podcastEpisode';

/// L'adresse du flux dont vient l'épisode qui joue (idée #112).
const kPodcastFeed = 'podcastFeed';

/// Marque une piste de livre audio (serveur 1.26.0) : l'id du livre. Une
/// fiche qui la porte joue en « mode livre » : vitesse du livre, reculer de
/// 15 s / avancer de 30 s, pas de fondu ni de croisement, pas de suite.
const kLivre = 'livreId';

/// Le rang de la piste dans le livre.
const kLivrePiste = 'livrePiste';

/// Reculer / avancer dans un livre (notification, voiture, lecteur).
const kLivreRecul = Duration(seconds: 15);
const kLivreAvance = Duration(seconds: 30);

/// Media IDs used for the Android Auto / media browser tree.
/// Un album du dossier local, tel qu'Android Auto le parcourt (idée #115).
///
/// Le lecteur ne connaît pas la bibliothèque locale — elle vit dans `state/`,
/// avec le reste de l'app. Le binder lui en pose une copie plate : de quoi
/// dresser des listes et jouer, rien de plus.
@immutable
class LocalBrowseAlbum {
  const LocalBrowseAlbum({
    required this.id,
    required this.name,
    required this.songs,
    this.artist,
    this.artworkPath,
  });

  final int id;
  final String name;
  final String? artist;

  /// La pochette extraite du fichier, sur le disque du téléphone.
  final String? artworkPath;
  final List<Song> songs;
}

/// Un artiste du dossier local, ses albums et tous ses titres.
@immutable
class LocalBrowseArtist {
  const LocalBrowseArtist({
    required this.id,
    required this.name,
    required this.albums,
    required this.songs,
    this.artworkPath,
  });

  final int id;
  final String name;
  final String? artworkPath;
  final List<LocalBrowseAlbum> albums;
  final List<Song> songs;
}

class BrowseIds {
  static const root = AudioService.browsableRootId;

  /// La racine « reprise » (minuscules, imposée par Android) : Android Auto la
  /// demande à part, et attend un seul élément jouable — le titre qu'on
  /// écoutait en dernier (idée #103).
  static const resumeRoot = AudioService.recentRootId;

  /// Cet élément-là. Le toucher reprend la file où on l'avait laissée.
  static const resume = 'RESUME';

  static const home = 'HOME';
  static const library = 'LIBRARY';
  static const albums = 'ALBUMS';
  static const artists = 'ARTISTS';
  static const favorites = 'FAVORITES';
  static const recent = 'RECENT';
  static const popular = 'POPULAR';
  static const recentPlays = 'RECENTPLAYS';
  static const radios = 'RADIOS';
  static const playlists = 'PLAYLISTS';
  static const genres = 'GENRES';
  static const downloads = 'DOWNLOADS';

  /// « Bibliothèques de la maison » : un aléatoire par personne du serveur,
  /// et un pour toute la maison. Chaque élément se joue d'un tap.
  static const maison = 'MAISON';
  static const maisonShufflePrefix = 'MAISON_SHUFFLE_';

  /// [username] = `*` pour toute la maison (la sienne comprise).
  static String maisonShuffle(String username) =>
      '$maisonShufflePrefix$username';

  /// Le dossier local (idées #114, #115) : ses artistes, ses albums, ses
  /// titres. Des identifiants À PART de ceux du serveur — les deux mondes ont
  /// chacun leurs numéros d'album, et rien ne doit pouvoir se confondre.
  static const localArtists = 'LOCAL_ARTISTS';
  static const localAlbums = 'LOCAL_ALBUMS';
  static const localSongs = 'LOCAL_SONGS';

  /// « Découvrir sur Bandcamp » (idée #111) : genres, puis sous-genres, puis
  /// nouveautés / aléatoire / populaires.
  static const bandcamp = 'BANDCAMP';

  /// Les balados (idée #112), auxquels la voiture n'avait pas accès.
  static const podcasts = 'PODCASTS';

  /// Les livres audio (3.105.0), sous « Bibliothèque » ; un livre se joue
  /// d'un tap, où on l'avait laissé.
  static const livres = 'LIVRES';
  static const livrePrefix = 'LIVRE_';
  static String livre(int id) => '$livrePrefix$id';

  /// Une série, puis un épisode. L'adresse d'un flux et l'identifiant d'un
  /// épisode contiennent n'importe quoi — deux-points, barres obliques,
  /// esperluettes — et ces identifiants-ci voyagent dans un protocole qui les
  /// traite comme des mots. On les encode donc, plutôt que d'espérer.
  static String podcastShow(String feedUrl) => 'PODCAST_${encode(feedUrl)}';
  ///
  /// Le point sépare les deux : l'alphabet de base64url contient le tiret ET
  /// le tiret bas, donc découper à l'un d'eux tomberait un jour au milieu
  /// d'une adresse. Le point, lui, n'en fait pas partie.
  static String podcastEpisode(String feedUrl, String guid) =>
      'PODEP_${encode(feedUrl)}.${encode(guid)}';

  static String encode(String valeur) =>
      base64Url.encode(utf8.encode(valeur)).replaceAll('=', '');
  static String decode(String valeur) => utf8.decode(
        base64Url.decode(valeur.padRight((valeur.length + 3) ~/ 4 * 4, '=')),
      );

  /// Item « Réessayer » proposé quand une catégorie n'a pas pu se charger.
  static String retry(String parentId) => 'RETRY_$parentId';
  static String album(int id) => 'ALBUM_$id';
  static String artist(int id) => 'ARTIST_$id';
  static String playlist(int id) => 'PLAYLIST_$id';
  static String genre(String name) => 'GENRE_$name';
  static String radio(String id) => 'RADIO_$id';

  static String localAlbum(int id) => 'LOCAL_ALBUM_$id';
  static String localArtist(int id) => 'LOCAL_ARTIST_$id';

  /// Un genre Bandcamp : de quoi le lancer tout entier, et ses sous-genres.
  static String bcGenre(String genre) => 'BC_GENRE_$genre';

  /// Un sous-genre Bandcamp : ses trois façons de l'écouter.
  static String bcSubgenre(String genre, String subgenre) =>
      'BC_SUB_$genre/$subgenre';

  /// Une liste de lecture Bandcamp à lancer. [subgenre] vide = tout le genre.
  /// Les noms de tag Bandcamp n'ont ni « / » ni « _ » : le découpage est sûr.
  static String bcPlay(String genre, String subgenre, BcSlice slice) =>
      'BC_PLAY_$genre/$subgenre/${slice.param}';
}

class GullifyAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  GullifyAudioHandler() {
    // Marqueur de démarrage : si Android tue le process en veille (Doze /
    // optimisation batterie) puis le relance, le journal repart d'ici — c'est
    // LE signal d'un arrêt « écran éteint » causé par le système, pas par la
    // lecture elle-même.
    logPlayback('— démarrage de l\'app —');
    // Mode « dossier local » ou serveur ? La question se pose dès maintenant :
    // Android Auto peut demander la racine avant que le coffre n'ait rendu
    // quoi que ce soit (idée #115).
    unawaited(_resolveLocalMode());
    // Un titre qui vient de descendre dans le tampon d'avance (idée #90) est
    // aussitôt repris dans la file : c'est le fichier qui jouera, pas le flux.
    buffer.onCached = (_) => unawaited(_adoptBuffered());
    // Le réglage de normalisation (idée #108) change le volume du titre en
    // cours : on le suit pour que la bascule s'entende tout de suite, plutôt
    // que d'attendre le titre suivant.
    fade.addListener(() => _applyNormalization());
    // Une bande de l'égaliseur qui bouge change la compensation : le volume suit tout de suite.
    equalizer.addListener(() => _applyNormalization());
    _listen();
    _watchAudioSession();
  }

  /// Branche l'app sur le lecteur en cours. Tout ce qui suit l'écoute (fiche
  /// courante, notification, suivi d'écoute, égaliseur, journal) vient d'ici.
  ///
  /// Rejoué à chaque fondu enchaîné : le titre entrant joue sur l'autre lecteur
  /// (idée #76), et c'est LUI qui devient le lecteur courant dès que le
  /// croisement commence. Les abonnements du sortant sont coupés d'abord — sans
  /// quoi sa fin de piste et son propre enchaînement continueraient de piloter
  /// la fiche affichée.
  void _listen() {
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _subs.clear();
    _subs.add(_player.playbackEventStream.listen(
      _broadcastState,
      // Une erreur du lecteur (flux coupé en veille, source injoignable…) est
      // la cause typique d'un arrêt écran éteint : on la journalise.
      onError: (Object e, StackTrace _) =>
          logPlayback('ERREUR lecteur : $e'),
    ));
    // Changement d'état « joue / ne joue pas ». Capte AUSSI les pauses
    // spontanées (perte de focus audio, coupure système) qui ne passent pas
    // par notre pause() — exactement le symptôme à diagnostiquer en veille.
    _subs.add(_player.playerStateStream.listen((s) {
      if (s.playing == _lastLoggedPlaying) return;
      _lastLoggedPlaying = s.playing;
      // (Le verrou réseau qui garde la Wi-Fi et le CPU actifs écran éteint est
      // tenu par le lecteur lui-même — voir tuned_player.dart, où tous les
      // lecteurs de l'app le prennent désormais.)
      // Le titre courant permet de savoir quelle piste s'est arrêtée (utile
      // quand l'arrêt suit un changement de source ou une piste précise).
      final title = mediaItem.value?.title;
      final suffix = title != null ? ' : « $title »' : '';
      logPlayback(s.playing
          ? '▶ lecture$suffix'
          : '⏸ pause à ${_fmtPos(_player.position)}$suffix');
      // On s'arrête ici : c'est de là qu'Android Auto devra reprendre.
      if (!s.playing) _rememberPosition();
    }));
    // Transitions du cycle de lecture (mise en tampon = stall réseau, etc.).
    _subs.add(_player.processingStateStream.listen((s) {
      if (s != _lastLoggedProcessing) {
        _lastLoggedProcessing = s;
        logPlayback('état : ${_processingLabel(s)}');
      }
    }));
    // La session audio n'existe qu'une fois la lecture lancée (ExoPlayer la
    // génère en tâche de fond) : c'est le seul moment où l'égaliseur peut
    // s'accrocher. Une nouvelle session = un nouvel effet à recréer — dont
    // celle du lecteur qui prend l'antenne à chaque fondu enchaîné.
    if (equalizerSupported) {
      _subs.add(_player.androidAudioSessionIdStream.listen((id) {
        if (id == null) return;
        logPlayback('égaliseur : session audio $id');
        equalizer.attachSession(id);
      }));
    }
    _subs.add(_player.currentIndexStream.listen((index) {
      final q = queue.value;
      if (index == null || index < 0 || index >= q.length) return;
      // setAudioSources can emit the same index more than once.
      if (index == _queueIndex && identical(q, _trackedQueue)) return;
      _queueIndex = index;
      _trackedQueue = q;
      _appliquerVitesse(q[index]);
      // « Fin du titre » : si la mesure de la position n'a pas attrapé la fin
      // (flux sans durée), on coupe ici, avant que le suivant ne s'entende.
      if (_stopAfterTrack) _finishSleep();
      _fadeInNewTrack();
      _flushPlay();
      _startTracking(q[index]);
      // Bientôt au bout de la file : la lecture automatique prend le relais.
      unawaited(_maybeAutoplay());
      // Ce qu'Android Auto proposera de reprendre, c'est le titre qui commence
      // (idée #103).
      unawaited(resume.rememberCurrent(q[index].extras?['songId'] as int?));
      _prefetchKaraoke(index);
      // Les bords du titre qui commence et de celui qui suit : demandés
      // maintenant, ils seront là bien avant le croisement (idée #79).
      _fetchEdges();
      // Le tampon prend l'avance suivante, et ce qui est déjà descendu passe
      // sur son fichier (idée #90).
      _primeBuffer();
      unawaited(_adoptBuffered());
      mediaItem.add(q[index]);
      // Rafraîchit le cœur (favori) pour la nouvelle piste courante.
      playbackState.add(
        playbackState.value.copyWith(
          controls: _controls(playbackState.value.playing),
        ),
      );
    }));
    _subs.add(_player.positionStream.listen((pos) {
      if (_trackedSongId != null) _lastPosition = pos;
      _watchTrackFade(pos);
      _watchSleepEnd(pos);
    }));
    // La durée d'un flux qu'on ne connaît pas d'avance (la pré-écoute d'un titre
    // YouTube : le serveur la découvre en le transcodant) n'arrive qu'une fois
    // le titre chargé. On complète alors sa fiche, sans quoi le scrubber du
    // lecteur et la barre de la recherche n'auraient jamais de fin. Une radio
    // n'en a pas non plus, mais elle est en direct : le lecteur ne rend rien.
    _subs.add(_player.durationStream.listen((duration) {
      final item = mediaItem.value;
      if (duration == null || item == null || item.duration != null) return;
      mediaItem.add(item.copyWith(duration: duration));
    }));
    _subs.add(_player.processingStateStream.listen((s) {
      if (s == ProcessingState.completed) {
        _lastPosition = _trackedDuration;
        stop();
      }
    }));
  }

  /// Ce qui écoute le lecteur courant, et rien d'autre. Vidé et rebranché à
  /// chaque changement de lecteur (fondu enchaîné).
  final _subs = <StreamSubscription<dynamic>>[];

  /// Égaliseur système (Android). Volontairement HORS de l'AudioPipeline de
  /// just_audio : celui-ci lisait les bandes avant qu'ExoPlayer n'ait de
  /// session audio, et l'exception empoisonnait le lecteur — plus aucune
  /// lecture possible (idée #47). Voir equalizer.dart.
  final equalizer = GullifyEqualizer();

  /// Réglage du fondu à la lecture, à la pause et entre les titres (idée #75).
  /// Réglable dans Paramètres → Lecture → Fondu ; voir fade.dart.
  final fade = PlaybackFade();

  /// Le tampon d'avance (idée #90) : les prochains titres de la file
  /// descendent sur le disque pendant qu'on écoute celui d'avant, et se jouent
  /// de là. Réglable dans Paramètres → Lecture → Tampon d'avance ; voir
  /// prefetch.dart.
  final buffer = PlaybackBuffer();

  /// Ce qu'on écoutait en dernier, gardé sur le disque pour la racine de
  /// reprise d'Android Auto (idée #103) ; voir resume_store.dart.
  final resume = ResumeStore();

  /// Le dernier menu Android Auto qui a marché : une coupure de réseau le
  /// resert au lieu de vider l'écran (l'accueil et « Pour toi » sur le disque).
  final menus = MenuCache(persistes: {BrowseIds.home, _cleCachePourToi});

  /// La section « Pour toi » de l'accueil, gardée à part : elle peut échouer
  /// seule (délai du serveur) sans que le reste de l'accueil échoue.
  static const _cleCachePourToi = 'SECTION_POURTOI';

  // Réglage des tampons et verrou réseau : voir tuned_player.dart, d'où sortent
  // tous les lecteurs de l'app.
  //
  // Pas `final` : le fondu enchaîné (idée #76) fait jouer le titre entrant sur
  // un second lecteur, et celui-ci devient le lecteur courant dès que le
  // croisement commence. Le sortant finit sa descente en coulisses puis se
  // range comme lecteur de réserve, prêt pour le croisement suivant.
  AudioPlayer _player = createGullifyPlayer(use: PlayerUse.streaming);

  /// Set after login so the media browser (Android Auto) can list the library.
  LibraryRepository? repository;

  /// Set after login — Pour toi : la suite de la file (lecture automatique).
  PourToiRepository? pourToiRepository;

  /// Lecture automatique (Pour toi) : réglage, voir autoplay.dart.
  final autoplay = Autoplay();

  /// Set after login — stations web radio pour Android Auto.
  RadioRepository? radioRepository;

  /// Set after login — repli YouTube pour la recherche vocale (Android Auto)
  /// quand rien n'est trouvé en local : télécharge puis joue.
  YtDownloadsRepository? ytRepository;

  /// Set after login — playlists pour Android Auto.
  PlaylistRepository? playlistRepository;

  /// Set after login — les balados dans la voiture (idée #112).
  PodcastsRepository? podcastsRepository;

  /// Set after login — les livres audio (serveur 1.26.0), dans la voiture.
  LivresRepository? livresRepository;

  /// Les livres gardés sur le téléphone (posés par le binder) : leur fiche et
  /// leurs fichiers, pour que la voiture les joue sans réseau.
  Map<int, ({LivreDetail detail, Map<int, String> fichiers})> livresGardes =
      const {};

  /// Les chapitres du livre qui joue : « suivant » / « précédent » sautent de
  /// chapitre en chapitre, même dans un M4B d'une seule piste.
  List<LivreChapitre> _chapitresLivre = const [];

  /// La vitesse du livre qui joue (retenue par livre, sur le serveur). Tout ce
  /// qui n'est pas un livre joue à 1.
  double _vitesseLivre = 1;
  double get vitesseLivre => _vitesseLivre;

  bool get _enLivre => mediaItem.value?.extras?[kLivre] != null;
  List<PodcastShow>? _showsCache;
  final _episodesCache = <String, List<PodcastEpisode>>{};

  /// Set after login — « Découvrir sur Bandcamp » dans Android Auto
  /// (idée #111).
  BandcampRepository? bandcampRepository;
  List<BcGenre>? _bcGenresCache;
  final _playlistSongsCache = <int, List<Song>>{};

  /// Derniers résultats de recherche AA (pour lecture au tap d'un résultat).
  List<Song> _searchCache = const [];
  // Caches des listes jouables (pour TRACK_i cohérent avec l'affichage).
  List<Song> _popularCache = const [];
  List<Song> _recentPlaysCache = const [];

  /// Journal d'événements Android Auto (dernier en tête), consultable dans
  /// l'app (Paramètres → Diagnostic Android Auto). Permet de diagnostiquer
  /// « Aucune sélection » sans brancher d'ordinateur.
  final List<String> aaLog = <String>[];

  void logAA(String msg) {
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    aaLog.insert(0, '${two(t.hour)}:${two(t.minute)}:${two(t.second)}  $msg');
    if (aaLog.length > 80) aaLog.removeRange(80, aaLog.length);
    if (kDebugMode) debugPrint('[Gullify][AA] $msg');
  }

  /// Journal des événements de lecture (dernier en tête), consultable dans
  /// l'app (Paramètres → Diagnostic de lecture). Sert à comprendre pourquoi
  /// la musique s'arrête parfois écran éteint : on y voit l'enchaînement
  /// pause spontanée / erreur de flux / interruption audio / passage en veille
  /// juste avant l'arrêt, sans avoir à brancher un ordinateur.
  final List<String> playbackLog = <String>[];

  bool? _lastLoggedPlaying;
  ProcessingState? _lastLoggedProcessing;

  void logPlayback(String msg) {
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    playbackLog.insert(
      0,
      '${two(t.hour)}:${two(t.minute)}:${two(t.second)}  $msg',
    );
    if (playbackLog.length > 120) {
      playbackLog.removeRange(120, playbackLog.length);
    }
    if (kDebugMode) debugPrint('[Gullify][Lecture] $msg');
  }

  static String _fmtPos(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inMinutes)}:${two(d.inSeconds % 60)}';
  }

  static String _processingLabel(ProcessingState s) => switch (s) {
        ProcessingState.idle => 'inactif',
        ProcessingState.loading => 'chargement',
        ProcessingState.buffering => 'mise en tampon (réseau ?)',
        ProcessingState.ready => 'prêt',
        ProcessingState.completed => 'piste terminée',
      };

  /// Instantané de l'état courant du lecteur, pour l'en-tête du diagnostic :
  /// le journal ne montre que les *changements*, pas l'état à l'instant t. Sans
  /// ça, impossible de dire « la musique joue-t-elle vraiment maintenant ? »
  /// après un incident. Renvoie une liste (libellé, valeur) prête à afficher.
  List<(String, String)> diagnosticSnapshot() {
    final item = mediaItem.value;
    final dur = item?.duration ?? _player.duration ?? Duration.zero;
    return [
      ('État', _player.playing ? '▶ lecture' : '⏸ en pause'),
      ('Traitement', _processingLabel(_player.processingState)),
      if (item != null)
        (
          'Piste',
          item.artist != null && item.artist!.isNotEmpty
              ? '${item.title} — ${item.artist}'
              : item.title,
        ),
      (
        'Position',
        dur > Duration.zero
            ? '${_fmtPos(_player.position)} / ${_fmtPos(dur)}'
            : _fmtPos(_player.position),
      ),
      ('Tampon', _fmtPos(_player.bufferedPosition)),
    ];
  }

  /// Journalise les interruptions audio (perte de focus : appel, autre appli,
  /// assistant vocal…) et le débranchement de la sortie (« becoming noisy »).
  /// Ce sont des causes fréquentes d'un arrêt en veille — audio_service a déjà
  /// configuré la session, on se contente d'écouter, sans la reconfigurer.
  Future<void> _watchAudioSession() async {
    try {
      final session = await AudioSession.instance;
      session.interruptionEventStream.listen((e) {
        final type = switch (e.type) {
          AudioInterruptionType.duck => 'atténuation',
          AudioInterruptionType.pause => 'pause',
          AudioInterruptionType.unknown => 'inconnue',
        };
        logPlayback(e.begin
            ? 'interruption audio — début ($type)'
            : 'interruption audio — fin ($type)');
      });
      session.becomingNoisyEventStream.listen(
        (_) => logPlayback('sortie audio débranchée (casque/BT)'),
      );
    } catch (e) {
      logPlayback('écoute session audio indisponible : $e');
    }
  }

  /// Appelé par l'observateur du cycle de vie de l'app (main.dart) : trace les
  /// passages en arrière-plan / veille, à corréler avec un éventuel arrêt.
  void logLifecycle(String state) {
    logPlayback('app : $state');
    // L'app peut ne jamais revenir (système qui la tue en veille) : on note où
    // on en est pendant qu'on peut encore écrire, pour la reprise Android Auto.
    _rememberPosition();
  }

  /// Note où en est la piste courante pour la reprise Android Auto (idée #103).
  void _rememberPosition() => unawaited(
        resume.rememberPosition(_player.position, songId: _currentSongId),
      );

  // Catégories du browse tree dont un chargement réseau a échoué (hors
  // ligne) : un réessai est en cours en arrière-plan. Évite de lancer
  // plusieurs boucles de réessai pour la même catégorie.
  final _reloading = <String>{};

  // Caches du browse tree : évitent un second aller-réseau entre le
  // listing (getChildren) et la lecture (playFromMediaId).
  final _albumSongsCache = <int, List<Song>>{};
  List<Song>? _favoritesCache;
  List<RadioStation>? _stationsCache;

  /// songId → local file path for downloaded songs (kept in sync by
  /// audioHandlerBinderProvider). Preferred over streaming when present.
  Map<int, String> offlinePaths = const {};

  /// Mode « dossier local » (idée #114) : songId → fichier du téléphone, pour
  /// les titres d'un dossier plutôt que d'un serveur. Tenu à jour par
  /// audioHandlerBinderProvider, vide en mode serveur. Ces titres portent des
  /// identifiants négatifs : aucune confusion possible avec un téléchargement.
  Map<int, String> localPaths = const {};

  /// Les titres du dossier local, dans l'ordre d'affichage. Ce sont eux
  /// qu'Android Auto propose en mode local.
  List<Song> localSongs = const [];

  /// Les albums du dossier local, et les artistes qui les portent : de quoi
  /// parcourir le dossier dans la voiture comme on parcourt la bibliothèque
  /// du serveur (idée #115). Posés par le binder, qui les tient de la
  /// bibliothèque locale — le lecteur, lui, n'en connaît que ces listes.
  List<LocalBrowseAlbum> localAlbums = const [];
  List<LocalBrowseArtist> localArtists = const [];

  /// Le mode « dossier local » est-il en cours ? Vrai AVANT même que le
  /// dossier n'ait été relu : c'est cette réponse-là qu'Android Auto attend
  /// pour ne pas partir chercher un serveur qui n'existe pas.
  bool localMode = false;

  /// Complété dès qu'on sait à quel mode on a affaire — par le marqueur en
  /// clair (voir [LocalModeFlag]) ou par le binder, le premier des deux.
  final _modeResolved = Completer<void>();

  /// Combien de temps la navigation attend de savoir dans quel mode elle est.
  /// C'est une lecture de fichier : elle prend quelques millisecondes.
  @visibleForTesting
  Duration modeResolveTimeout = const Duration(seconds: 3);

  /// Et combien de temps elle attend ensuite que le dossier soit relu (index
  /// JSON de la bibliothèque locale, posé par le binder).
  @visibleForTesting
  Duration localLibraryWait = const Duration(seconds: 6);

  /// Le marqueur en clair, lu dès le démarrage du lecteur : sans interface
  /// (Android Auto, téléphone verrouillé), c'est la seule chose qui dise tout
  /// de suite qu'il n'y a pas de serveur à attendre (idée #115).
  Future<void> _resolveLocalMode() async {
    final folder = await LocalModeFlag.read();
    if (folder != null && !localMode) {
      localMode = true;
      logAA('mode « dossier local » (marqueur : $folder)');
      _notifyChildrenChanged(BrowseIds.root);
    }
    if (!_modeResolved.isCompleted) _modeResolved.complete();
  }

  /// Attend de savoir dans quel mode on est, puis — en mode local — que le
  /// dossier ait été relu. Sans cette attente, la première question d'Android
  /// Auto arrive avant les réponses et la voiture reste sur un menu de
  /// serveur qu'elle ne pourra jamais charger.
  Future<void> _awaitLocalMode() async {
    if (!_modeResolved.isCompleted) {
      try {
        await _modeResolved.future.timeout(modeResolveTimeout);
      } on TimeoutException {
        logAA('mode toujours inconnu après attente');
      }
    }
    if (!localMode || localSongs.isNotEmpty) return;
    const step = Duration(milliseconds: 250);
    final steps = localLibraryWait.inMilliseconds ~/ step.inMilliseconds;
    for (var i = 0; i < steps && localSongs.isEmpty; i++) {
      await Future<void>.delayed(step);
    }
    if (localSongs.isEmpty) logAA('dossier local toujours vide après attente');
  }

  /// Le dossier local tel que le binder le connaît. Android Auto est prévenu
  /// dès que la réponse change : la racine qu'il a déjà affichée ne se
  /// redemande pas toute seule.
  void setLocalLibrary({
    required bool mode,
    List<Song> songs = const [],
    Map<int, String> paths = const {},
    List<LocalBrowseAlbum> albums = const [],
    List<LocalBrowseArtist> artists = const [],
  }) {
    final changed = mode != localMode || songs.length != localSongs.length;
    localMode = mode;
    localSongs = songs;
    localPaths = paths;
    localAlbums = albums;
    localArtists = artists;
    if (!_modeResolved.isCompleted) _modeResolved.complete();
    if (changed) {
      // Changer de source (serveur ↔ dossier) : le menu gardé ne vaut plus.
      unawaited(menus.oublier());
      logAA('dossier local : ${songs.length} titres '
          '(mode ${mode ? "local" : "serveur"})');
      _notifyChildrenChanged(BrowseIds.root);
    }
  }

  /// Le fichier d'un titre s'il en a un sur le téléphone : dossier local
  /// d'abord (mode sans serveur), puis téléchargements.
  String? _fileFor(int songId) => localPaths[songId] ?? offlinePaths[songId];

  /// Les titres téléchargés, dans l'ordre d'affichage (tenus à jour par
  /// audioHandlerBinderProvider). Sans réseau, c'est tout ce qu'Android Auto
  /// peut encore proposer.
  List<Song> offlineSongs = const [];

  /// Branché par le binder : rejoue la restauration de session. Sans réseau au
  /// démarrage, la session ne se restaure pas — il faut la reprendre quand le
  /// réseau revient, sinon la bibliothèque reste muette même une fois en ligne.
  Future<void> Function()? onRetrySession;

  /// Les téléchargements réellement jouables (fichier connu). Sert à la fois à
  /// l'affichage et à la lecture : les index `DOWNLOADS_TRACK_i` doivent
  /// désigner la même liste des deux côtés.
  ///
  /// Ils restent là en mode « dossier local » (idée #115) : un titre descendu
  /// du serveur se joue depuis son fichier, personne n'a besoin d'un réseau
  /// pour l'entendre. Le dossier local, lui, se parcourt à part — mêler les
  /// deux listes ferait deux fois le même titre sous deux noms.
  List<Song> get downloads =>
      [for (final s in offlineSongs) if (offlinePaths.containsKey(s.id)) s];

  /// Ids des favoris, tenus à jour par audioHandlerBinderProvider. Sert à
  /// afficher le cœur plein ou vide dans la notification / Android Auto.
  Set<int> favoriteIds = const {};

  /// Branché par le binder sur l'état Riverpod des favoris. Appelé quand
  /// l'utilisateur tape le cœur dans la notification média ou Android Auto.
  Future<void> Function(int songId)? onToggleFavorite;

  /// Rafraîchit la liste des favoris et rediffuse les contrôles média pour
  /// que l'icône cœur reflète immédiatement l'état courant.
  void updateFavorites(Set<int> ids) {
    favoriteIds = ids;
    playbackState.add(
      playbackState.value.copyWith(
        controls: _controls(playbackState.value.playing),
      ),
    );
  }

  int? get _currentSongId => mediaItem.value?.extras?['songId'] as int?;

  bool get _currentIsFavorite {
    final id = _currentSongId;
    return id != null && favoriteIds.contains(id);
  }

  /// Cœur plein (favori) / vide (non favori) à la place du bouton stop, qui
  /// n'apportait rien depuis la notification et Android Auto.
  static final _favoriteControl = MediaControl.custom(
    androidIcon: 'drawable/ic_heart_outline',
    label: 'Ajouter aux favoris',
    name: 'toggleFavorite',
  );
  static final _unfavoriteControl = MediaControl.custom(
    androidIcon: 'drawable/ic_heart_filled',
    label: 'Retirer des favoris',
    name: 'toggleFavorite',
  );

  List<MediaControl> _controls(bool playing) => _enLivre
      // Un livre : reculer / avancer d'abord (la vue compacte en montre trois),
      // chapitres aux bords. Pas de cœur : un livre n'est pas un titre.
      ? [
          MediaControl.skipToPrevious,
          MediaControl.rewind,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.fastForward,
          MediaControl.skipToNext,
        ]
      : [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          _currentIsFavorite ? _unfavoriteControl : _favoriteControl,
        ];

  AudioPlayer get player => _player;

  // ── Play tracking (play_history / song_stats server-side) ──────────────────

  int? _trackedSongId;
  Duration _trackedDuration = Duration.zero;
  Duration _lastPosition = Duration.zero;
  DateTime _trackedSince = DateTime.now();
  int? _queueIndex;
  List<MediaItem>? _trackedQueue;

  /// D'où vient chaque titre de la file (`mix:2`, `auto:voisins`, `radio:…`) :
  /// renvoyé avec l'écoute, c'est ce qui apprend au serveur quelles
  /// recommandations réussissent (Pour toi).
  final Map<int, String> _origins = {};

  /// « Suivant » pressé (ou un autre titre de la file choisi) pendant le titre
  /// suivi : l'écoute part au serveur comme un saut, le signal le plus net
  /// qu'on ait sur ce qu'on n'aime pas.
  bool _skipRequested = false;

  /// Retient l'origine de titres recommandés avant de les mettre en file.
  void tagOrigins(Iterable<RecoSong> recos) {
    for (final r in recos) {
      final o = r.origin;
      if (o != null && r.song.id > 0) {
        _origins[r.song.id] = o;
      } else {
        _origins.remove(r.song.id);
      }
    }
  }

  /// Joue une liste recommandée (mix, découvertes, radio d'un titre).
  Future<void> playRecos(List<RecoSong> recos, {int startIndex = 0}) {
    _origins.clear();
    tagOrigins(recos);
    return playSongs([for (final r in recos) r.song], startIndex: startIndex);
  }

  void _startTracking(MediaItem item) {
    _skipRequested = false;
    _trackedSongId = item.extras?['songId'] as int?;
    _trackedDuration = item.duration ?? Duration.zero;
    _lastPosition = Duration.zero;
    _trackedSince = DateTime.now();
  }

  /// Report the song being tracked, if it was played for at least 5 seconds.
  void _flushPlay() {
    final songId = _trackedSongId;
    // Position updates can lag behind track changes — never report more
    // than the wall-clock time spent on this track.
    final elapsed = DateTime.now().difference(_trackedSince);
    final played = _lastPosition <= elapsed ? _lastPosition : elapsed;
    _trackedSongId = null;
    final skipped = _skipRequested;
    _skipRequested = false;
    // Id négatif : dossier local ou maison amie, inconnu de notre serveur.
    if (songId == null || songId < 0) return;
    // Sous cinq secondes, seul un saut se dit : le serveur le garde comme un
    // refus net, hors des statistiques d'écoute.
    if (played < const Duration(seconds: 5) &&
        (!skipped || played < const Duration(seconds: 1))) {
      return;
    }
    // Un titre croisé avec le suivant (idée #76) est déclaré fini alors qu'il
    // lui reste la durée du fondu à jouer : sans cette marge, un fondu enchaîné
    // long ferait passer chaque écoute complète pour une écoute abandonnée.
    // Le croisement intelligent (idée #79) peut partir plus tôt encore —
    // fade.crossfadeReach dit de combien, au pire.
    final tolerance = const Duration(seconds: 5) + fade.crossfadeReach;
    final completed = _trackedDuration > Duration.zero &&
        played >= _trackedDuration - tolerance;
    repository
        ?.trackPlay(
          songId: songId,
          seconds: played.inSeconds,
          completed: completed,
          skipped: skipped && !completed,
          origin: _origins[songId],
        )
        .catchError((_) {});
  }

  /// Côté maison (`serve_image.php`), la source n'est pas redimensionnée : bon
  /// nombre de pochettes sont des vignettes non carrées (miniatures 16:9). Dans
  /// l'app c'est masqué par `BoxFit.cover`, mais Android Auto et la notification
  /// système affichent l'image brute → petit et cadré de bandes. On demande donc
  /// au serveur une version carrée recadrée (`size=`) pour toute l'artwork
  /// exposée au système. Les URLs externes (logos radio, images Deezer) passent
  /// inchangées.
  static const int _sysArtSize = 512;
  Uri? _artUri(String? url) {
    if (url == null || url.isEmpty) return null;
    // Mode local (idée #114) : la pochette est un fichier extrait du morceau,
    // pas une adresse. La notification et Android Auto veulent un `file://`.
    if (url.startsWith('/')) return Uri.file(url);
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    if (!uri.path.endsWith('serve_image.php')) return uri;
    return uri.replace(queryParameters: {
      ...uri.queryParameters,
      'size': '$_sysArtSize',
    });
  }

  /// Mode karaoké (idée #63) : le serveur sert la version voix atténuée des
  /// titres. Le rendu vit sur le serveur — un titre téléchargé passe donc lui
  /// aussi par le réseau tant que le mode est actif.
  bool _karaoke = false;
  bool get karaoke => _karaoke;

  /// Fichier local si le titre est téléchargé, flux du serveur sinon. Sans
  /// session (voiture sans réseau), seuls les téléchargements ont une source :
  /// les autres n'ont rien à jouer plutôt que de faire planter la file.
  ///
  /// Un titre téléchargé garde son fichier même en mode karaoké : une file
  /// bâtie dans la voiture (Android Auto, sans réseau) ne doit jamais se
  /// retrouver à pointer vers le serveur parce que le mode est resté actif.
  /// Le basculement explicite, lui, emmène toute la file en karaoké — voir
  /// setKaraoke().
  String _sourceUri(Song s) {
    // Un titre d'une maison amie : lu chez elle, rien d'autre à chercher.
    if (s.streamUrl != null) return s.streamUrl!;
    final local = _fileFor(s.id);
    if (local != null) return Uri.file(local).toString();
    if (_karaoke) {
      final karaokeUrl = repository?.streamUrlForPath(s.filePath, karaoke: true);
      if (karaokeUrl != null) return karaokeUrl;
    }
    // Le tampon d'avance (idée #90) : le titre est déjà descendu, on ne
    // redemande pas au réseau ce qui est sur le disque.
    final ahead = buffer.pathFor(s.id);
    if (ahead != null) return Uri.file(ahead).toString();
    return repository?.streamUrl(s) ?? '';
  }

  /// La source d'une fiche de la file, avec ou sans karaoké. Une radio ou une
  /// pré-écoute YouTube n'a pas de chemin de fichier : elle ne bouge pas.
  /// Ici le karaoké l'emporte même sur un titre téléchargé — c'est un geste
  /// explicite, fait depuis l'app, réseau en main ; le retour au normal, lui,
  /// rend au titre son fichier local.
  MediaItem _reroute(MediaItem item, {required bool karaoke}) {
    final path = item.extras?['filePath'] as String?;
    final repo = repository;
    if (path == null || repo == null) return item;
    final songId = item.extras?['songId'] as int?;
    // Le fichier du titre : celui du téléchargement, sinon celui du tampon
    // d'avance (idée #90) s'il est descendu et toujours là.
    final local =
        songId == null ? null : _fileFor(songId) ?? buffer.pathFor(songId);
    final url = karaoke
        ? repo.streamUrlForPath(path, karaoke: true)
        : (local != null
            ? Uri.file(local).toString()
            : repo.streamUrlForPath(path));
    return url == item.id ? item : item.copyWith(id: url);
  }

  /// Bascule la file en cours vers la version karaoké (ou en revient) sans
  /// perdre sa place : même file, même piste, même seconde, même lecture en
  /// cours. Les titres dont le rendu n'est pas prêt côté serveur repartent
  /// simplement dans leur version d'origine (stream.php le décide).
  Future<void> setKaraoke(bool on) async {
    if (_karaoke == on) return;
    _karaoke = on;
    // Sortir du mode oublie ce qui a été demandé : y revenir plus tard doit
    // pouvoir relancer un rendu qui aurait échoué entre-temps.
    if (!on) _karaokeAsked.clear();

    final items = queue.value;
    if (items.isEmpty) return;
    final swapped = [for (final item in items) _reroute(item, karaoke: on)];
    final changed = [
      for (var i = 0; i < items.length; i++)
        if (swapped[i].id != items[i].id) i,
    ];
    if (changed.isEmpty) return;

    final index = (_player.currentIndex ?? 0).clamp(0, swapped.length - 1);
    final position = _player.position;
    final wasPlaying = _player.playing;

    // La piste ne change pas : on garde le suivi d'écoute en cours plutôt que
    // de déclarer une lecture partielle et d'en démarrer une autre (le
    // listener de currentIndexStream se tait quand file et index sont déjà
    // ceux qu'il connaît).
    _queueIndex = index;
    _trackedQueue = swapped;

    await _cancelFade();
    _switchingSource = true;
    queue.add(swapped);
    mediaItem.add(swapped[index]);
    await _setSources(_player,
      [for (final item in swapped) AudioSource.uri(Uri.parse(item.id))],
      initialIndex: index,
      initialPosition: position,
    );
    if (wasPlaying) await play();
    _prefetchKaraoke(index + 1);
    // Le tampon d'avance ne descend rien en karaoké, et reprend la main en
    // sortant du mode (idée #90).
    _primeBuffer();
  }

  /// Titres dont le rendu karaoké a déjà été demandé au serveur.
  final _karaokeAsked = <String>{};

  /// En mode karaoké, prépare d'avance les titres qui arrivent : le rendu
  /// prend quelques secondes et ExoPlayer précharge la piste suivante bien
  /// avant qu'on l'entende. Sans cette avance, le titre suivant serait servi
  /// dans sa version d'origine.
  void _prefetchKaraoke(int fromIndex) {
    final repo = repository;
    if (!_karaoke || repo == null) return;
    final q = queue.value;
    for (var i = fromIndex; i <= fromIndex + 1 && i < q.length; i++) {
      if (i < 0) continue;
      final path = q[i].extras?['filePath'] as String?;
      if (path == null || !_karaokeAsked.add(path)) continue;
      unawaited(repo.prepareKaraoke(path).then((_) {}, onError: (_) {}));
    }
  }

  // ── Le tampon d'avance (idée #90) ──────────────────────────────────────────
  //
  // La file dit ce qui va être joué : les prochains titres descendent sur le
  // disque pendant qu'on écoute celui d'avant, puis remplacent leur flux dans
  // la file du lecteur. Une mauvaise connexion ne coupe plus une musique dont
  // le fichier est déjà là. Le réglage (combien d'avance, quelle place) vit
  // dans prefetch.dart.

  /// L'ordre dans lequel le lecteur va vraiment enchaîner la file (tirage
  /// aléatoire compris). Le tirage est celui de just_audio : lui seul sait
  /// dans quel ordre il joue.
  List<int> _playOrder() {
    final length = queue.value.length;
    final order = _player.effectiveIndices;
    if (order.length == length) return order;
    return [for (var i = 0; i < length; i++) i];
  }

  static String _fileExt(String path) {
    final dot = path.lastIndexOf('.');
    final ext = dot >= 0 ? path.substring(dot + 1) : '';
    return ext.isEmpty || ext.length > 5 ? 'mp3' : ext;
  }

  /// Dit au tampon ce qui arrive. Appelé à chaque changement de piste et à
  /// chaque remaniement de la file.
  ///
  /// Rien à descendre sans session, sans file, sur une radio ou une pré-écoute
  /// (pas de titre derrière), ni en mode karaoké : ce que le serveur rend là
  /// n'est pas le fichier du titre. Les titres déjà téléchargés (offline.dart)
  /// sont sur le disque depuis longtemps, on ne les descend pas deux fois.
  void _primeBuffer() {
    if (!bufferSupported) return;
    final repo = repository;
    final q = queue.value;
    final current = _player.currentIndex;
    if (repo == null || _karaoke || q.isEmpty || current == null) {
      buffer.prime(const []);
      return;
    }
    // Les titres de la file en cours ne s'effacent pas du tampon, même quand
    // on ne descend plus rien : le lecteur pointe peut-être déjà dessus.
    final keep = <int>{
      for (final item in q)
        if (item.extras?['songId'] is int) item.extras!['songId'] as int,
    };
    // En lecture aléatoire, aucun titre ne sait basculer sur son fichier (voir
    // _adoptBuffered) : on ne descend rien plutôt que de télécharger pour
    // rien. Ce qui est déjà dans le tampon sert quand même — une file bâtie
    // par-dessus part directement des fichiers (voir _sourceUri).
    if (_player.shuffleModeEnabled) {
      buffer.prime(const [], keep: keep);
      return;
    }
    final wanted = <BufferRequest>[];
    for (final i in bufferTargets(
      order: _playOrder(),
      current: current,
      ahead: buffer.ahead,
      loop: _player.loopMode == LoopMode.all,
      // Seuls les titres qui suivent la piste en cours dans la file savent
      // basculer sur leur fichier (voir _adoptBuffered) : descendre les autres
      // ne ferait que doubler la consommation de données.
      usable: (i) => i > current,
    )) {
      if (i < 0 || i >= q.length) continue;
      final songId = q[i].extras?['songId'] as int?;
      final path = q[i].extras?['filePath'] as String?;
      if (songId == null || path == null) continue;
      if (_fileFor(songId) != null) continue;
      wanted.add(BufferRequest(
        songId: songId,
        url: repo.streamUrlForPath(path),
        ext: _fileExt(path),
      ));
    }
    buffer.prime(wanted, keep: keep);
  }

  /// Vrai pendant une bascule vers le tampon : deux passages en même temps
  /// travailleraient sur la même file avec des index périmés.
  bool _adopting = false;

  /// Fait jouer depuis le tampon les titres de la file qui y sont descendus.
  ///
  /// Seulement ceux qui viennent APRÈS la piste en cours : remplacer la source
  /// d'un titre placé avant ferait glisser l'index du lecteur le temps de
  /// l'échange, et l'app y lirait un changement de piste qui n'a pas eu lieu
  /// (fiche, notification et suivi d'écoute avec). Le titre en cours, lui, ne
  /// se remplace jamais sous ses pieds — il joue.
  ///
  /// Rien non plus en lecture aléatoire : changer la source d'un titre revient
  /// à le retirer de la file puis à l'y remettre, et just_audio le replace
  /// alors au hasard dans son tirage (DefaultShuffleOrder.insert). Un titre
  /// pourrait ainsi atterrir derrière la piste en cours et ne jamais passer.
  /// Le tampon ne descend donc rien tant que l'aléatoire est actif.
  ///
  /// Rien pendant un croisement (idée #76) : le lecteur d'à côté tient déjà sa
  /// copie de la file. La bascule attendra le prochain changement de piste.
  Future<void> _adoptBuffered() async {
    if (_adopting || !bufferSupported || _karaoke) return;
    if (_switchingSource || _crossfading || _outgoingBusy) return;
    if (_player.shuffleModeEnabled) return;
    final current = _player.currentIndex;
    if (current == null) return;
    final before = queue.value;
    final q = [...before];
    var changed = false;
    _adopting = true;
    try {
      for (var i = current + 1; i < q.length; i++) {
        final songId = q[i].extras?['songId'] as int?;
        if (songId == null || _fileFor(songId) != null) continue;
        final path = buffer.pathFor(songId);
        if (path == null) continue;
        final url = Uri.file(path).toString();
        if (q[i].id == url) continue;
        // La file a changé sous nous (nouvelle écoute lancée pendant qu'on
        // basculait) : on s'arrête, celle qu'on tient n'existe plus.
        if (!identical(queue.value, before)) break;
        await _player.removeAudioSourceAt(i);
        await _player.insertAudioSource(i, AudioSource.uri(Uri.parse(url)));
        q[i] = q[i].copyWith(id: url);
        changed = true;
      }
    } catch (e) {
      // Ce qui a déjà basculé est publié quand même, plus bas : la file
      // affichée doit dire ce que le lecteur joue vraiment.
      logPlayback('tampon d\'avance : bascule impossible ($e)');
    } finally {
      _adopting = false;
    }
    if (!changed || !identical(queue.value, before)) return;
    // Même file, mêmes titres, même piste en cours : seule la source a changé.
    // Le suivi d'écoute doit suivre la nouvelle liste, sans quoi le prochain
    // battement d'index la prendrait pour une autre file et déclarerait un
    // changement de piste.
    if (identical(_trackedQueue, before)) _trackedQueue = q;
    queue.add(q);
  }

  MediaItem _toMediaItem(Song s) => MediaItem(
        id: _sourceUri(s),
        title: s.title,
        artist: s.artistName,
        album: s.albumName,
        duration: Duration(seconds: s.duration),
        artUri: _artUri(s.artworkUrl),
        // albumId/artistId : le lecteur y renvoie d'un toucher sur l'album ou
        // l'artiste (idée #64). Absents des compilations sans album connu.
        extras: {
          'songId': s.id,
          // Maison amie : ni chemin (paroles, karaoké, tampon d'avance), ni
          // album/artiste à ouvrir — ils n'existent pas sur notre serveur.
          if (s.streamUrl == null) 'filePath': s.filePath,
          if (s.streamUrl == null && s.albumId != null) 'albumId': s.albumId,
          if (s.streamUrl == null && s.artistId != null) 'artistId': s.artistId,
          if (s.streamUrl != null) 'remote': true,
        },
      );

  /// Vrai pendant le remplacement de la file : just_audio repasse alors par
  /// `idle`, qu'il ne faut pas relayer (Android Auto lit STATE_NONE comme
  /// « rien ne joue » et abandonne la sélection en cours).
  bool _switchingSource = false;

  /// Pose une nouvelle file sur [player]. Passage obligé de tout
  /// `setAudioSources` de l'app.
  ///
  /// Sur le web, le lecteur est d'abord libéré : just_audio réutilise la même
  /// liste de lecture (même identifiant) à chaque nouvelle file, et
  /// just_audio_web garde en cache, sous cet identifiant, la liste qu'il a
  /// décodée la toute première fois. Le navigateur rejouait donc depuis le
  /// début le premier titre jamais chargé — une pré-écoute, par exemple —
  /// quoi qu'on lance ensuite, pendant que l'écran affichait le bon titre.
  /// Libéré, le lecteur repart d'un cache vide.
  Future<void> _setSources(
    AudioPlayer player,
    List<AudioSource> sources, {
    int? initialIndex,
    Duration? initialPosition,
    ShuffleOrder? shuffleOrder,
  }) async {
    if (kIsWeb) await player.stop();
    await player.setAudioSources(
      sources,
      initialIndex: initialIndex,
      initialPosition: initialPosition,
      shuffleOrder: shuffleOrder,
    );
  }

  /// Lance une file. [startPosition] ne sert qu'à la reprise Android Auto
  /// (idée #103) : on retombe sur la piste là où on l'avait laissée.
  Future<void> playSongs(
    List<Song> songs, {
    int startIndex = 0,
    Duration? startPosition,
  }) async {
    // Hors session (voiture sans réseau), un titre non téléchargé n'a aucune
    // source : mieux vaut l'écarter que de bâtir une file qui échoue dès la
    // première piste. En temps normal rien n'est écarté.
    final playable = [for (final s in songs) if (_sourceUri(s).isNotEmpty) s];
    if (playable.isEmpty) return;
    if (playable.length != songs.length) {
      final target =
          startIndex >= 0 && startIndex < songs.length ? songs[startIndex] : null;
      final moved = target == null ? -1 : playable.indexOf(target);
      startIndex = moved < 0 ? 0 : moved;
      songs = playable;
    }
    _flushPlay();
    // Une nouvelle file efface tout ce qui jouait, y compris le titre sortant
    // d'un fondu enchaîné en cours.
    await _cancelFade();
    _switchingSource = true;
    final items = songs.map(_toMediaItem).toList();
    queue.add(items);
    // Ce qu'on écoute maintenant est ce qu'Android Auto proposera de reprendre.
    unawaited(resume.remember(songs, index: startIndex));
    await _setSources(_player,
      [for (final item in items) AudioSource.uri(Uri.parse(item.id))],
      initialIndex: startIndex,
      initialPosition: startPosition,
    );
    _primeBuffer();
    await play();
  }

  /// « Écouter sur… » (3.99.0) : la télé joue la file qu'un téléphone du Wi-Fi
  /// lui envoie. Les adresses viennent du serveur DU TÉLÉPHONE, billet
  /// compris (voir ecoute/ecoute.dart) : rien à résoudre ici.
  Future<void> playEcoute(
    List<MediaItem> items, {
    int startIndex = 0,
    Duration? startPosition,
    bool lancer = true,
  }) async {
    if (items.isEmpty) return;
    _flushPlay();
    await _cancelFade();
    _switchingSource = true;
    queue.add(items);
    await _setSources(_player,
      [for (final item in items) AudioSource.uri(Uri.parse(item.id))],
      initialIndex: startIndex.clamp(0, items.length - 1),
      initialPosition: startPosition,
    );
    // Plusieurs appareils (3.100.0) : c'est le récepteur qui lance, à l'heure dite.
    if (lancer) await play();
  }

  Future<void> playRadio({
    required String url,
    required String title,
    String? logo,
  }) async {
    _flushPlay();
    await _cancelFade();
    _switchingSource = true;
    final item = MediaItem(
      id: url,
      title: title,
      artist: 'Radio',
      isLive: true,
      artUri: _artUri(logo),
      extras: const {'radio': true},
    );
    queue.add([item]);
    await _setSources(_player, [AudioSource.uri(Uri.parse(url))]);
    await play();
  }

  /// Pré-écoute d'un titre YouTube trouvé dans la recherche (idée #59). Elle
  /// avait son propre lecteur, à l'écart : rien ne s'ouvrait, rien ne
  /// s'affichait en notification, et l'écran éteint la coupait — hors du
  /// service de premier plan, Android suspend l'app et le son avec. Elle passe
  /// maintenant par le lecteur principal, comme une chanson : mini-lecteur,
  /// écran verrouillé, veille, et un seul son à la fois pour de bon.
  ///
  /// Comme une radio, elle remplace la file : on ne fait pas écouter un titre
  /// qui n'est pas encore dans la bibliothèque au milieu de ceux qui y sont.
  Future<void> playPreview({
    required String videoId,
    required String url,
    required String title,
    String? artist,
    String? artwork,
    String source = 'YouTube',
    String? sourceAlbum,
    String? pageUrl,
  }) async {
    _flushPlay();
    await _cancelFade();
    _switchingSource = true;
    final item = MediaItem(
      id: url,
      title: title,
      artist: artist,
      album: 'Pré-écoute $source',
      // La durée arrive avec le flux (voir durationStream, plus haut).
      artUri: _artUri(artwork),
      extras: {
        kPreviewVideoId: videoId,
        // De quoi la télécharger depuis le lecteur.
        kSourceAlbum: ?sourceAlbum,
        'bcUrl': ?pageUrl,
      },
    );
    queue.add([item]);
    // Annoncé tout de suite, avant même le chargement : la rangée de la
    // recherche doit passer en « chargement » au doigt levé, et non à la
    // première note. `currentIndexStream` la réannoncera à l'identique.
    mediaItem.add(item);
    playbackState.add(playbackState.value
        .copyWith(processingState: AudioProcessingState.loading));
    await _setSources(_player, [AudioSource.uri(Uri.parse(url))]);
    await play();
  }

  /// Joue une liste de lecture tirée d'un genre Bandcamp (idée #111), à
  /// partir de [startIndex].
  ///
  /// Contrairement à une pré-écoute, c'est une vraie file : suivant,
  /// précédent, aléatoire et fondu enchaîné s'y appliquent comme ailleurs.
  /// Chaque titre joue par le proxy du serveur — l'URL signée de Bandcamp
  /// expire, celle du proxy non, la file peut donc attendre des heures.
  /// Les titres n'ont pas de `songId` : rien ici ne compte comme une écoute
  /// de la bibliothèque, ni ne se propose à la reprise Android Auto.
  Future<void> playBandcamp(
    List<BcTrack> tracks, {
    int startIndex = 0,
    BandcampRepository? repo,
  }) async {
    final bandcamp = repo ?? bandcampRepository;
    if (bandcamp == null || tracks.isEmpty) return;
    await restoreQueue(
      [for (final t in tracks) bandcampMediaItem(t, bandcamp.trackUrl(t))],
      index: startIndex,
    );
  }

  /// La fiche d'un titre Bandcamp dans la file.
  @visibleForTesting
  MediaItem bandcampMediaItem(BcTrack t, String url) => MediaItem(
        id: url,
        title: t.title,
        artist: t.artist,
        album: t.album.isEmpty ? 'Bandcamp' : t.album,
        duration: t.duration > 0 ? Duration(seconds: t.duration) : null,
        artUri: _artUri(t.thumbnail.isEmpty ? null : t.thumbnail),
        extras: {
          kBandcampTrack: t.previewId,
          'bcUrl': t.url,
        },
      );

  /// La fiche d'un titre d'ailleurs proposé par la lecture automatique : lu
  /// par le même proxy que la pré-écoute (l'adresse du flux se résout au
  /// moment de jouer, elle peut attendre dans la file). `null` sans dépôt lié.
  @visibleForTesting
  MediaItem? ailleursMediaItem(TitreAilleurs a) {
    if (!a.jouable) return null;
    final url = a.isBandcamp
        ? bandcampRepository?.streamUrl(a.bandId, a.trackId)
        : ytRepository?.previewUrl(a.videoId);
    if (url == null || url.isEmpty) return null;
    return MediaItem(
      id: url,
      title: a.title,
      artist: a.artist,
      album: a.album.isNotEmpty
          ? a.album
          : (a.isBandcamp ? 'Bandcamp' : 'YouTube Music'),
      duration: a.duration > 0 ? Duration(seconds: a.duration) : null,
      artUri: _artUri(a.thumbnail.isEmpty ? null : a.thumbnail),
      extras: {
        if (a.isBandcamp) ...{
          kBandcampTrack: 'bc:${a.trackId}',
          'bcUrl': a.url,
        } else
          kPreviewVideoId: a.videoId,
        kSourceAlbum: a.album,
        if (a.raison case final String r) kAilleursRaison: r,
      },
    );
  }

  /// Joue les épisodes d'un podcast (idée #112), à partir de [startIndex].
  ///
  /// La file, c'est la liste des épisodes telle qu'on la voit : « suivant »
  /// descend donc vers les épisodes plus anciens, comme la liste. L'épisode
  /// de départ reprend où on l'avait laissé — c'est tout l'intérêt d'un
  /// podcast, et le serveur retient cette position d'un appareil à l'autre.
  Future<void> playPodcast(
    List<PodcastEpisode> episodes, {
    required String feedUrl,
    required String showTitle,
    String showImage = '',
    int startIndex = 0,
  }) async {
    if (episodes.isEmpty) return;
    final at = startIndex.clamp(0, episodes.length - 1);
    await restoreQueue(
      [
        for (final e in episodes)
          podcastMediaItem(
            e,
            feedUrl: feedUrl,
            showTitle: showTitle,
            showImage: showImage,
          ),
      ],
      index: at,
      position: episodes[at].startAt,
    );
  }

  /// Joue l'épisode désigné par un identifiant de la voiture.
  ///
  /// L'identifiant porte l'adresse du flux et celui de l'épisode, encodés :
  /// il se suffit donc à lui-même. Le cache n'est qu'un raccourci — Android
  /// Auto peut très bien demander la lecture d'un épisode longtemps après
  /// l'avoir listé, ou après un redémarrage du lecteur, et il faut alors
  /// relire le flux plutôt que de ne rien faire.
  Future<void> _playPodcastEpisode(String mediaId) async {
    final reste = mediaId.substring('PODEP_'.length);
    final coupure = reste.indexOf('.');
    if (coupure <= 0) {
      logAA('identifiant d\'épisode incompréhensible : $mediaId');
      return;
    }
    final feedUrl = BrowseIds.decode(reste.substring(0, coupure));
    final guid = BrowseIds.decode(reste.substring(coupure + 1));

    final podcasts = podcastsRepository;
    var episodes = _episodesCache[feedUrl];
    var titre = _showsCache
            ?.where((s) => s.feedUrl == feedUrl)
            .firstOrNull
            ?.title ??
        '';
    var image = _showsCache
            ?.where((s) => s.feedUrl == feedUrl)
            .firstOrNull
            ?.image ??
        '';

    if (episodes == null) {
      if (podcasts == null) {
        logAA('balados non liés : impossible de jouer $guid');
        return;
      }
      final feed = await podcasts.episodes(feedUrl, limit: 50);
      episodes = feed.episodes;
      _episodesCache[feedUrl] = episodes;
      if (titre.isEmpty) titre = feed.show.title;
      if (image.isEmpty) image = feed.show.image;
    }

    final index = episodes.indexWhere((e) => e.guid == guid);
    if (index < 0) {
      logAA('épisode introuvable dans le flux : $guid');
      return;
    }
    await playPodcast(
      episodes,
      feedUrl: feedUrl,
      showTitle: titre,
      showImage: image,
      startIndex: index,
    );
  }

  /// Ce qu'on dit d'un épisode dans la liste de la voiture.
  ///
  /// Une ligne, lue d'un coup d'œil : repris où on en était, déjà écouté, ou
  /// rien de particulier. Le résumé de l'épisode, lui, ne se lit pas en
  /// conduisant.
  @visibleForTesting
  static String etatEpisode(PodcastEpisode e, String showTitle) {
    if (e.completed) return '$showTitle · écouté';
    if (e.resumable) {
      final reste = e.duration > 0 ? e.duration - e.position : 0;
      return reste > 60
          ? '$showTitle · reprendre, ${(reste / 60).round()} min restantes'
          : '$showTitle · reprendre';
    }
    return showTitle;
  }

  String _etatEpisode(PodcastEpisode e, String showTitle) =>
      etatEpisode(e, showTitle);

  // ── Livres audio (serveur 1.26.0) ──────────────────────────────────────────

  /// Joue un livre à partir de [piste] / [position] (la progression retenue),
  /// à sa [vitesse]. [fichiers] : les pistes déjà sur le téléphone (rang →
  /// chemin), qui jouent sans réseau.
  Future<void> playLivre(
    LivreDetail livre, {
    int piste = 0,
    Duration position = Duration.zero,
    double vitesse = 1,
    Map<int, String> fichiers = const {},
  }) async {
    final repo = livresRepository;
    if (livre.pistes.isEmpty) return;
    final items = [
      for (final p in livre.pistes)
        livreMediaItem(
          livre,
          p,
          url: fichiers[p.rang] != null
              ? Uri.file(fichiers[p.rang]!).toString()
              : livrePisteUrl(p, repo),
          couverture: repo?.couvertureUrl(livre.livre.couverture),
        ),
    ];
    if (items.any((i) => i.id.isEmpty)) return;
    _chapitresLivre = livre.chapitres;
    _vitesseLivre = vitesse.clamp(0.5, 3.0);
    final at = livre.pistes.indexWhere((p) => p.rang == piste);
    await restoreQueue(items, index: at < 0 ? 0 : at, position: position);
  }

  /// L'adresse d'écoute d'une piste : le serveur (stream.php), ou Radio-Canada
  /// pour un livre OHdio — la liste HLS, et sur le web le fichier AAC entier
  /// quand il existe (le web n'a pas de HLS partout).
  @visibleForTesting
  static String livrePisteUrl(LivrePiste p, LivresRepository? repo,
      {bool web = kIsWeb}) {
    if (p.url != null) return web ? (p.urlWeb ?? p.url!) : p.url!;
    return repo?.pisteUrl(p.chemin) ?? '';
  }

  /// Les livres dans la voiture : en cours d'abord, avec leur barre
  /// d'avancement. Sans réseau, ceux gardés sur le téléphone.
  Future<List<MediaItem>> _livresVoiture() async {
    final repo = livresRepository;
    List<Livre> livres;
    try {
      if (repo == null) throw StateError('livres non liés');
      livres = await repo.lister();
    } catch (e) {
      if (livresGardes.isEmpty) rethrow;
      livres = [for (final g in livresGardes.values) g.detail.livre];
    }
    return [
      for (final l in livres)
        MediaItem(
          id: BrowseIds.livre(l.id),
          title: l.titre,
          artist: l.enCours
              ? '${l.progression!.pourcent} % · ${l.auteur ?? ''}'.trim()
              : l.auteur,
          artUri: _artUri(repo?.couvertureUrl(l.couverture)),
          playable: true,
          extras: etatDEcoute(
            termine: l.termine,
            progression: (l.progression?.pourcent ?? 0) / 100,
          ),
        ),
    ];
  }

  /// Joue un livre d'après son id (voiture) : où on l'avait laissé, depuis
  /// ses fichiers s'il est gardé sur le téléphone.
  Future<void> jouerLivreVoiture(int id) async {
    final garde = livresGardes[id];
    LivreDetail? detail;
    try {
      detail = await livresRepository?.detail(id);
    } catch (e) {
      logAA('livre $id : $e');
    }
    detail ??= garde?.detail;
    if (detail == null) return;
    final p = detail.livre.progression;
    final reprendre = p != null && !p.termine;
    await playLivre(
      detail,
      piste: reprendre ? p.piste : 0,
      position: reprendre
          ? Duration(milliseconds: (p.position * 1000).round())
          : Duration.zero,
      vitesse: p?.vitesse ?? 1,
      fichiers: garde?.fichiers ?? const {},
    );
  }

  /// La fiche d'une piste de livre dans la file.
  @visibleForTesting
  MediaItem livreMediaItem(
    LivreDetail livre,
    LivrePiste piste, {
    required String url,
    String? couverture,
  }) {
    // Le titre affiché : celui du chapitre (un par fichier, le plus souvent).
    final chapitres = livre.chapitres.where((c) => c.piste == piste.rang);
    final titre = chapitres.length == 1 ? chapitres.first.titre : piste.titre;
    return MediaItem(
      id: url,
      title: titre.isEmpty ? livre.livre.titre : titre,
      artist: livre.livre.auteur ?? livre.livre.titre,
      album: livre.livre.titre,
      duration: piste.duree > 0
          ? Duration(milliseconds: (piste.duree * 1000).round())
          : null,
      artUri: _artUri(couverture),
      extras: {kLivre: livre.livre.id, kLivrePiste: piste.rang},
    );
  }

  /// Change la vitesse du livre qui joue (0,5× à 3×).
  Future<void> setVitesseLivre(double vitesse) async {
    _vitesseLivre = vitesse.clamp(0.5, 3.0);
    if (_enLivre) await _player.setSpeed(_vitesseLivre);
    playbackState.add(playbackState.value.copyWith(speed: _player.speed));
  }

  void _appliquerVitesse(MediaItem item) {
    final voulue = item.extras?[kLivre] != null ? _vitesseLivre : 1.0;
    if ((_player.speed - voulue).abs() > 0.001) {
      unawaited(_player.setSpeed(voulue));
    }
  }

  /// Le début du chapitre suivant ([sens] = 1) ou précédent (-1) DANS la
  /// piste qui joue, ou null quand il faut changer de piste. « Précédent »
  /// revient d'abord au début du chapitre en cours (plus de 3 s dedans).
  @visibleForTesting
  Duration? chapitreVoisin(int sens) {
    final piste = mediaItem.value?.extras?[kLivrePiste];
    if (piste is! int) return null;
    final ici = [
      for (final c in _chapitresLivre)
        if (c.piste == piste) c.debut,
    ]..sort();
    if (ici.length < 2) return null;
    final pos = _player.position.inMilliseconds / 1000;
    if (sens > 0) {
      for (final d in ici) {
        if (d > pos + 1) return Duration(milliseconds: (d * 1000).round());
      }
      return null;
    }
    final avant = ici.where((d) => d <= pos - 3).toList();
    if (avant.isEmpty) return pos > 3 ? Duration.zero : null;
    return Duration(milliseconds: (avant.last * 1000).round());
  }

  /// Le chapitre de la position courante (index dans les chapitres du livre).
  int? get chapitreCourant {
    final piste = mediaItem.value?.extras?[kLivrePiste];
    if (piste is! int || _chapitresLivre.isEmpty) return null;
    final pos = _player.position.inMilliseconds / 1000;
    int? trouve;
    for (var i = 0; i < _chapitresLivre.length; i++) {
      final c = _chapitresLivre[i];
      if (c.piste < piste || (c.piste == piste && c.debut <= pos + 0.5)) {
        trouve = i;
      }
    }
    return trouve;
  }

  /// Va à un chapitre du livre qui joue.
  Future<void> allerAuChapitre(LivreChapitre c) async {
    final at = queue.value.indexWhere((i) => i.extras?[kLivrePiste] == c.piste);
    if (at < 0) return;
    final position = Duration(milliseconds: (c.debut * 1000).round());
    if (at == _player.currentIndex) {
      await _player.seek(position);
    } else {
      await _player.seek(position, index: at);
    }
    if (!_player.playing) await play();
  }

  @override
  Future<void> rewind() => _sauter(-kLivreRecul);

  @override
  Future<void> fastForward() => _sauter(kLivreAvance);

  Future<void> _sauter(Duration de) async {
    final total = _player.duration;
    var cible = _player.position + de;
    if (cible < Duration.zero) cible = Duration.zero;
    if (total != null && cible > total - const Duration(seconds: 1)) {
      cible = total - const Duration(seconds: 1);
    }
    await seek(cible);
  }

  /// La fiche d'un épisode de podcast dans la file.
  @visibleForTesting
  MediaItem podcastMediaItem(
    PodcastEpisode e, {
    required String feedUrl,
    required String showTitle,
    String showImage = '',
  }) {
    final art = e.image.isNotEmpty ? e.image : showImage;
    return MediaItem(
      id: e.audioUrl,
      title: e.title,
      artist: showTitle,
      album: 'Podcast',
      duration: e.duration > 0 ? Duration(seconds: e.duration) : null,
      artUri: _artUri(art.isEmpty ? null : art),
      extras: {
        kPodcastEpisode: e.guid,
        kPodcastFeed: feedUrl,
      },
    );
  }

  // ── Le réveil matinal (idée #81) ───────────────────────────────────────────

  /// La sonnerie embarquée dans l'app. Un réveil doit sonner même sans réseau
  /// ni serveur : c'est le seul son de Gullify qui ne vienne pas de la
  /// bibliothèque.
  static const alarmToneAsset = 'asset:///assets/audio/buzz.wav';

  /// Assez de tours pour un quart d'heure de sonnerie. Passé ce délai, un
  /// téléphone oublié cesse de sonner tout seul.
  static const _alarmToneLoops = 350;

  /// Fait sonner la sonnerie, en boucle, par le lecteur principal — service de
  /// premier plan, notification et écran verrouillé compris (idée #57).
  Future<void> playAlarmTone() async {
    _flushPlay();
    await _cancelFade();
    _switchingSource = true;
    final item = MediaItem(
      id: alarmToneAsset,
      title: 'Réveil',
      artist: 'GulliFY',
      extras: const {'alarm': true},
    );
    queue.add([item]);
    mediaItem.add(item);
    await _setSources(_player, [
      // just_audio propose de remplacer LoopingAudioSource par une liste de
      // N fois la même source : ici ce serait 350 entrées de file pour une
      // seule fiche affichée, et la file du lecteur ne collerait plus à celle
      // de l'app (le titre courant se lit par index).
      // ignore: deprecated_member_use
      LoopingAudioSource(
        count: _alarmToneLoops,
        child: AudioSource.uri(Uri.parse(alarmToneAsset)),
      ),
    ]);
    await play();
  }

  /// La montée du réveil : le son entre à volume nul et met [over] à atteindre
  /// le volume plein. À lancer juste après avoir posé la file — c'est un fondu
  /// comme un autre, donc la moindre action (pause, saut, arrêt) le remplace et
  /// rend le volume, plutôt que de laisser la musique en sourdine.
  ///
  /// Ne pas attendre le résultat : la montée dure des minutes.
  Future<void> startWakeFade(Duration over) async {
    if (over <= Duration.zero) return;
    _endFading = false;
    // Plein volume, et non le volume normalisé du titre (idée #108) : un
    // réveil a pour métier de réveiller, pas de se tenir au niveau de la
    // bibliothèque. La musique qui suivra, elle, reprendra le sien.
    _trackVolume = 1;
    // Le jeton d'abord : sans ça, le fondu d'entrée lancé par play() aurait le
    // temps de remonter le volume juste après qu'on l'a mis à zéro.
    final token = ++_fadeToken;
    await _player.setVolume(0);
    if (token != _fadeToken) return;
    // Un pas toutes les deux secondes : sur une montée de plusieurs minutes,
    // les pas de 40 ms du fondu ordinaire feraient des milliers d'appels pour
    // une différence que personne n'entend.
    await _fadeTo(1, over: over, tick: const Duration(seconds: 2));
  }

  // ── Manipulation de la file de lecture ─────────────────────────────────────

  /// Insère juste après la piste en cours.
  Future<void> playNext(Song song) async {
    final item = _toMediaItem(song);
    final index = (_player.currentIndex ?? -1) + 1;
    final q = [...queue.value]..insert(index.clamp(0, queue.value.length), item);
    queue.add(q);
    await _player.insertAudioSource(
      index.clamp(0, q.length - 1),
      AudioSource.uri(Uri.parse(item.id)),
    );
    _primeBuffer();
  }

  /// Lecture automatique (Pour toi) : quand il ne reste plus que
  /// [Autoplay.remainingTrigger] titre après celui qui joue, le serveur
  /// propose la suite — d'après les derniers titres, la séance (un artiste
  /// sauté tout à l'heure recule) et le profil de goûts — et elle s'ajoute au
  /// bout de la file. Sans répétition ni aléatoire (just_audio placerait les
  /// nouveaux titres au hasard dans l'ordre tiré, parfois derrière celui qui
  /// joue).
  ///
  /// Quand la bibliothèque n'a plus rien de proche, le serveur va chercher
  /// ailleurs (serveur 1.21.0) : des artistes proches qu'on n'a pas, joués à
  /// la pièce depuis YouTube Music ou Bandcamp comme dans la recherche. Un
  /// titre d'ailleurs (pré-écoute lancée de la recherche comprise) a donc
  /// lui aussi sa suite, d'après son artiste.
  bool _autoplayBusy = false;

  Future<void> _maybeAutoplay() async {
    final repo = pourToiRepository;
    if (repo == null || !autoplay.enabled || _autoplayBusy || localMode) {
      return;
    }
    final state = playbackState.value;
    if (state.repeatMode != AudioServiceRepeatMode.none ||
        state.shuffleMode != AudioServiceShuffleMode.none) {
      return;
    }
    final q = queue.value;
    final current = _player.currentIndex;
    if (current == null || current >= q.length) return;
    if (q.length - 1 - current > Autoplay.remainingTrigger) return;
    final extras = q[current].extras ?? const <String, dynamic>{};
    final id = extras['songId'];
    final biblio = id is int &&
        id > 0 &&
        extras['filePath'] != null &&
        extras['remote'] != true;
    if (!biblio && ailleursKeyOf(extras) == null) return;

    final joues = q.take(current + 1).toList();
    final graines = <int>[
      for (final item in joues)
        if (item.extras?['songId'] case final int s when s > 0) s,
    ];
    // Les artistes des titres d'ailleurs parmi les trois derniers : la suite
    // part d'eux comme d'un titre de la bibliothèque.
    final artistes = <String>[
      for (final item in joues.skip(joues.length > 3 ? joues.length - 3 : 0))
        if (ailleursKeyOf(item.extras) != null &&
            (item.artist?.trim().isNotEmpty ?? false))
          item.artist!.trim(),
    ];
    final exclus = <int>[
      for (final item in q)
        if (item.extras?['songId'] case final int s when s > 0) s,
    ];
    final exclusAilleurs = <String>[
      for (final item in q)
        if (ailleursKeyOf(item.extras) case final String k) k,
    ];
    // Une radio de titre reste une radio : ses suites en portent le nom.
    final radio = id is int && (_origins[id]?.startsWith('radio') ?? false);
    _autoplayBusy = true;
    try {
      final suite = await repo.suiteMixte(
        graines: graines.length > 3
            ? graines.sublist(graines.length - 3)
            : graines,
        artistes: artistes,
        exclus: exclus,
        exclusAilleurs: exclusAilleurs,
        n: Autoplay.batch,
        radio: radio,
      );
      // La file a changé pendant la demande (autre album lancé) : la suite
      // ne lui va plus.
      final now = queue.value;
      if (suite.isEmpty ||
          now.length != q.length ||
          now.isEmpty ||
          now.first.id != q.first.id) {
        return;
      }
      final recos = <RecoSong>[];
      final items = <MediaItem>[];
      for (final s in suite) {
        if (s.reco case final RecoSong r) {
          if (_sourceUri(r.song).isEmpty) continue;
          recos.add(r);
          items.add(_toMediaItem(r.song));
        } else if (s.ailleurs case final TitreAilleurs a) {
          if (ailleursMediaItem(a) case final MediaItem m) items.add(m);
        }
      }
      tagOrigins(recos);
      if (items.isEmpty) return;
      queue.add([...now, ...items]);
      await _player.addAudioSources(
        [for (final item in items) AudioSource.uri(Uri.parse(item.id))],
      );
      logPlayback('lecture automatique : ${items.length} titres ajoutés');
      _primeBuffer();
    } catch (e) {
      logPlayback('lecture automatique : $e');
    } finally {
      _autoplayBusy = false;
    }
  }

  /// Ajoute en fin de file.
  Future<void> addToQueue(Song song) async {
    final item = _toMediaItem(song);
    queue.add([...queue.value, item]);
    await _player.addAudioSource(AudioSource.uri(Uri.parse(item.id)));
    _primeBuffer();
  }

  Future<void> moveQueueItem(int from, int to) async {
    final q = [...queue.value];
    if (from < 0 || from >= q.length || to < 0 || to >= q.length) return;
    q.insert(to, q.removeAt(from));
    queue.add(q);
    await _player.moveAudioSource(from, to);
    _primeBuffer();
  }

  @override
  Future<void> removeQueueItemAt(int index) async {
    final q = [...queue.value];
    if (index < 0 || index >= q.length) return;
    q.removeAt(index);
    queue.add(q);
    await _player.removeAudioSourceAt(index);
    _primeBuffer();
  }

  /// Vide la file en gardant la piste en cours.
  Future<void> clearQueueExceptCurrent() async {
    final current = _player.currentIndex;
    if (current == null) return;
    final q = queue.value;
    if (current < q.length - 1) {
      await _player.removeAudioSourceRange(current + 1, q.length);
    }
    if (current > 0) {
      await _player.removeAudioSourceRange(0, current);
    }
    queue.add([q[current]]);
    _primeBuffer();
  }

  /// Ferme le lecteur : coupe le son, vide la file et efface la piste en
  /// cours. C'est ce qui fait disparaître le mini-lecteur (et la notification
  /// média avec lui) quand on le balaie vers le bas — `stop()` seul laissait
  /// la fiche en place, donc le mini-lecteur aussi.
  ///
  /// Renvoie de quoi revenir en arrière : la file et l'endroit où elle en
  /// était, à repasser à [restoreQueue].
  Future<({List<MediaItem> queue, int index, Duration position})>
      dismiss() async {
    final closed = (
      queue: queue.value,
      index: _player.currentIndex ?? 0,
      position: _player.position,
    );
    _flushPlay();
    _switchingSource = false;
    await _cancelFade();
    await _player.stop();
    _queueIndex = null;
    _trackedQueue = null;
    queue.add(const []);
    // Plus de file, plus rien à prendre d'avance : le tampon rend le réseau.
    _primeBuffer();
    mediaItem.add(null);
    await super.stop();
    return closed;
  }

  /// Rouvre une file fermée par [dismiss] — l'annulation du balayage, à la
  /// piste et à la seconde près.
  Future<void> restoreQueue(
    List<MediaItem> items, {
    int index = 0,
    Duration position = Duration.zero,
  }) async {
    if (items.isEmpty) return;
    final at = index.clamp(0, items.length - 1);
    _flushPlay();
    await _cancelFade();
    _switchingSource = true;
    queue.add(items);
    mediaItem.add(items[at]);
    await _setSources(_player,
      [for (final item in items) AudioSource.uri(Uri.parse(item.id))],
      initialIndex: at,
      // Une radio n'a pas de position à reprendre : elle est en direct.
      initialPosition: items[at].isLive == true ? Duration.zero : position,
    );
    _primeBuffer();
    await play();
  }

  /// Fondu de fin de piste en cours : le volume est descendu (ou en train de
  /// descendre) parce que le titre se termine, pas parce qu'on met en pause.
  bool _endFading = false;

  /// Marque du fondu en cours. Chaque nouveau fondu la fait avancer, ce qui
  /// abandonne le précédent : deux rampes de volume qui se marchent dessus
  /// laisseraient le lecteur à un volume au hasard.
  int _fadeToken = 0;

  /// Le volume que tient le titre en cours, du début à la fin : celui qui
  /// l'amène au niveau de référence commun à toute la bibliothèque
  /// (idée #108). C'est le « plein volume » de tout ce qui remonte le son —
  /// reprise, retour de fondu de fin, annulation — sans quoi la moindre pause
  /// rendrait au titre les décibels qu'on venait de lui retirer.
  ///
  /// Il se pose à la première note du titre et ne bouge plus : jamais au-dessus
  /// de 1 (un lecteur poussé au-delà sature), jamais sous
  /// [kNormalizeVolumeFloor] (au-delà, on n'égalise plus, on éteint).
  double _trackVolume = 1;

  /// Le volume qu'un titre doit tenir, de sa première à sa dernière note
  /// (idée #108) : celui qui l'amène sur [kNormalizeTargetDb].
  ///
  /// Réglage éteint, le titre joue tel qu'il est gravé. Titre jamais mesuré —
  /// hors ligne, serveur muet —, il garde le volume de celui d'avant : le
  /// poser à plein le ferait passer au-dessus de toute une file normalisée,
  /// c'est-à-dire produirait exactement le saut qu'on corrige.
  double _volumeForSong(int? songId) {
    // La compensation de l'égaliseur (headroomGain) s'ajoute, normalisation ou non.
    // Un titre sans mesure reprend le volume NORMALISÉ d'avant (_normBase), pas
    // _trackVolume : celui-ci contient déjà la compensation, et la remultiplier
    // à chaque titre non mesuré faisait fondre le son titre après titre (avec
    // « Basses +6 dB », moitié moins à chaque piste — inaudible en cinq titres).
    // Un livre n'est pas mesuré : la voix joue telle qu'enregistrée.
    if (_enLivre) return equalizer.headroomGain;
    final measured = fade.normalizes
        ? trackVolumeFor(songId == null ? null : _edges[songId]?.level)
        : null;
    if (measured != null) _normBase = measured;
    final base = fade.normalizes ? (measured ?? _normBase) : 1.0;
    return base * equalizer.headroomGain;
  }

  /// Le dernier volume de normalisation posé, SANS la compensation de
  /// l'égaliseur : ce que reprend un titre qui n'a pas de mesure.
  double _normBase = 1;

  /// Rend au titre en cours le volume que sa gravure lui vaut. Sert deux fois :
  /// quand le réglage bascule (la bascule s'entend tout de suite), et quand la
  /// mesure d'un titre arrive après sa première note — ce qui n'arrive qu'au
  /// tout premier titre d'une session, les suivants étant mesurés d'avance.
  ///
  /// [onlyEarly] limite alors le rattrapage à l'entrée en matière du morceau
  /// ([kNormalizeGrace]) : passé ce délai, mieux vaut un titre au mauvais
  /// volume qu'une marche de volume sous une musique installée (idée #104).
  void _applyNormalization({bool onlyEarly = false}) {
    // Un croisement, une descente de fin : ces passages-là posent eux-mêmes
    // les volumes, on ne leur passe pas devant.
    if (_crossfading || _outgoingBusy || _endFading || _sleepFading) return;
    if (onlyEarly && _player.position > kNormalizeGrace) return;
    final volume = _volumeForSong(_currentSongId);
    if ((volume - _trackVolume).abs() < 0.001) return;
    _trackVolume = volume;
    // À l'arrêt, il n'y a rien à corriger : c'est [play] qui posera le volume.
    if (_player.playing) unawaited(_fadeTo(volume));
  }

  /// Fondu de volume du lecteur courant : reprise, pause et changement de titre
  /// en douceur plutôt qu'à sec. Durée réglée par l'utilisateur (idée #75),
  /// sauf [over] imposé — la fin d'une piste se fond sur ce qu'il en reste,
  /// jamais plus. [curve] donne la forme de la rampe : [FadeCurve.crossing]
  /// pour la montée d'un fondu enchaîné, qui se croise avec la descente du
  /// titre sortant.
  ///
  /// Renvoie sa marque : un appelant qui enchaîne (la pause, après son fondu)
  /// la compare à [_fadeToken] pour savoir si quelqu'un lui a pris la main
  /// entre-temps.
  Future<int> _fadeTo(
    double target, {
    Duration? over,
    FadeCurve curve = FadeCurve.linear,
    Duration tick = kFadeTick,
  }) async {
    final token = ++_fadeToken;
    final player = _player;
    final ramp = fadeRamp(
      from: player.volume,
      to: target,
      over: over ?? fade.duration,
      curve: curve,
      tick: tick,
    );
    final instant = ramp.length <= 1;
    for (final volume in ramp) {
      if (!instant) await Future<void>.delayed(tick);
      // Le lecteur a pu changer sous nos pieds (fondu enchaîné) : la rampe
      // d'avant ne doit surtout pas continuer de pousser le volume de celui
      // qui vient de prendre l'antenne.
      if (token != _fadeToken || !identical(player, _player)) return token;
      await player.setVolume(volume);
    }
    return token;
  }

  /// Coupe court au fondu en cours et rend au titre le volume qui est le sien
  /// — un lecteur laissé à mi-fondu jouerait le titre suivant en sourdine.
  /// Coupe aussi le titre sortant d'un fondu enchaîné : dès qu'on reprend la
  /// main (saut, pause, arrêt), il n'a plus rien à faire dans les oreilles.
  Future<void> _cancelFade() async {
    _fadeToken++;
    _endFading = false;
    await _hushOutgoing();
    if (_player.volume != _trackVolume) {
      await _player.setVolume(_trackVolume);
    }
  }

  /// Fin de piste : descend le volume sur ce qu'il reste du titre, et le
  /// remonte dès qu'on n'est plus dans cette dernière ligne droite (titre
  /// suivant, titre rejoué en boucle, retour en arrière). Piloté par la
  /// position plutôt que par une minuterie : c'est la seule façon de se
  /// rattraper tout seul après un saut ou une reprise.
  void _watchTrackFade(Duration position) {
    final total = _player.duration;
    final live = mediaItem.value?.isLive == true;

    // Le titre suivant, s'il y en a un : c'est lui qui décide entre un vrai
    // croisement (deux titres à la fois) et la simple descente de fin de file.
    // Une descente déjà entamée garde la main jusqu'au bout : c'est le repli
    // quand le croisement n'a pas pu se faire, et le relancer à chaque
    // battement de position ne ferait que le rater de nouveau.
    // Une minuterie d'arrêt en cours ne croise rien : le titre suivant ne doit
    // pas prendre l'antenne.
    // Un livre ne se croise ni ne s'éteint en fin de piste : la phrase suivante
    // commence souvent dès la première seconde du fichier suivant.
    final livre = _enLivre;
    final crossable = fade.fadesTracks &&
        !livre &&
        _hasNextTrack &&
        !_endFading &&
        !_sleepFading &&
        !_stopAfterTrack;
    if (crossable) {
      // La forme du croisement, taillée sur ce que le serveur a mesuré aux
      // bords des deux titres quand il a su le dire (idée #79).
      final plan = _crossfadePlan(total);
      switch (crossfadeAt(
        position: position,
        total: total,
        span: plan.trigger,
        playing: _player.playing,
        live: live,
        hasNext: _hasNextTrack,
        armed: _armedIndex != null,
        running: _crossfading,
      )) {
        case Crossfade.none:
          break;
        case Crossfade.arm:
          unawaited(_armCrossfade());
        case Crossfade.start:
          unawaited(_startCrossfade(plan, total! - position));
        case Crossfade.disarm:
          unawaited(_disarmCrossfade());
      }
    } else if (_armedIndex != null) {
      // Plus rien à croiser (réglage éteint, dernier titre de la file, descente
      // déjà en cours) : le tampon préparé ne sert plus.
      unawaited(_disarmCrossfade());
    }

    switch (trackFadeAt(
      position: position,
      total: total,
      // Un titre qui a un suivant se croise avec lui (le sortant descend sur
      // son propre lecteur, hors du fondu du lecteur courant) : ici on ne
      // s'occupe plus que du dernier titre de la file, qui n'a personne avec
      // qui se croiser et s'éteint donc tout seul.
      fade: _stopAfterTrack
          ? kSleepTrackFade
          : fade.fadesTracks && !crossable && !livre
              ? fade.duration
              : Duration.zero,
      playing: _player.playing,
      live: live,
      fadingOut: _endFading,
    )) {
      case TrackFade.none:
        break;
      case TrackFade.out:
        _endFading = true;
        // Sur ce qu'il reste du titre, pas plus : le fondu doit finir avec
        // lui, pas déborder sur le suivant.
        unawaited(_fadeTo(0, over: total! - position));
      case TrackFade.back:
        _endFading = false;
        unawaited(_fadeTo(_trackVolume));
    }
  }

  /// Nouvelle piste : elle entre en fondu au lieu de démarrer à plein volume,
  /// que la précédente se soit éteinte d'elle-même ou qu'on ait appuyé sur
  /// « suivant ». Sans lecture en cours, il n'y a rien à fondre — c'est
  /// [play] qui s'en chargera.
  void _fadeInNewTrack() {
    // Pendant un fondu enchaîné — ou juste après, pour le titre qu'il vient de
    // mettre à l'antenne : le battement d'index qui l'annonce peut tomber une
    // fois le croisement rendu —, la montée est déjà faite, et à son niveau à
    // lui. La relancer d'ici la ferait repartir de zéro en plein milieu, et
    // reposer le volume effacerait celui qu'on vient tout juste de calculer
    // pour lui (idée #104).
    final crossfaded = _crossfadedIndex == _queueIndex;
    _crossfadedIndex = null;
    if (_crossfading || crossfaded) return;
    // Le titre qui prend l'antenne autrement qu'en croisant (saut, enchaînement
    // sec, nouvelle file) joue au volume que sa gravure lui vaut, et non à
    // celui du titre d'avant (idée #108).
    _trackVolume = _volumeForSong(_currentSongId);
    // À l'arrêt, [play] posera le volume ; en lecture, il faut le poser ici —
    // sans quoi le titre hériterait de celui du précédent.
    if (!_player.playing) return;
    // La descente de la minuterie d'arrêt continue d'un titre à l'autre.
    if (_sleepFading) return;
    if (!fade.fadesTracks || _enLivre) {
      // Fondu enchaîné éteint (ou livre audio) : le volume se pose d'un coup, pour que le titre
      // soit au bon niveau dès sa première note. Au ras d'un changement de
      // piste, une marche de volume ne s'entend pas — ce qui s'entendrait,
      // c'est une demi-seconde de morceau jouée au volume du précédent.
      unawaited(_fadeTo(_trackVolume, over: Duration.zero));
      return;
    }
    _endFading = false;
    unawaited(() async {
      final token = ++_fadeToken;
      await _player.setVolume(0);
      if (token != _fadeToken) return;
      await _fadeTo(_trackVolume);
    }());
  }

  // ────────────────────────────────────────────── le fondu enchaîné (#76) ──

  /// Le lecteur d'à côté : celui qui prépare le titre suivant, puis celui qui
  /// finit de descendre pendant que le suivant monte. Créé au tout premier
  /// croisement — fondu enchaîné éteint, l'app n'allume qu'un seul lecteur,
  /// exactement comme avant.
  AudioPlayer? _spare;

  /// Index du titre chargé d'avance sur [_spare], et la file dans laquelle il
  /// a été choisi (une file remplacée entre-temps le périme).
  int? _armedIndex;
  List<MediaItem>? _armedQueue;

  /// Croisement en cours : les deux titres jouent en même temps.
  bool _crossfading = false;

  /// L'index que le dernier croisement a mis à l'antenne, tant que le battement
  /// d'index qui l'annonce n'est pas passé. Voir [_fadeInNewTrack].
  int? _crossfadedIndex;

  /// Le lecteur d'à côté fait encore du son (il finit sa descente) : on ne lui
  /// charge surtout pas le titre d'après, ça couperait le sortant net.
  bool _outgoingBusy = false;

  /// Marque du titre sortant. L'incrémenter abandonne sa descente : c'est ce
  /// qui le fait taire net quand on saute, met en pause ou arrête.
  int _outgoingToken = 0;

  /// Y a-t-il un titre après celui en cours ? (aléatoire et répétition
  /// compris : c'est just_audio qui sait dans quel ordre il joue.)
  bool get _hasNextTrack {
    final next = _player.nextIndex;
    return next != null && next >= 0 && next < queue.value.length;
  }

  // ─────────────────────────── le croisement intelligent (#79) ──
  //
  // Le serveur mesure les bords des titres (silence de fin, descente
  // naturelle, entrée en matière). L'app les demande dès qu'une piste
  // commence — bien avant d'en avoir besoin — et taille son croisement
  // dessus. Sans réseau, sans serveur ou sur un titre inanalysable, tout
  // retombe sur le croisement à durée fixe de l'idée #76.

  /// Bords mesurés, par id de titre. Une entrée nulle veut dire « demandé,
  /// le serveur n'a rien à en dire » : on ne le redemande pas à chaque piste.
  final _edges = <int, TrackEdges?>{};

  /// Titres dont la mesure est en route (pas deux appels pour le même).
  final _edgesAsked = <int>{};

  int? _songIdAt(int? index) {
    final q = queue.value;
    if (index == null || index < 0 || index >= q.length) return null;
    return q[index].extras?['songId'] as int?;
  }

  /// Demande au serveur les bords du titre en cours et du suivant. Appelé au
  /// changement de piste : la mesure a alors tout le morceau pour arriver.
  void _fetchEdges() {
    final repo = repository;
    if (repo == null || !fade.needsMeasures) return;
    final wanted = <int>[];
    for (final id in [_currentSongId, _songIdAt(_player.nextIndex)]) {
      if (id == null || _edges.containsKey(id)) continue;
      if (_edgesAsked.add(id)) wanted.add(id);
    }
    if (wanted.isEmpty) return;
    unawaited(repo.songTransitions(wanted).then(
      (found) {
        // Un titre absent de la réponse est un titre que le serveur ne sait
        // pas analyser : on le note pour ne plus le redemander.
        for (final id in wanted) {
          _edges[id] = found[id];
        }
        _edgesAsked.removeAll(wanted);
        // La mesure du titre en cours peut arriver après sa première note :
        // on lui pose alors son volume, tant qu'on est encore dans son entrée
        // en matière (idée #108).
        _applyNormalization(onlyEarly: true);
      },
      onError: (Object e) {
        // Hors ligne, ou serveur muet : on réessaiera à la piste suivante.
        _edgesAsked.removeAll(wanted);
      },
    ));
  }

  /// La forme du croisement pour la piste en cours. Le calcul est synchrone —
  /// il tombe à chaque battement de position — et se contente de ce que la
  /// mesure a déjà rapporté.
  CrossfadePlan _crossfadePlan(Duration? total) {
    if (!fade.measuresTracks) {
      return crossfadePlan(fade: fade.duration, total: total);
    }
    final currentId = _currentSongId;
    final nextId = _songIdAt(_player.nextIndex);
    return crossfadePlan(
      fade: fade.duration,
      total: total,
      current: currentId == null ? null : _edges[currentId],
      next: nextId == null ? null : _edges[nextId],
    );
  }

  /// Charge le titre suivant sur le lecteur d'à côté, sans le lancer. Le
  /// tampon a le temps de se remplir : au moment du croisement, il démarre à
  /// la note près au lieu d'arriver en retard.
  Future<void> _armCrossfade() async {
    if (_outgoingBusy) return;
    // Filet de sécurité : si la mesure des bords n'a pas abouti au début du
    // titre (réseau coupé), il reste l'avance de la préparation pour la
    // rattraper avant le croisement.
    _fetchEdges();
    final q = queue.value;
    final next = _player.nextIndex;
    if (next == null || next < 0 || next >= q.length) return;
    if (_armedIndex == next && identical(_armedQueue, q)) return;
    final spare = _spare ??= createGullifyPlayer(use: PlayerUse.streaming);
    _armedIndex = next;
    _armedQueue = q;
    try {
      await spare.setVolume(0);
      await spare.setLoopMode(_player.loopMode);
      await spare.setShuffleModeEnabled(_player.shuffleModeEnabled);
      await spare.setSpeed(_player.speed);
      await _setSources(spare, 
        [for (final item in q) AudioSource.uri(Uri.parse(item.id))],
        initialIndex: next,
        // Le lecteur qui prend l'antenne hérite de l'ordre aléatoire en cours :
        // sans ça, chaque croisement retirerait les titres au sort et on
        // réentendrait ceux déjà joués.
        shuffleOrder: _KeptShuffleOrder(_player.shuffleIndices),
      );
    } catch (e) {
      logPlayback('fondu enchaîné : préparation impossible ($e)');
      _armedIndex = null;
      _armedQueue = null;
    }
  }

  /// Rend le tampon du titre préparé : il ne sera pas joué.
  Future<void> _disarmCrossfade() async {
    if (_armedIndex == null) return;
    _armedIndex = null;
    _armedQueue = null;
    try {
      await _spare?.stop();
    } catch (_) {}
  }

  /// Croise les deux titres : le suivant monte sur le lecteur d'à côté pendant
  /// que celui en cours descend sur le sien. C'est le lecteur entrant qui
  /// devient tout de suite le lecteur courant — fiche, notification, position
  /// et suivi d'écoute suivent ce qui commence, pas ce qui s'efface.
  ///
  /// [plan] donne la forme du croisement (idée #79) et [remaining] ce qu'il
  /// reste vraiment du titre sortant : les rampes ne débordent jamais dessus.
  Future<void> _startCrossfade(CrossfadePlan plan, Duration remaining) async {
    if (_crossfading) return;
    _crossfading = true;
    final over = plan.rise < remaining ? plan.rise : remaining;
    try {
      final q = queue.value;
      final next = _player.nextIndex;
      if (next == null || next < 0 || next >= q.length) return;
      if (_armedIndex != next || !identical(_armedQueue, q)) {
        // Préparation périmée (file changée) ou jamais faite : on charge
        // maintenant. Le titre entrant partira avec un peu de retard, le
        // croisement sera plus court, mais il aura lieu.
        await _armCrossfade();
      }
      final incoming = _spare;
      if (incoming == null || _armedIndex != next) {
        // Rien à croiser : on retombe sur la descente de fin de piste, qui
        // vaut toujours mieux qu'une coupure nette.
        _endFading = true;
        unawaited(_fadeTo(0, over: over));
        return;
      }

      final outgoing = _player;
      // Le volume du titre entrant se lit AVANT l'échange des lecteurs : après,
      // c'est lui le titre courant et l'index de la file a déjà tourné.
      final incomingVolume = _volumeForSong(_songIdAt(next));
      final token = ++_outgoingToken;
      _outgoingBusy = true;
      await incoming.setVolume(0);
      // play() de just_audio ne se résout qu'à l'arrêt du son : ne pas
      // l'attendre, sinon le croisement ne commence jamais.
      unawaited(incoming.play().catchError((Object e) {
        logPlayback('fondu enchaîné : lecture impossible ($e)');
      }));

      // Le titre entrant prend l'antenne : c'est lui qu'on annonce, et c'est
      // sa position que le lecteur affiche.
      _armedIndex = null;
      _armedQueue = null;
      _crossfadedIndex = next;
      _spare = outgoing;
      _player = incoming;
      _endFading = false;
      _listen();

      // Les deux rampes se croisent en se complétant (loi kCrossfadeLaw) :
      // deux droites qui se croisent creuseraient un trou au milieu du passage.
      //
      // Elles se croisent sur la part du croisement où les deux titres
      // s'entendent vraiment : quand le titre entrant a démarré en avance
      // (intro qui met du temps à venir, idée #79), les DEUX attendent
      // d'autant. Le sortant garde son plein volume pendant cette avance — ce
      // n'est pas parce que le suivant s'installe qu'il faut effacer celui qui
      // joue — et l'entrant y reste muet : le faire monter par-dessus
      // additionnerait deux musiques et rendrait le passage plus fort que les
      // titres qu'il relie (idée #91).
      final fall = over < plan.fall ? over : plan.fall;
      final hold = over - fall;
      unawaited(_fadeOutgoing(outgoing, fall, token, after: hold));
      // Le volume où la montée s'arrête est celui que le titre entrant tiendra
      // jusqu'à sa dernière note : rien ne le rattrape après le passage
      // (idée #104).
      await _fadeIncoming(fall, after: hold, volume: incomingVolume);
    } catch (e) {
      logPlayback('fondu enchaîné : abandon ($e)');
    } finally {
      _crossfading = false;
    }
  }

  /// Montée du titre entrant, en miroir exact de la descente du sortant :
  /// même attente, même durée, courbes complémentaires. À chaque instant, les
  /// deux volumes réunis pèsent un seul titre.
  ///
  /// [after] est l'avance donnée au titre entrant pour son entrée en matière
  /// (idée #79) : il la traverse muet, pendant que le sortant tient son
  /// volume. Monter dès la première note d'intro, alors que le titre d'avant
  /// joue encore à fond, faisait enfler le passage sans raison (idée #91).
  ///
  /// [volume] est le volume propre du titre entrant — celui que sa gravure lui
  /// vaut (idée #108, voir [_volumeForSong]). Il devient [_trackVolume] et
  /// plus rien ne le fera bouger jusqu'au prochain titre : le sortant, lui,
  /// descend depuis le sien. Deux titres déjà normalisés se croisent donc à
  /// niveau égal, sans que le passage ait à corriger quoi que ce soit — et
  /// sans que rien ne vienne recouvrir celui qui s'achève.
  ///
  /// Renvoie la marque du fondu, pour que l'appelant sache si la main lui est
  /// restée jusqu'au bout.
  Future<int> _fadeIncoming(
    Duration over, {
    Duration after = Duration.zero,
    double volume = 1,
  }) async {
    if (after > Duration.zero) {
      // Le jeton est pris AVANT l'attente : tout ce qui reprend la main
      // entre-temps (pause, saut, arrêt) le fait avancer, et cette montée
      // renonce plutôt que de repousser le volume dans le dos de l'autre.
      final token = ++_fadeToken;
      await Future<void>.delayed(after);
      if (token != _fadeToken) return token;
    }
    _trackVolume = volume;
    return _fadeTo(_trackVolume, over: over, curve: FadeCurve.crossing);
  }

  /// Descente du titre sortant, sur son propre lecteur, puis extinction. La
  /// descente finit avec le titre : au-delà, le lecteur sortant partirait tout
  /// seul sur la piste suivante de sa file — celle-là même qui joue déjà.
  ///
  /// [after] retarde la descente : le sortant tient son volume pendant que le
  /// titre entrant traverse son intro (idée #79).
  Future<void> _fadeOutgoing(
    AudioPlayer outgoing,
    Duration over,
    int token, {
    Duration after = Duration.zero,
  }) async {
    if (after > Duration.zero) {
      await Future<void>.delayed(after);
      if (token != _outgoingToken) return;
    }
    final ramp = fadeRamp(
      from: outgoing.volume,
      to: 0,
      over: over,
      curve: FadeCurve.crossing,
    );
    for (final volume in ramp) {
      await Future<void>.delayed(kFadeTick);
      if (token != _outgoingToken) return;
      try {
        await outgoing.setVolume(volume);
      } catch (_) {
        break;
      }
    }
    await _hushOutgoing(token);
  }

  /// Fait taire le titre sortant pour de bon et range son lecteur : il devient
  /// le lecteur de réserve du croisement suivant, rangé muet. Ses deux seuls
  /// réemplois — préparation et croisement — lui posent son volume avant de le
  /// faire jouer. Sans [token], c'est une reprise en main (saut, pause,
  /// arrêt) : le sortant se tait tout de suite.
  Future<void> _hushOutgoing([int? token]) async {
    if (token != null && token != _outgoingToken) return;
    if (token == null) _outgoingToken++;
    _outgoingBusy = false;
    final outgoing = _spare;
    if (outgoing == null) return;
    // Le lecteur d'à côté tenait peut-être le titre suivant tout prêt : il
    // s'arrête aussi, et se rechargera de lui-même à l'approche de la fin.
    _armedIndex = null;
    _armedQueue = null;
    try {
      // Muet AVANT l'arrêt, jamais après : quand on reprend la main en plein
      // croisement (saut, pause, arrêt), le sortant joue encore, et rendre le
      // volume à un lecteur qu'on n'a pas fini d'arrêter lui laisserait le
      // temps d'un éclat à plein volume — une augmentation de la chanson qui
      // termine, très exactement (idée #108).
      await outgoing.setVolume(0);
      await outgoing.stop();
    } catch (_) {}
  }

  // ───────────────────────────────────────────────── minuterie d'arrêt ──

  /// Une descente de la minuterie d'arrêt est en cours (durée écoulée).
  bool _sleepFading = false;

  /// « Fin du titre » est armé : le titre en cours s'éteint puis le lecteur
  /// se met en pause, sans laisser le suivant démarrer.
  bool _stopAfterTrack = false;

  /// Appelé quand le lecteur s'est arrêté de lui-même pour la minuterie.
  void Function()? onSleepStop;

  /// Baisse le volume jusqu'à zéro sur [over], puis met en pause.
  Future<void> sleepFadeOutAndPause(Duration over) async {
    _sleepFading = true;
    unawaited(_hushOutgoing());
    await _fadeTo(0, over: over);
    // Quelqu'un a repris la main (lecture, annulation) : on ne coupe pas.
    if (!_sleepFading) return;
    _sleepFading = false;
    await _player.pause();
    _endFading = false;
    await _player.setVolume(_trackVolume);
    onSleepStop?.call();
  }

  /// Arme (ou désarme) l'arrêt à la fin du titre en cours.
  void sleepStopAfterTrack(bool on) {
    _stopAfterTrack = on;
  }

  /// Annule tout ce que la minuterie avait engagé et rend le volume au titre.
  Future<void> sleepCancel() async {
    final wasFading = _sleepFading || _stopAfterTrack;
    _sleepFading = false;
    _stopAfterTrack = false;
    if (wasFading && _player.playing) await _cancelFade();
  }

  void _watchSleepEnd(Duration position) {
    if (!_stopAfterTrack || !_player.playing) return;
    final total = _player.duration;
    if (total == null || total <= Duration.zero) return;
    if (total - position <= const Duration(milliseconds: 300)) _finishSleep();
  }

  void _finishSleep() {
    _stopAfterTrack = false;
    unawaited(_player.pause());
    unawaited(() async {
      await _player.setVolume(_trackVolume);
      _endFading = false;
    }());
    onSleepStop?.call();
  }

  /// Une reprise lancée par un bouton est en cours (voir [play]).
  bool _repriseParBouton = false;

  @override
  Future<void> play() async {
    // Bouton « lecture » du casque, de la montre, de la voiture en Bluetooth
    // ou de la notification, app fermée (3.109.0) : le système réveille l'app
    // et l'appel tombe sur un lecteur vide. Avant, il ne se passait rien ; on
    // reprend maintenant la dernière écoute, comme la carte de l'accueil.
    // Tout ce qui lance une file la pose AVANT d'appeler play() : une file
    // vide ne vient que de l'extérieur.
    if (queue.value.isEmpty && mediaItem.value == null) {
      if (_repriseParBouton) return; // Deux appuis pendant l'attente du serveur.
      _repriseParBouton = true;
      try {
        logAA('lecture sur un lecteur vide : reprise de la dernière écoute');
        await _playResume();
      } finally {
        _repriseParBouton = false;
      }
      return;
    }
    _sleepFading = false;
    _endFading = false;
    final over = fade.duration;
    await _player.setVolume(over > Duration.zero ? 0 : _trackVolume);
    // play() de just_audio ne se résout qu'à la pause/fin — ne pas attendre.
    unawaited(_player.play());
    // Le fondu d'entrée ne se fait pas attendre non plus : il peut durer
    // plusieurs secondes, et tout ce qui lance une file (playSongs, Android
    // Auto) attend cette méthode. Il remonte au volume du titre, pas au plein
    // volume : une reprise ne rend pas les décibels qu'un croisement a retirés
    // (idée #104).
    unawaited(_fadeTo(_trackVolume, over: over));
  }

  @override
  Future<void> pause() async {
    // Pause en plein croisement : le titre sortant se tait tout de suite, le
    // titre courant descend comme d'habitude. Deux titres qui continueraient
    // de jouer pendant qu'on demande le silence, c'est le contraire d'une pause.
    unawaited(_hushOutgoing());
    final token = await _fadeTo(0);
    // Reprise de la lecture pendant le fondu de sortie : la pause n'a plus
    // lieu d'être, quelqu'un a repris la main sur le volume.
    if (token != _fadeToken) return;
    await _player.pause();
    _endFading = false;
    await _player.setVolume(_trackVolume);
  }

  @override
  Future<void> seek(Duration position) async {
    if (_endFading || _outgoingBusy) await _cancelFade();
    await _player.seek(position);
  }

  @override
  Future<void> skipToNext() async {
    if (_trackedSongId != null) _skipRequested = true;
    if (_endFading || _outgoingBusy) await _cancelFade();
    final chapitre = _enLivre ? chapitreVoisin(1) : null;
    if (chapitre != null) return _player.seek(chapitre);
    await _player.seekToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_endFading || _outgoingBusy) await _cancelFade();
    final chapitre = _enLivre ? chapitreVoisin(-1) : null;
    if (chapitre != null) return _player.seek(chapitre);
    if (_player.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
    } else {
      await _player.seekToPrevious();
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (_trackedSongId != null && index != _player.currentIndex) {
      _skipRequested = true;
    }
    if (_endFading || _outgoingBusy) await _cancelFade();
    await _player.seek(Duration.zero, index: index);
    await play();
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;
    if (enabled) await _player.shuffle();
    await _player.setShuffleModeEnabled(enabled);
    playbackState.add(playbackState.value.copyWith(shuffleMode: shuffleMode));
    _primeBuffer();
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    await _player.setLoopMode(switch (repeatMode) {
      AudioServiceRepeatMode.one => LoopMode.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group =>
        LoopMode.all,
      AudioServiceRepeatMode.none => LoopMode.off,
    });
    playbackState.add(playbackState.value.copyWith(repeatMode: repeatMode));
    _primeBuffer();
  }

  @override
  Future<void> stop() async {
    _flushPlay();
    _switchingSource = false;
    // La mise à niveau d'un croisement ne survit pas à l'arrêt : ce qui
    // repartira n'aura personne à égaler.
    _trackVolume = 1;
    _normBase = 1;
    await _cancelFade();
    await _player.stop();
    await super.stop();
  }

  // ── Media browser tree (Android Auto) ──────────────────────────────────────

  /// Les extras d'un élément NAVIGABLE décrivent comment la voiture doit
  /// présenter SES ENFANTS. Deux indications cohabitent dans un même écran —
  /// une pour ce qui se navigue, une pour ce qui se joue —, et c'est ce qui
  /// permet à l'accueil d'aligner des raccourcis en liste au-dessus de
  /// pochettes en grille.
  static const enfantsEnGrille = <String, dynamic>{
    AndroidContentStyle.browsableHintKey: AndroidContentStyle.gridItemHintValue,
    AndroidContentStyle.playableHintKey: AndroidContentStyle.listItemHintValue,
  };

  /// Le titre de section d'un élément. Tous ceux d'une même section portent
  /// exactement la même chaîne et se suivent dans la liste : c'est à ces deux
  /// conditions que la voiture dessine un écran à sections plutôt qu'une liste
  /// plate. C'est le seul moyen d'empiler plusieurs rubriques sans ouvrir un
  /// sous-menu par rubrique.
  static const titreDeSection =
      'android.media.browse.CONTENT_STYLE_GROUP_TITLE_HINT';

  static const sectionReprendre = 'Reprendre';
  static const sectionRoute = 'Pour la route';
  static const sectionPourToi = 'Pour toi';
  static const sectionNouveautes = 'Nouveautés';

  static Map<String, dynamic> _dansLaSection(
    String titre, [
    Map<String, dynamic> autres = const {},
  ]) =>
      {titreDeSection: titre, ...autres};

  /// L'état d'écoute d'un élément, tel que la voiture le dessine : une barre
  /// de progression sous la vignette, ou la mention « écouté ».
  ///
  /// Deux générations de clés cohabitent selon les autoradios — l'ancienne
  /// (`android.media.extra`) et celle d'androidx. On envoie les deux : un
  /// extra ignoré ne coûte rien, une barre manquante se voit.
  static Map<String, dynamic> etatDEcoute({
    required bool termine,
    required double progression,
  }) {
    final etat = termine ? 2 : (progression > 0 ? 1 : 0);
    return {
      'android.media.extra.PLAYBACK_STATUS': etat,
      'androidx.media.MediaItem.Extras.COMPLETION_STATUS': etat,
      if (!termine && progression > 0)
        'androidx.media.MediaItem.Extras.COMPLETION_PERCENTAGE': progression,
    };
  }

  MediaItem _browsableAlbum(int id, String name, String? artist, String? art) =>
      MediaItem(
        id: BrowseIds.album(id),
        title: name,
        artist: artist,
        artUri: _artUri(art),
        playable: false,
      );

  /// Entrées « Tout lire » / « Aléatoire » en tête d'une liste de pistes.
  List<MediaItem> _playAllItems(
    String prefix, {
    String playLabel = 'Tout lire',
    String shuffleLabel = 'Lecture aléatoire',
  }) =>
      [
        MediaItem(id: '${prefix}_PLAY', title: playLabel, playable: true),
        MediaItem(
          id: '${prefix}_SHUFFLE',
          title: shuffleLabel,
          playable: true,
        ),
      ];

  // Les pochettes/images s'affichent sur les tuiles de navigation (albums,
  // artistes). Sur les listes de pistes complètes (album, playlist, favoris,
  // populaires, derniers joués), on n'ajoute PAS de pochette par piste : c'est
  // redondant (même album) et lourd à charger sur de longues listes en voiture.
  List<MediaItem> _trackItems(String prefix, List<Song> songs) => [
        for (final (i, s) in songs.indexed)
          MediaItem(
            id: '${prefix}_TRACK_$i',
            title: s.title,
            artist: s.artistName,
            album: s.albumName,
            duration: Duration(seconds: s.duration),
            playable: true,
          ),
      ];

  /// Au lancement par Android Auto (téléphone verrouillé), la restauration
  /// de session prend quelques secondes : on attend le repository plutôt
  /// que de répondre « vide » (AA ne re-demande pas).
  Future<LibraryRepository?> _awaitRepository({Duration? timeout}) async {
    // Attend jusqu'à ~25 s que la session soit restaurée (lancement voiture
    // sans écran : l'auth se restaure de façon asynchrone). Quand on a de quoi
    // répondre sans elle (des téléchargements), on abrège : mieux vaut une
    // liste jouable tout de suite qu'un écran vide au bout d'une demi-minute.
    const step = Duration(milliseconds: 250);
    final steps = (timeout ?? const Duration(seconds: 25)).inMilliseconds ~/
        step.inMilliseconds;
    for (var i = 0; i < steps && repository == null; i++) {
      await Future<void>.delayed(step);
    }
    if (repository == null) logAA('repository TOUJOURS absent après attente');
    return repository;
  }

  @override
  Future<List<MediaItem>> getChildren(
    String parentMediaId, [
    Map<String, dynamic>? options,
  ]) async {
    logAA('getChildren($parentMediaId)');
    // La racine de reprise, demandée à part par Android Auto au démarrage :
    // elle ne descend jamais au serveur (elle est posée avant la session, et
    // souvent sans réseau) et ne doit JAMAIS repartir vide — c'était là
    // l'« Impossible de charger votre sélection » de l'écran d'accueil de la
    // voiture (idée #103).
    if (parentMediaId == BrowseIds.resumeRoot) {
      final items = await _resumeRoot();
      logAA('→ ${items.length} item de reprise : ${items.first.title}');
      return items;
    }

    // Mode « dossier local » ou serveur ? Tant que la question n'est pas
    // tranchée, répondre serait répondre à côté : la voiture garde le menu
    // qu'on lui donne (idée #115).
    await _awaitLocalMode();
    final local = _localCategory(parentMediaId);
    if (local != null) {
      logAA('→ ${local.length} items (dossier local)');
      return local;
    }

    // L'accueil tient dans un seul écran, et doit paraître même sans session :
    // ses raccourcis ne demandent rien au disque ni au réseau, et ce qui vient
    // du serveur s'y ajoute sans jamais pouvoir le vider.
    if (parentMediaId == BrowseIds.home) {
      final items = await _accueil();
      logAA('→ ${items.length} items (accueil)');
      return items;
    }

    // Les écrans qui ne demandent rien au serveur (racine, onglets, titres
    // téléchargés) répondent tout de suite, même sans session : c'est ce qui
    // reste navigable dans la voiture quand il n'y a pas de réseau.
    final offline = _offlineCategory(parentMediaId);
    if (offline != null) {
      logAA('→ ${offline.length} items (sans réseau)');
      return offline;
    }

    // « Réessayer » : l'utilisateur redemande la catégorie tout de suite. On
    // rejoue la session puis le chargement ; si ça marche, on renvoie
    // directement le contenu (et on prévient Android Auto pour l'écran
    // précédent), sinon on repropose le repli hors ligne.
    if (parentMediaId.startsWith('RETRY_')) {
      final parent = parentMediaId.substring('RETRY_'.length);
      final items = await _retryNow(parent);
      if (items != null) return items;
      return await _repliGarde(parent) ?? _offlineFallback(parent);
    }

    try {
      final repo = await _awaitRepository(
        timeout: downloads.isEmpty ? null : const Duration(seconds: 6),
      );
      if (repo == null) {
        logAA('→ repli hors ligne (pas de repository)');
        _scheduleReload(parentMediaId);
        return _offlineFallback(parentMediaId);
      }
      final items = await _getCategory(parentMediaId, repo);
      logAA('→ ${items.length} items');
      return items;
    } catch (e) {
      // Pas de signal (le fetch réseau lève) : on ne renvoie plus vide — un
      // écran vide, Android Auto le garde tel quel (il ne re-demande pas), et
      // c'est le « Aucune sélection » qui ne s'en va jamais. On sert les
      // téléchargements, jouables sans réseau, plus un « Réessayer », et on
      // relance en arrière-plan jusqu'au retour du signal.
      logAA('ERREUR getChildren: $e');
      _scheduleReload(parentMediaId);
      return await _repliGarde(parentMediaId) ?? _offlineFallback(parentMediaId);
    }
  }

  /// Le menu d'avant la coupure, avec « Actualiser » en tête — ou `null` si
  /// cette catégorie n'a jamais été chargée.
  Future<List<MediaItem>?> _repliGarde(String parentMediaId) async {
    final garde = await menus.lire(parentMediaId);
    if (garde == null) return null;
    logAA('→ ${garde.length} items gardés (hors réseau)');
    return [_actualiserItem(parentMediaId), ...garde];
  }

  /// « Actualiser » : recharge la catégorie tout de suite (le réessai
  /// automatique continue de toute façon en arrière-plan).
  MediaItem _actualiserItem(String parentMediaId, {Map<String, dynamic>? extras}) =>
      MediaItem(
        id: BrowseIds.retry(parentMediaId),
        title: 'Actualiser',
        artist: 'Hors réseau — se recharge tout seul au retour du signal',
        playable: false,
        extras: extras,
      );

  // ── La racine de reprise (idée #103) ───────────────────────────────────────

  /// Ce qu'on écoutait en dernier, la position vivante du lecteur ayant le
  /// dernier mot : tant que l'app tourne, elle en sait plus que le disque, qui
  /// n'est écrit qu'aux changements de piste et aux pauses.
  Future<ResumePoint?> _resumePoint() async {
    final point = await resume.load();
    if (point == null) return null;
    final live = _player.position;
    final playing = queue.value.isNotEmpty &&
        mediaItem.value?.extras?['songId'] == point.song.id;
    return playing && live > Duration.zero ? point.at(live) : point;
  }

  /// L'unique élément de la racine « recent ». Android Auto y attend un titre
  /// jouable ; une liste vide, et l'accueil de la voiture affiche « Impossible
  /// de charger votre sélection ». Tant qu'on n'a jamais rien écouté, on
  /// propose donc de quoi lancer la musique plutôt que rien.
  Future<List<MediaItem>> _resumeRoot() async {
    final point = await _resumePoint();
    if (point == null) {
      return const [
        MediaItem(
          id: 'ALL_SHUFFLE',
          title: 'Lecture aléatoire',
          playable: true,
        ),
      ];
    }
    final s = point.song;
    final progress = point.progress;
    return [
      MediaItem(
        id: BrowseIds.resume,
        title: s.title,
        artist: s.artistName,
        album: s.albumName,
        duration: Duration(seconds: s.duration),
        artUri: _artUri(s.artworkUrl),
        playable: true,
        // La vignette porte la barre de progression là où on s'était arrêté.
        extras: etatDEcoute(termine: false, progression: progress),
      ),
    ];
  }

  /// Ce qu'on écoutait, pour la carte « Reprendre ta musique » de l'accueil
  /// du téléphone et du web (3.108.0).
  Future<ResumePoint?> pointDeReprise() => _resumePoint();

  /// La carte « Reprendre ta musique » : la même reprise qu'Android Auto.
  /// `false` quand rien n'a pu repartir (pas de session, titre absent).
  Future<bool> reprendreMusique() => _playResume();

  /// Reprise depuis Android Auto ou l'accueil : la file telle qu'on l'avait
  /// laissée, à la piste et à la seconde près.
  Future<bool> _playResume() async {
    final point = await _resumePoint();
    if (point == null) {
      logAA('reprise : rien à reprendre');
      return false;
    }
    // Un titre téléchargé se joue sans réseau ni session ; les autres ont
    // besoin du dépôt, qui met quelques secondes à revenir au démarrage.
    if (_fileFor(point.song.id) == null) {
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.loading,
        playing: false,
      ));
      // En mode local, ce qui manque n'est pas une session mais le dossier :
      // l'attendre, plutôt que d'attendre un serveur qui ne viendra pas
      // (idée #115).
      await _awaitLocalMode();
      if (localMode) {
        if (_fileFor(point.song.id) == null) {
          logAA('reprise : ce titre n\'est pas dans le dossier');
          playbackState.add(playbackState.value.copyWith(
            processingState: AudioProcessingState.idle,
          ));
          return false;
        }
      } else if (await _awaitRepository() == null) {
        logAA('reprise : pas de session');
        playbackState.add(playbackState.value.copyWith(
          processingState: AudioProcessingState.idle,
        ));
        return false;
      }
    }
    logAA('reprise : « ${point.song.title} » à ${_fmtPos(point.position)}');
    await playSongs(
      point.songs,
      startIndex: point.index,
      startPosition: point.position,
    );
    // playSongs écarte en silence une file sans aucune source jouable.
    return queue.value.isNotEmpty;
  }

  /// Les catégories servies sans le moindre aller-réseau. `null` pour les
  /// autres, qui ont besoin du dépôt.
  List<MediaItem>? _offlineCategory(String parentMediaId) {
    switch (parentMediaId) {
      // Quatre portes, et pas cinq : la voiture annonce dans ses « root
      // hints » combien d'entrées elle veut à la racine (quatre par défaut),
      // et ce qui dépasse est écarté ou enfoui. Favoris était la cinquième —
      // probablement invisible, et déjà présente dans Bibliothèque.
      case BrowseIds.root:
        return const [
          MediaItem(id: BrowseIds.home, title: 'Accueil', playable: false,
              extras: enfantsEnGrille),
          MediaItem(id: BrowseIds.library, title: 'Bibliothèque',
              playable: false),
          MediaItem(id: BrowseIds.podcasts, title: 'Balados', playable: false,
              extras: enfantsEnGrille),
          MediaItem(id: BrowseIds.radios, title: 'Radios', playable: false),
        ];
      case BrowseIds.library:
      case BrowseIds.downloads:
        return _staticCategory(parentMediaId);
    }
    return null;
  }

  // ── Le dossier local dans la voiture (idées #114, #115) ──────────────────

  /// L'arbre Android Auto du mode « dossier local ». Le dossier s'y parcourt
  /// comme la bibliothèque d'un serveur — artistes, albums, titres —, et les
  /// téléchargements gardent leur place : ils se jouent eux aussi sans réseau.
  ///
  /// Rien ici ne descend au serveur ni n'attend de session : en mode local, il
  /// n'y en a pas, et c'est justement l'attente qui faisait chercher la
  /// voiture sans fin (idée #115). `null` quand on n'est pas dans ce mode.
  List<MediaItem>? _localCategory(String parentMediaId) {
    if (!localMode) return null;
    // Les téléchargements se servent pareil dans les deux modes.
    if (parentMediaId.startsWith(BrowseIds.downloads)) {
      return _staticCategory(parentMediaId) ?? const [];
    }

    switch (parentMediaId) {
      case BrowseIds.root:
        return _localRoot();

      case BrowseIds.localArtists:
        if (localArtists.isEmpty) return _localRoot();
        return [
          ..._playAllItems('LOCAL_ALL', playLabel: 'Tout lire'),
          for (final a in localArtists)
            MediaItem(
              id: BrowseIds.localArtist(a.id),
              title: a.name,
              artUri: _artUri(a.artworkPath),
              playable: false,
            ),
        ];

      case BrowseIds.localAlbums:
        if (localAlbums.isEmpty) return _localRoot();
        return [
          ..._playAllItems('LOCAL_ALL', playLabel: 'Tout lire'),
          for (final a in localAlbums)
            MediaItem(
              id: BrowseIds.localAlbum(a.id),
              title: a.name,
              artist: a.artist,
              artUri: _artUri(a.artworkPath),
              playable: false,
            ),
        ];

      case BrowseIds.localSongs:
        if (localSongs.isEmpty) return _localRoot();
        return [
          ..._playAllItems('LOCAL_ALL', playLabel: 'Tout lire'),
          if (downloads.isNotEmpty)
            const MediaItem(
              id: BrowseIds.downloads,
              title: 'Téléchargements',
              playable: false,
            ),
          ..._trackItems('LOCAL_ALL', localSongs),
        ];
    }

    final album = _localAlbumOf(parentMediaId);
    if (album != null) {
      return [
        ..._playAllItems(
          BrowseIds.localAlbum(album.id),
          playLabel: "Lire l'album",
        ),
        ..._trackItems(BrowseIds.localAlbum(album.id), album.songs),
      ];
    }

    final artist = _localArtistOf(parentMediaId);
    if (artist != null) {
      return [
        ..._playAllItems(BrowseIds.localArtist(artist.id)),
        for (final a in artist.albums)
          MediaItem(
            id: BrowseIds.localAlbum(a.id),
            title: a.name,
            artist: a.artist,
            artUri: _artUri(a.artworkPath),
            playable: false,
          ),
      ];
    }

    // Un identifiant du serveur demandé en mode local (menu resté affiché
    // d'un mode à l'autre) : plutôt qu'une attente sans objet, ce qu'il y a
    // vraiment à écouter.
    logAA('« $parentMediaId » n\'existe pas sans serveur → racine locale');
    return _localRoot();
  }

  /// La racine du mode local. Elle ne repart JAMAIS vide : une liste vide,
  /// Android Auto la garde telle quelle.
  ///
  /// Quatre entrées au plus, ici aussi : les téléchargements faisaient la
  /// cinquième, hors du cadre que la voiture annonce. Ils passent en tête des
  /// Titres — dossier local et titres descendus sont tous des fichiers du
  /// téléphone.
  List<MediaItem> _localRoot() => [
        if (localSongs.isNotEmpty) ...[
          const MediaItem(
            id: 'LOCAL_ALL_SHUFFLE',
            title: 'Lecture aléatoire',
            playable: true,
          ),
          const MediaItem(
            id: BrowseIds.localArtists,
            title: 'Artistes',
            playable: false,
            extras: enfantsEnGrille,
          ),
          const MediaItem(
            id: BrowseIds.localAlbums,
            title: 'Albums',
            playable: false,
            extras: enfantsEnGrille,
          ),
          const MediaItem(
            id: BrowseIds.localSongs,
            title: 'Titres',
            playable: false,
          ),
        ],
        // Dossier vide mais des titres descendus : ils sont tout ce qu'il y a
        // à écouter, ils prennent la racine.
        if (localSongs.isEmpty && downloads.isNotEmpty)
          const MediaItem(
            id: BrowseIds.downloads,
            title: 'Téléchargements',
            playable: false,
          ),
        if (localSongs.isEmpty && downloads.isEmpty)
          const MediaItem(
            id: 'LOCAL_EMPTY',
            title: 'Dossier local vide',
            artist: 'Ouvre Gullify sur le téléphone pour parcourir le dossier',
            playable: false,
          ),
      ];

  LocalBrowseAlbum? _localAlbumOf(String mediaId) {
    final m = RegExp(r'^LOCAL_ALBUM_(\d+)$').firstMatch(mediaId);
    if (m == null) return null;
    final id = int.parse(m.group(1)!);
    return localAlbums.where((a) => a.id == id).firstOrNull;
  }

  LocalBrowseArtist? _localArtistOf(String mediaId) {
    final m = RegExp(r'^LOCAL_ARTIST_(\d+)$').firstMatch(mediaId);
    if (m == null) return null;
    final id = int.parse(m.group(1)!);
    return localArtists.where((a) => a.id == id).firstOrNull;
  }

  /// Les titres du dossier qui répondent à [query] : le titre, l'album ou
  /// l'interprète, sans casse ni accents — « etienne » doit trouver Étienne,
  /// surtout dicté au volant.
  List<Song> searchLocal(String query) {
    final q = _foldSearch(query);
    if (q.isEmpty) return const [];
    bool hit(String? s) => s != null && _foldSearch(s).contains(q);
    return [
      for (final s in localSongs)
        if (hit(s.title) || hit(s.artistName) || hit(s.albumName)) s,
    ];
  }

  static String _foldSearch(String s) {
    const from = 'àáâãäåèéêëìíîïòóôõöùúûüçñÿ';
    const to = 'aaaaaaeeeeiiiiooooouuuucny';
    final out = StringBuffer();
    for (final c in s.toLowerCase().codeUnits) {
      final i = from.codeUnits.indexOf(c);
      out.writeCharCode(i >= 0 ? to.codeUnitAt(i) : c);
    }
    return out.toString().trim();
  }

  /// Joue un identifiant du dossier local. `false` s'il n'en relevait pas :
  /// c'est alors au serveur de répondre.
  Future<bool> _playLocal(String mediaId) async {
    // La lecture aléatoire posée par la racine de reprise quand on n'a encore
    // rien écouté : en mode local, elle mélange le dossier.
    final id = (localMode && mediaId == 'ALL_SHUFFLE')
        ? 'LOCAL_ALL_SHUFFLE'
        : mediaId;
    if (!id.startsWith('LOCAL_')) return false;

    final m = RegExp(
      r'^LOCAL_(?:ALL|ALBUM_(\d+)|ARTIST_(\d+)|SEARCH)'
      r'_(PLAY|SHUFFLE|TRACK_(\d+))$',
    ).firstMatch(id);
    if (m == null) {
      logAA('→ identifiant local non jouable');
      return true;
    }

    final List<Song> songs;
    if (m.group(1) != null) {
      songs = _localAlbumOf('LOCAL_ALBUM_${m.group(1)}')?.songs ?? const [];
    } else if (m.group(2) != null) {
      songs = _localArtistOf('LOCAL_ARTIST_${m.group(2)}')?.songs ?? const [];
    } else if (id.startsWith('LOCAL_SEARCH')) {
      songs = _localSearchCache;
    } else {
      songs = localSongs;
    }
    if (songs.isEmpty) {
      logAA('→ aucun titre local à jouer');
      return true;
    }

    final action = m.group(3)!;
    if (action == 'SHUFFLE') {
      await playSongs(songs.toList()..shuffle());
    } else if (m.group(4) != null) {
      final index = int.parse(m.group(4)!).clamp(0, songs.length - 1);
      await playSongs(songs, startIndex: index);
    } else {
      await playSongs(songs);
    }
    return true;
  }

  /// Les derniers résultats de recherche locale, pour que le titre touché
  /// lance la liste entière.
  List<Song> _localSearchCache = const [];

  /// Ce qu'on affiche quand une catégorie n'a pas pu se charger : de quoi
  /// réessayer à la main, et les titres téléchargés — comme YouTube Music, qui
  /// ne montre plus que le local hors ligne et se recomplète tout seul ensuite.
  List<MediaItem> _offlineFallback(String parentMediaId) {
    final local = downloads;
    return [
      MediaItem(
        id: BrowseIds.retry(parentMediaId),
        title: 'Réessayer',
        artist: 'Hors réseau — nouvelle tentative automatique en cours',
        playable: false,
      ),
      if (local.isNotEmpty) ...[
        ..._playAllItems('DOWNLOADS', playLabel: 'Lire les téléchargements'),
        ..._trackItems('DOWNLOADS', local),
      ],
    ];
  }

  /// Réessai immédiat d'une catégorie : session puis chargement. Renvoie les
  /// items en cas de réussite, `null` si c'est encore hors ligne.
  Future<List<MediaItem>?> _retryNow(String parentMediaId) async {
    logAA('réessai demandé : $parentMediaId');
    try {
      await onRetrySession?.call();
    } catch (e) {
      logAA('réessai session échoué : $e');
    }
    final repo = repository;
    if (repo == null) {
      _scheduleReload(parentMediaId);
      return null;
    }
    try {
      final items = await _getCategory(parentMediaId, repo);
      logAA('réessai $parentMediaId réussi → ${items.length} items');
      _notifyChildrenChanged(parentMediaId);
      return items;
    } catch (e) {
      logAA('réessai $parentMediaId échoué : $e');
      _scheduleReload(parentMediaId);
      return null;
    }
  }

  /// Demande à Android Auto de recharger une catégorie : sans ça, il garde
  /// l'écran qu'il a — y compris vide.
  void _notifyChildrenChanged(String parentMediaId) {
    // ignore: deprecated_member_use
    unawaited(AudioServiceBackground.notifyChildrenChanged(parentMediaId)
        .catchError((Object e) => logAA('notifyChildrenChanged: $e')));
  }

  /// Un chargement de catégorie a échoué (hors ligne). On réessaie en
  /// arrière-plan avec un intervalle croissant ; dès qu'un essai aboutit, on
  /// prévient Android Auto que les enfants ont changé pour qu'il rappelle
  /// [getChildren] et remplace « Aucun élément » par la vraie liste (au lieu
  /// de rester figé, faute de nouvelle demande spontanée). Miroir du
  /// comportement de YouTube Music qui se recomplète au retour du signal.
  void _scheduleReload(String parentMediaId) {
    if (parentMediaId == BrowseIds.root) return;
    if (parentMediaId.startsWith('RETRY_')) return;
    if (!_reloading.add(parentMediaId)) return; // réessai déjà en cours
    unawaited(() async {
      // On n'abandonne plus au bout de six essais : un trajet sans réseau dure
      // plus longtemps que deux minutes, et la catégorie doit se remplir toute
      // seule à la première barre de signal retrouvée. L'attente plafonne à une
      // minute, et la boucle s'arrête à la réussite (ou au bout de ~2 h).
      for (var i = 0; i < _maxReloadAttempts; i++) {
        await Future<void>.delayed(reloadDelays[
            i < reloadDelays.length ? i : reloadDelays.length - 1]);
        var repo = repository;
        if (repo == null) {
          // Session jamais restaurée (démarrage sans réseau) : sans ça, la
          // boucle tournerait pour rien jusqu'au bout.
          try {
            await onRetrySession?.call();
          } catch (_) {}
          repo = repository;
          if (repo == null) continue;
        }
        try {
          await _getCategory(parentMediaId, repo);
        } catch (e) {
          logAA('réessai $parentMediaId échoué: $e');
          continue; // toujours hors ligne : essai suivant
        }
        logAA('réessai $parentMediaId réussi → rechargement Android Auto');
        // Demande à Android Auto de recharger cette catégorie.
        _notifyChildrenChanged(parentMediaId);
        // La session peut être restée « hors ligne » alors que le réseau est
        // revenu : on la reprend pour que l'app retrouve son utilisateur.
        try {
          await onRetrySession?.call();
        } catch (_) {}
        break;
      }
      _reloading.remove(parentMediaId);
    }());
  }

  /// Attentes successives entre deux réessais (la dernière se répète).
  /// Modifiable par les tests, qui n'ont pas une minute à perdre.
  @visibleForTesting
  List<Duration> reloadDelays = const [
    Duration(seconds: 3),
    Duration(seconds: 6),
    Duration(seconds: 12),
    Duration(seconds: 20),
    Duration(seconds: 30),
    Duration(seconds: 60),
  ];

  static const _maxReloadAttempts = 120;

  /// Attente entre deux essais pour lancer un mix (modifiable par les essais).
  @visibleForTesting
  Duration rayonReessai = const Duration(seconds: 2);

  // ── L'accueil : un écran, quatre sections ────────────────────────────────
  //
  // « Pour la route » ne demande rien, « Pour toi » (mix, découvertes) et
  // « Nouveautés » viennent du serveur, « Reprendre » se lit sur le disque.
  // Les quatre arrivent dans cet ordre —
  // les actions rapides en haut, l'historique dessous (demande de Maxime) —, et
  // chaque élément porte le nom de sa section : la voiture en fait alors un
  // seul écran. C'est ce qui remplace l'accueil d'avant, qui était un menu
  // vers d'autres menus — trois taps avant la moindre note.

  /// Combien de temps l'accueil attend la session avant de se montrer
  /// incomplet. Les autres catégories patientent jusqu'à vingt-cinq secondes,
  /// faute de pouvoir dire quoi que ce soit sans elle ; l'accueil, lui, a
  /// toujours ses raccourcis à offrir. Deux secondes suffisent à éviter un
  /// écran qui se complète sous les yeux au démarrage à chaud ; au-delà, mieux
  /// vaut quelque chose à toucher tout de suite.
  @visibleForTesting
  Duration accueilAttente = const Duration(seconds: 2);

  /// L'accueil tel qu'on peut le servir à cet instant.
  Future<List<MediaItem>> _accueil() async {
    final point = await _resumePoint();
    final repo = await _awaitRepository(timeout: accueilAttente);
    if (repo != null) {
      try {
        return await _getCategory(BrowseIds.home, repo);
      } catch (e) {
        logAA('accueil incomplet ($e)');
      }
    }
    // Pas de session, ou le serveur n'a pas répondu : on ne renvoie SURTOUT
    // pas le repli « Réessayer » des autres catégories. L'accueil d'avant la
    // coupure revient tel quel (mix compris) ; à défaut, les raccourcis. Il se
    // recomplète de lui-même, et « Actualiser » le force.
    _scheduleReload(BrowseIds.home);
    final actualiser =
        _actualiserItem(BrowseIds.home, extras: _dansLaSection(sectionRoute));
    final garde = repo != null ? await menus.lire(BrowseIds.home) : null;
    if (garde != null) {
      logAA('→ accueil gardé (${garde.length} items)');
      final route = garde.where((m) => _section(m) == sectionRoute).toList();
      final reste = garde.where((m) => _section(m) != sectionRoute);
      return [
        ...route,
        actualiser,
        for (final m in reste)
          // La reprise du disque est plus fraîche que celle du menu gardé.
          if (m.id == BrowseIds.resume && point != null) _repriseItem(point)
          else if (m.id != BrowseIds.resume) m,
      ];
    }
    return [
      ..._pourLaRoute(),
      if (repo != null) actualiser,
      if (point != null) _repriseItem(point),
    ];
  }

  static String? _section(MediaItem m) =>
      m.extras?[titreDeSection] as String?;

  Future<List<MediaItem>> _accueilComplet(
    LibraryRepository repo,
    ResumePoint? point,
  ) async {
    // Les mêmes titres que « Derniers joués », et le même cache : toucher
    // l'un des trois de l'accueil pose la file entière, à la bonne piste.
    final derniers = await repo.recentSongs(limit: 50);
    _recentPlaysCache = derniers;
    final nouveautes = await repo.recentAlbums();
    // Pour toi : un serveur d'avant (sans pour-toi.php) ou une analyse pas
    // encore faite ne doit jamais faire tomber l'accueil.
    List<MediaItem> pourToi;
    try {
      pourToi = await _pourToiItems();
      menus.retenir(_cleCachePourToi, pourToi);
    } catch (e) {
      // Le serveur a tardé ou la connexion a sauté : les mix d'avant restent à
      // l'écran, et la section se rafraîchit d'elle-même dès qu'il répond.
      logAA('pour toi indisponible ($e) : section gardée');
      pourToi = await menus.lire(_cleCachePourToi) ?? const <MediaItem>[];
      _rechargerPourToi();
    }
    // Le titre qu'on reprend est presque toujours le dernier joué : sans ça,
    // la même chanson ouvrirait l'écran deux fois de suite.
    final sansLaReprise = [
      for (final (i, s) in derniers.indexed)
        if (s.id != point?.song.id) (i, s),
    ];
    // Trois lignes au plus pour la section : la reprise y prend sa place, et
    // ce qui suit remplit le reste.
    final places = point != null ? 2 : 3;
    return [
      ..._pourLaRoute(),
      ...pourToi,
      for (final a in nouveautes.take(6))
        MediaItem(
          id: BrowseIds.album(a.id),
          title: a.name,
          artist: a.artistName,
          artUri: _artUri(a.artworkUrl),
          playable: false,
          extras: _dansLaSection(sectionNouveautes),
        ),
      if (point != null) _repriseItem(point),
      for (final (i, s) in sansLaReprise.take(places))
        MediaItem(
          id: 'RECENTPLAYS_TRACK_$i',
          title: s.title,
          artist: s.artistName,
          album: s.albumName,
          duration: Duration(seconds: s.duration),
          artUri: _artUri(s.artworkUrl),
          playable: true,
          extras: _dansLaSection(sectionReprendre),
        ),
    ];
  }

  /// La section « Pour toi » de la voiture : le mix du moment, les mix
  /// quotidiens, les Découvertes de la semaine — chacun se lance d'un toucher,
  /// toujours mélangé (rien à parcourir au volant), et la lecture automatique
  /// prend le relais au bout. Cinq au plus : En boucle, Perles oubliées et les
  /// artistes d'ailleurs restent dans l'app.
  Future<List<MediaItem>> _pourToiItems() async {
    final repo = pourToiRepository;
    if (repo == null) return const [];
    final accueil = await repo.accueil().timeout(const Duration(seconds: 8));
    const ordre = {'moment': 0, 'mix': 1, 'decouvertes': 2};
    final rayons = [
      for (final r in accueil.rayons)
        if (ordre.containsKey(r.type) && r.nombre > 0) r,
    ]..sort((a, b) => ordre[a.type]!.compareTo(ordre[b.type]!));
    // Les Découvertes gardent leur place même avec six mix.
    final decouvertes = rayons.where((r) => r.type == 'decouvertes');
    final autres = rayons
        .where((r) => r.type != 'decouvertes')
        .take(decouvertes.isEmpty ? 5 : 4);
    return [
      for (final r in [...autres, ...decouvertes])
        MediaItem(
          id: 'POURTOI_${r.id}',
          title: r.titre,
          artist: r.sousTitre,
          artUri: _artUri(r.apercu.isEmpty ? null : r.apercu.first),
          playable: true,
          extras: _dansLaSection(sectionPourToi),
        ),
    ];
  }

  /// La section « Pour toi » a échoué seule : on la redemande en arrière-plan
  /// et, dès qu'elle revient, la voiture recharge l'accueil.
  void _rechargerPourToi() {
    if (!_reloading.add(_cleCachePourToi)) return;
    unawaited(() async {
      for (var i = 0; i < _maxReloadAttempts; i++) {
        await Future<void>.delayed(reloadDelays[
            i < reloadDelays.length ? i : reloadDelays.length - 1]);
        try {
          final items = await _pourToiItems();
          menus.retenir(_cleCachePourToi, items);
          logAA('pour toi revenu → rechargement de l\'accueil');
          _notifyChildrenChanged(BrowseIds.home);
          break;
        } catch (_) {
          continue;
        }
      }
      _reloading.remove(_cleCachePourToi);
    }());
  }

  /// Joue un rayon « Pour toi » choisi dans la voiture. Une coupure d'un
  /// instant ne doit pas faire échouer le toucher : trois essais.
  Future<void> _playPourToi(String mediaId) async {
    final id = int.tryParse(mediaId.substring('POURTOI_'.length));
    final repo = pourToiRepository;
    RayonDetail? detail;
    if (id != null && repo != null) {
      for (var essai = 0; essai < 3 && detail == null; essai++) {
        try {
          detail = await repo.rayon(id);
        } catch (e) {
          logAA('rayon $id : essai ${essai + 1} échoué ($e)');
          if (essai < 2) await Future<void>.delayed(rayonReessai);
        }
      }
    }
    if (detail == null || detail.titres.isEmpty) {
      logAA('→ rayon Pour toi vide ou renouvelé');
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
      ));
      return;
    }
    // Toujours en aléatoire : sur un court trajet, l'ordre fixe ramènerait
    // les mêmes premiers titres à chaque fois.
    await playRecos(melangerPourLancer(detail.titres));
  }

  /// Ce qu'on écoutait, en tête de l'accueil, avec sa barre de progression.
  MediaItem _repriseItem(ResumePoint point) {
    final s = point.song;
    return MediaItem(
      id: BrowseIds.resume,
      title: s.title,
      artist: s.artistName,
      album: s.albumName,
      duration: Duration(seconds: s.duration),
      artUri: _artUri(s.artworkUrl),
      playable: true,
      extras: _dansLaSection(
        sectionReprendre,
        etatDEcoute(termine: false, progression: point.progress),
      ),
    );
  }

  /// Les trois façons de lancer quelque chose sans rien choisir. Toutes
  /// demandent le serveur au moment de jouer — mais elles restent affichées
  /// sans lui : la session se restaure pendant qu'on lit l'écran.
  List<MediaItem> _pourLaRoute() => [
        MediaItem(
          id: 'ALL_SHUFFLE',
          title: 'Lecture aléatoire',
          playable: true,
          extras: _dansLaSection(sectionRoute),
        ),
        MediaItem(
          id: 'DISCOVERY_SHUFFLE',
          title: 'Découverte',
          playable: true,
          extras: _dansLaSection(sectionRoute),
        ),
        MediaItem(
          id: 'FAV_SHUFFLE',
          title: 'Favoris',
          playable: true,
          extras: _dansLaSection(sectionRoute),
        ),
      ];

  /// Les listes qui ne dépendent que de l'app : les deux onglets de navigation
  /// et les titres téléchargés.
  List<MediaItem>? _staticCategory(String parentMediaId) {
    switch (parentMediaId) {

      // ── Onglet Bibliothèque ──
      //
      // Tout ce qui relève de la fouille, d'un seul tenant : l'accueil, lui,
      // ne garde que ce qu'on fait au volant. Artistes et Albums annoncent
      // une grille — ils ont des images, et une pochette se reconnaît d'un
      // coup d'œil là où un titre se lit.
      case BrowseIds.library:
        return [
          const MediaItem(id: BrowseIds.artists, title: 'Artistes',
              playable: false, extras: enfantsEnGrille),
          const MediaItem(id: BrowseIds.albums, title: 'Albums',
              playable: false, extras: enfantsEnGrille),
          const MediaItem(id: BrowseIds.playlists, title: 'Playlists',
              playable: false),
          const MediaItem(id: BrowseIds.favorites, title: 'Favoris',
              playable: false),
          const MediaItem(id: BrowseIds.genres, title: 'Genres',
              playable: false),
          const MediaItem(id: BrowseIds.maison,
              title: 'Bibliothèques de la maison', playable: false),
          const MediaItem(id: BrowseIds.livres,
              title: 'Livres audio', playable: false),
          // Seule entrée qui ne demande rien au réseau : elle n'a de sens que
          // s'il y a des titres téléchargés sur le téléphone.
          if (downloads.isNotEmpty)
            const MediaItem(
              id: BrowseIds.downloads,
              title: 'Téléchargements',
              playable: false,
            ),
          // Descendues de l'accueil : ce sont des envies de fouille, pas de
          // conduite.
          const MediaItem(id: BrowseIds.popular, title: 'Les plus populaires',
              playable: false),
          const MediaItem(id: BrowseIds.recentPlays, title: 'Derniers joués',
              playable: false),
          const MediaItem(id: BrowseIds.recent, title: 'Nouveautés',
              playable: false, extras: enfantsEnGrille),
          const MediaItem(id: BrowseIds.bandcamp,
              title: 'Découvrir sur Bandcamp', playable: false),
        ];

      // Jouable sans réseau ni session : aucune requête ici.
      case BrowseIds.downloads:
        final local = downloads;
        if (local.isEmpty) return const [];
        return [
          ..._playAllItems('DOWNLOADS', playLabel: 'Tout lire'),
          ..._trackItems('DOWNLOADS', local),
        ];
    }
    return null;
  }

  Future<List<MediaItem>> _getCategory(
    String parentMediaId,
    LibraryRepository repo,
  ) async {
    final items = await _getCategoryBrut(parentMediaId, repo);
    // Un écran qui n'est lui-même qu'un « Réessayer » ne se garde pas.
    if (items.isNotEmpty && !items.first.id.startsWith('RETRY_')) {
      menus.retenir(parentMediaId, items);
    }
    return items;
  }

  Future<List<MediaItem>> _getCategoryBrut(
    String parentMediaId,
    LibraryRepository repo,
  ) async {
    final fixed = _staticCategory(parentMediaId);
    if (fixed != null) return fixed;

    switch (parentMediaId) {
      // L'accueil passe aussi par ici : c'est par cette porte que le réessai
      // en arrière-plan le sonde, et qu'il se recomplète tout seul au retour
      // du réseau.
      case BrowseIds.home:
        return _accueilComplet(repo, await _resumePoint());

      case BrowseIds.popular:
        final songs = await repo.popularSongs(limit: 100);
        _popularCache = songs;
        if (songs.isEmpty) return [];
        return [
          ..._playAllItems('POPULAR', playLabel: 'Tout lire'),
          ..._trackItems('POPULAR', songs),
        ];

      case BrowseIds.recentPlays:
        final songs = await repo.recentSongs(limit: 50);
        _recentPlaysCache = songs;
        if (songs.isEmpty) return [];
        return [
          ..._playAllItems('RECENTPLAYS', playLabel: 'Tout lire'),
          ..._trackItems('RECENTPLAYS', songs),
        ];

      case BrowseIds.genres:
        final genres = await repo.genres();
        if (genres.isEmpty) return [];
        return [
          // Comme sur les artistes et les albums : de quoi lancer la musique
          // sans avoir à descendre d'un cran de plus au volant. Les libellés
          // disent toute la bibliothèque : un cran plus bas, dans un genre,
          // les deux mêmes entrées ne jouent que ce genre (idée #109) et on
          // ne doit pas pouvoir les confondre d'un coup d'œil.
          ..._playAllItems(
            'ALL',
            playLabel: 'Tout lire — toute la bibliothèque',
            shuffleLabel: 'Lecture aléatoire — toute la bibliothèque',
          ),
          for (final g in genres)
            MediaItem(
              id: BrowseIds.genre(g.name),
              title: '${g.name} (${g.artistCount})',
              playable: false,
            ),
        ];

      // Rien à fouiller ici : chaque ligne lance l'aléatoire d'une
      // bibliothèque, la maison entière en tête.
      case BrowseIds.maison:
        final users = await repo.serverUsers();
        return [
          MediaItem(
            id: BrowseIds.maisonShuffle('*'),
            title: 'Lecture aléatoire — toute la maison',
            playable: true,
          ),
          for (final u in users)
            if (u.songCount > 0)
              MediaItem(
                id: BrowseIds.maisonShuffle(u.username),
                title: 'Lecture aléatoire — ${u.displayName}',
                artist: '${u.songCount} titres',
                artUri: _artUri(u.avatarUrl),
                playable: true,
              ),
        ];

      case BrowseIds.favorites:
        final songs = await repo.allFavorites();
        _favoritesCache = songs;
        if (songs.isEmpty) return [];
        return [..._playAllItems('FAV'), ..._trackItems('FAV', songs)];

      case BrowseIds.recent:
        final albums = await repo.recentAlbums();
        return [
          ..._playAllItems('RECENT', playLabel: 'Lire les nouveautés'),
          for (final a in albums)
            _browsableAlbum(a.id, a.name, a.artistName, a.artworkUrl),
        ];

      case BrowseIds.albums:
        final albums = await repo.albums();
        if (albums.isEmpty) return [];
        return [
          // « Tout lire / aléatoire » = toute la bibliothèque, comme sur les
          // artistes : la liste d'albums est longue, on ne doit pas avoir à la
          // parcourir pour lancer quelque chose.
          ..._playAllItems('ALL', playLabel: 'Tout lire'),
          for (final a in albums)
            _browsableAlbum(a.id, a.name, a.artistName, a.artworkUrl),
        ];

      case BrowseIds.artists:
        final artists = await repo.artists();
        return [
          // « Tout lire / aléatoire » = toute la bibliothèque.
          ..._playAllItems('ALL', playLabel: 'Tout lire'),
          for (final ar in artists)
            MediaItem(
              id: BrowseIds.artist(ar.id),
              title: ar.name,
              artUri: _artUri(ar.imageUrl),
              playable: false,
            ),
        ];

      case BrowseIds.playlists:
        // Dépôt non lié = session pas (encore) restaurée : c'est un échec, pas
        // une bibliothèque vide. Sans ça, Android Auto afficherait un écran
        // vide définitif au lieu du repli hors ligne.
        final playlists = playlistRepository;
        if (playlists == null) throw StateError('playlists non liées');
        final lists = await playlists.playlists();
        return [
          for (final p in lists)
            MediaItem(
              id: BrowseIds.playlist(p.id),
              title: p.name,
              playable: false,
            ),
        ];

      // Les balados suivis. Pas la découverte ni la recherche : en voiture,
      // on reprend ce qu'on écoute, on ne fouille pas un catalogue.
      case BrowseIds.livres:
        return _livresVoiture();

      case BrowseIds.podcasts:
        final podcasts = podcastsRepository;
        if (podcasts == null) throw StateError('balados non liés');
        final shows = await podcasts.subscriptions();
        _showsCache = shows;
        return [
          for (final s in shows)
            MediaItem(
              id: BrowseIds.podcastShow(s.feedUrl),
              title: s.title,
              artist: s.author,
              artUri: _artUri(s.image.isEmpty ? null : s.image),
              playable: false,
            ),
        ];

      case BrowseIds.radios:
        final radios = radioRepository;
        if (radios == null) throw StateError('radios non liées');
        final stations = await radios.stations();
        _stationsCache = stations;
        // Favoris d'abord, comme dans l'app.
        stations.sort((a, b) {
          if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
          return a.name.compareTo(b.name);
        });
        return [
          for (final s in stations)
            MediaItem(
              id: BrowseIds.radio(s.id),
              title: s.name,
              artist: s.genres.isNotEmpty ? s.genres.join(', ') : s.country,
              artUri: _artUri(s.logo),
              playable: true,
            ),
        ];
    }

    final bandcamp = await _bandcampCategory(parentMediaId);
    if (bandcamp != null) return bandcamp;

    if (parentMediaId.startsWith('ALBUM_')) {
      final id = int.parse(parentMediaId.substring('ALBUM_'.length));
      final detail = await repo.albumDetail(id);
      _albumSongsCache[id] = detail.songs;
      return [
        ..._playAllItems('ALBUM_$id', playLabel: "Lire l'album"),
        ..._trackItems('ALBUM_$id', detail.songs),
      ];
    }

    if (parentMediaId.startsWith('ARTIST_')) {
      final id = int.parse(parentMediaId.substring('ARTIST_'.length));
      final detail = await repo.artistDetail(id);
      return [
        ..._playAllItems('ARTIST_$id'),
        for (final a in detail.albums)
          _browsableAlbum(a.id, a.name, detail.artist.name, a.artworkUrl),
      ];
    }

    if (parentMediaId.startsWith('PODCAST_')) {
      final feedUrl = BrowseIds.decode(parentMediaId.substring('PODCAST_'.length));
      final podcasts = podcastsRepository;
      if (podcasts == null) throw StateError('balados non liés');
      final feed = await podcasts.episodes(feedUrl, limit: 50);
      _episodesCache[feedUrl] = feed.episodes;
      return [
        for (final e in feed.episodes)
          MediaItem(
            id: BrowseIds.podcastEpisode(feedUrl, e.guid),
            title: e.title,
            // Ce qu'on veut savoir d'un épisode en conduisant : sa durée, et
            // s'il est commencé. Le reste se lit mal à cette distance.
            artist: _etatEpisode(e, feed.show.title),
            artUri: _artUri(
              (e.image.isNotEmpty ? e.image : feed.show.image).isEmpty
                  ? null
                  : (e.image.isNotEmpty ? e.image : feed.show.image),
            ),
            duration: e.duration > 0 ? Duration(seconds: e.duration) : null,
            playable: true,
            // La barre de progression, dessinée par la voiture sous la
            // vignette : « reprendre, 22 min restantes » se lit d'un coup
            // d'œil au lieu de se lire tout court.
            extras: etatDEcoute(
              termine: e.completed,
              progression: e.progress ?? 0,
            ),
          ),
      ];
    }

    if (parentMediaId.startsWith('PLAYLIST_')) {
      final id = int.parse(parentMediaId.substring('PLAYLIST_'.length));
      final playlists = playlistRepository;
      if (playlists == null) throw StateError('playlists non liées');
      final entries = await playlists.songs(id);
      final songs = [for (final e in entries) e.song];
      _playlistSongsCache[id] = songs;
      if (songs.isEmpty) return [];
      return [
        ..._playAllItems('PLAYLIST_$id', playLabel: 'Lire la playlist'),
        ..._trackItems('PLAYLIST_$id', songs),
      ];
    }

    if (parentMediaId.startsWith('GENRE_')) {
      final name = parentMediaId.substring('GENRE_'.length);
      // Ce qu'on vient chercher dans un genre au volant, c'est d'abord « tout
      // ce genre, mélangé » (idée #109) : l'aléatoire passe donc en tête, et
      // les deux entrées portent le nom du genre — un cran plus haut, les
      // mêmes libellés lancent toute la bibliothèque.
      final playAll = _playAllItems(
        parentMediaId,
        playLabel: 'Tout lire — $name',
        shuffleLabel: 'Lecture aléatoire — $name',
      ).reversed.toList();
      try {
        final artists = await repo.artistsByGenre(name);
        return [
          // Tout le genre d'un coup, sans choisir d'artiste. Les entrées
          // restent là même quand le genre ne liste aucun artiste : le vivier
          // du serveur, lui, sait encore quoi jouer.
          ...playAll,
          for (final ar in artists)
            MediaItem(
              id: BrowseIds.artist(ar.id),
              title: ar.name,
              artUri: _artUri(ar.imageUrl),
              playable: false,
            ),
        ];
      } catch (e) {
        // La liste des artistes n'est pas venue : hors de question que le
        // genre devienne injouable pour autant. On garde de quoi le lancer et
        // de quoi réessayer, au lieu de tomber sur le repli hors ligne (qui
        // ne propose que les téléchargements).
        logAA('artistes du genre « $name » indisponibles : $e');
        return [
          ...playAll,
          MediaItem(
            id: BrowseIds.retry(parentMediaId),
            title: 'Réessayer',
            artist: "La liste des artistes n'a pas pu être chargée",
            playable: false,
          ),
        ];
      }
    }

    return [];
  }

  /// « Découvrir sur Bandcamp » (idée #111), null si [parentMediaId] n'en
  /// relève pas.
  ///
  /// Au volant, chaque cran compte : un genre propose donc tout de suite de
  /// quoi le lancer entier, avant la liste de ses sous-genres, et un
  /// sous-genre n'a plus que ses trois façons de s'écouter.
  Future<List<MediaItem>?> _bandcampCategory(String parentMediaId) async {
    final isRoot = parentMediaId == BrowseIds.bandcamp;
    final isGenre = parentMediaId.startsWith('BC_GENRE_');
    final isSub = parentMediaId.startsWith('BC_SUB_');
    if (!isRoot && !isGenre && !isSub) return null;

    final bandcamp = bandcampRepository;
    if (bandcamp == null) throw StateError('bandcamp non lié');

    if (isSub) {
      final rest = parentMediaId.substring('BC_SUB_'.length);
      final cut = rest.indexOf('/');
      if (cut <= 0) return const [];
      final genre = rest.substring(0, cut);
      final sub = rest.substring(cut + 1);
      final label = _bcSubgenreName(genre, sub);
      return [
        for (final slice in BcSlice.values)
          MediaItem(
            id: BrowseIds.bcPlay(genre, sub, slice),
            title: '${slice.label} — $label',
            artist: slice.hint,
            playable: true,
          ),
      ];
    }

    final genres = _bcGenresCache ??= await bandcamp.genres();
    if (isRoot) {
      return [
        for (final g in genres)
          MediaItem(
            id: BrowseIds.bcGenre(g.slug),
            title: g.name,
            playable: false,
          ),
      ];
    }

    final slug = parentMediaId.substring('BC_GENRE_'.length);
    final genre = genres.where((g) => g.slug == slug).firstOrNull;
    final name = genre?.name ?? slug;
    return [
      // Tout le genre d'un coup : les nouveautés, puis au hasard.
      for (final slice in [BcSlice.fresh, BcSlice.random])
        MediaItem(
          id: BrowseIds.bcPlay(slug, '', slice),
          title: '${slice.label} — tout $name',
          artist: slice.hint,
          playable: true,
        ),
      for (final sub in genre?.subgenres ?? const <BcGenre>[])
        MediaItem(
          id: BrowseIds.bcSubgenre(slug, sub.slug),
          title: sub.name,
          playable: false,
        ),
    ];
  }

  /// Le nom affiché d'un sous-genre Bandcamp (son tag, à défaut).
  String _bcSubgenreName(String genre, String sub) {
    final g = _bcGenresCache?.where((g) => g.slug == genre).firstOrNull;
    return g?.subgenres.where((s) => s.slug == sub).firstOrNull?.name ?? sub;
  }

  /// Lance une liste Bandcamp depuis Android Auto (`BC_PLAY_…`).
  Future<void> _playBandcampFromId(String mediaId) async {
    final parts = mediaId.substring('BC_PLAY_'.length).split('/');
    final bandcamp = bandcampRepository;
    if (parts.length != 3 || parts[0].isEmpty || bandcamp == null) {
      logAA('→ liste Bandcamp illisible ou non liée');
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
      ));
      return;
    }
    final page = await bandcamp.discover(
      genre: parts[0],
      subgenre: parts[1],
      slice: BcSlice.fromParam(parts[2]),
    );
    logAA('Bandcamp ${parts.join(' / ')} : ${page.tracks.length} titres');
    if (page.tracks.isEmpty) {
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
      ));
      return;
    }
    await playBandcamp(page.tracks, repo: bandcamp);
  }

  /// Toutes les chansons d'un artiste, dans l'ordre des albums.
  Future<List<Song>> _artistSongs(LibraryRepository repo, int artistId) =>
      titresDeLArtiste(repo, artistId);

  Future<List<Song>> _albumSongs(LibraryRepository repo, int albumId) async =>
      _albumSongsCache[albumId] ?? (await repo.albumDetail(albumId)).songs;

  Future<List<Song>> _favorites(LibraryRepository repo) async =>
      _favoritesCache ?? await repo.allFavorites();

  /// Recherche dans les seuls titres téléchargés. Renvoie leur index dans
  /// [downloads] pour que le résultat reste jouable sans réseau.
  List<(int, Song)> _searchDownloads(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    bool hit(String? s) => s != null && s.toLowerCase().contains(q);
    return [
      for (final (i, s) in downloads.indexed)
        if (hit(s.title) || hit(s.artistName) || hit(s.albumName)) (i, s),
    ];
  }

  /// Selon la version d'Android Auto, la sélection d'un item passe par
  /// prepareFromMediaId (puis play) plutôt que playFromMediaId. Le défaut du
  /// plugin est un no-op silencieux — exactement le symptôme « impossible de
  /// charger la sélection ». On joue directement : c'est ce qu'attend l'auto.
  @override
  Future<void> prepareFromMediaId(
    String mediaId, [
    Map<String, dynamic>? extras,
  ]) =>
      playFromMediaId(mediaId, extras);

  /// Android Auto peut demander le détail d'un item avant de le jouer;
  /// le défaut (null) fait échouer la sélection.
  @override
  Future<MediaItem?> getMediaItem(String mediaId) async {
    // La vignette de reprise (idée #103) : elle se décrit toute seule, avant
    // même que la session ne soit restaurée.
    if (mediaId == BrowseIds.resume) {
      return (await _resumeRoot()).where((i) => i.id == mediaId).firstOrNull;
    }
    // Un titre du dossier local non plus (idée #115).
    final localTrack =
        RegExp(r'^LOCAL_(?:ALL|ALBUM_(\d+)|SEARCH)_TRACK_(\d+)$')
            .firstMatch(mediaId);
    if (localTrack != null) {
      final songs = localTrack.group(1) != null
          ? _localAlbumOf('LOCAL_ALBUM_${localTrack.group(1)}')?.songs ??
              const <Song>[]
          : mediaId.startsWith('LOCAL_SEARCH')
              ? _localSearchCache
              : localSongs;
      final index = int.parse(localTrack.group(2)!);
      if (index < 0 || index >= songs.length) return null;
      return _toMediaItem(songs[index]).copyWith(id: mediaId);
    }
    // Un téléchargement se décrit sans rien demander au serveur.
    final local = RegExp(r'^DOWNLOADS_TRACK_(\d+)$').firstMatch(mediaId);
    if (local != null) {
      final songs = downloads;
      final index = int.parse(local.group(1)!);
      if (index < 0 || index >= songs.length) return null;
      return _toMediaItem(songs[index]).copyWith(id: mediaId);
    }
    final m =
        RegExp(r'^(?:ALBUM_(\d+)|FAV)_TRACK_(\d+)$').firstMatch(mediaId);
    if (m != null) {
      final repo = await _awaitRepository();
      if (repo == null) return null;
      final songs = m.group(1) != null
          ? await _albumSongs(repo, int.parse(m.group(1)!))
          : await _favorites(repo);
      final index = int.parse(m.group(2)!);
      if (index < 0 || index >= songs.length) return null;
      final s = songs[index];
      return _toMediaItem(s).copyWith(id: mediaId);
    }
    if (mediaId.startsWith('RADIO_')) {
      final id = mediaId.substring('RADIO_'.length);
      final s = (_stationsCache ?? []).where((s) => s.id == id).firstOrNull;
      if (s == null) return null;
      return MediaItem(
        id: mediaId,
        title: s.name,
        artist: 'Radio',
        isLive: true,
        artUri: _artUri(s.logo),
      );
    }
    // File de lecture courante (ids = URL de flux).
    return queue.value.where((i) => i.id == mediaId).firstOrNull;
  }

  /// Recherche vocale (« Joue X sur Gullify ») : meilleur artiste, sinon
  /// album, sinon titres trouvés.
  @override
  Future<void> playFromSearch(
    String query, [
    Map<String, dynamic>? extras,
  ]) async {
    logAA('recherche vocale : « $query »');
    if (query.trim().isEmpty) return;
    await _awaitLocalMode();
    // Mode « dossier local » : la recherche se fait dans le dossier, tout de
    // suite (idée #115). Rien à demander à un serveur qui n'est pas là.
    if (localMode) {
      final found = searchLocal(query);
      logAA('→ ${found.length} titres du dossier local');
      if (found.isEmpty) {
        playbackState.add(playbackState.value.copyWith(
          processingState: AudioProcessingState.idle,
        ));
        return;
      }
      _localSearchCache = found;
      await playSongs(found);
      return;
    }
    final repo = await _awaitRepository(
      timeout: downloads.isEmpty ? null : const Duration(seconds: 6),
    );
    if (repo == null) {
      logAA('→ pas de session : repli sur les téléchargements');
      await _playSearchedDownloads(query);
      return;
    }
    playbackState.add(playbackState.value.copyWith(
      processingState: AudioProcessingState.loading,
      playing: false,
    ));
    try {
      final r = await repo.search(query);
      if (r.artists.isNotEmpty) {
        await playSongs(await _artistSongs(repo, r.artists.first.id));
      } else if (r.albums.isNotEmpty) {
        await playSongs(await _albumSongs(repo, r.albums.first.id));
      } else if (r.songs.isNotEmpty) {
        await playSongs(r.songs);
      } else {
        // Rien en local → repli YouTube : télécharge puis joue.
        await _youtubeFallback(repo, query);
      }
    } catch (e) {
      // Serveur injoignable : on tente au moins les titres téléchargés.
      logAA('recherche vocale échouée ($e) → téléchargements');
      await _playSearchedDownloads(query);
    }
  }

  /// Recherche vocale hors ligne : joue les téléchargements qui correspondent,
  /// et retombe proprement en « inactif » s'il n'y en a aucun (sans quoi
  /// Android Auto resterait en chargement).
  Future<void> _playSearchedDownloads(String query) async {
    final found = _searchDownloads(query);
    if (found.isEmpty) {
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
      ));
      return;
    }
    logAA('→ ${found.length} titres téléchargés joués');
    await playSongs([for (final (_, s) in found) s]);
  }

  /// Recherche vocale sans résultat local : cherche sur YouTube Music,
  /// télécharge le meilleur titre, attend la fin, puis le joue. Le temps de
  /// téléchargement (quelques dizaines de secondes) est couvert par l'état
  /// « chargement ». Android Auto uniquement, sur choix de l'utilisateur.
  Future<void> _youtubeFallback(LibraryRepository repo, String query) async {
    final yt = ytRepository;
    if (yt == null) {
      playbackState.add(playbackState.value
          .copyWith(processingState: AudioProcessingState.idle));
      return;
    }
    try {
      final songs = await yt.searchSongs(query);
      if (songs.isEmpty) {
        playbackState.add(playbackState.value
            .copyWith(processingState: AudioProcessingState.idle));
        return;
      }
      final pick = songs.first;
      final downloadId = await yt.start(
        url: pick.watchUrl,
        artistName: pick.artist,
        albumName: pick.album.isEmpty ? 'Singles' : pick.album,
      );
      // Attend la fin du téléchargement + scan (max ~120s).
      var done = false;
      for (var i = 0; i < 40 && !done; i++) {
        await Future<void>.delayed(const Duration(seconds: 3));
        final list = await yt.list();
        final d = list.where((e) => e.id == downloadId);
        if (d.isNotEmpty) {
          if (d.first.isError || d.first.isCancelled) break;
          done = d.first.isDone;
        }
      }
      if (!done) {
        playbackState.add(playbackState.value
            .copyWith(processingState: AudioProcessingState.idle));
        return;
      }
      // Le titre est maintenant dans la bibliothèque : on le retrouve et joue.
      final after = await repo.search(pick.title);
      if (after.songs.isNotEmpty) {
        await playSongs(after.songs);
      } else if (after.artists.isNotEmpty) {
        await playSongs(await _artistSongs(repo, after.artists.first.id));
      } else {
        playbackState.add(playbackState.value
            .copyWith(processingState: AudioProcessingState.idle));
      }
    } catch (_) {
      playbackState.add(playbackState.value
          .copyWith(processingState: AudioProcessingState.idle));
    }
  }

  @override
  Future<void> prepareFromSearch(
    String query, [
    Map<String, dynamic>? extras,
  ]) =>
      playFromSearch(query, extras);

  /// Recherche navigable Android Auto : active le bouton recherche (vocal ou
  /// clavier) et renvoie titres (jouables), albums et artistes (navigables).
  @override
  Future<List<MediaItem>> search(
    String query, [
    Map<String, dynamic>? extras,
  ]) async {
    logAA('search AA : « $query »');
    if (query.trim().isEmpty) return [];
    await _awaitLocalMode();
    if (localMode) {
      final found = searchLocal(query);
      _localSearchCache = found;
      logAA('→ ${found.length} résultats (dossier local)');
      return _trackItems('LOCAL_SEARCH', found);
    }
    final repo = await _awaitRepository(
      timeout: downloads.isEmpty ? null : const Duration(seconds: 6),
    );
    if (repo == null) return _downloadResults(query);
    try {
      final r = await repo.search(query);
      _searchCache = r.songs;
      final items = <MediaItem>[
        for (final s in r.songs)
          MediaItem(
            id: 'SONG_${s.id}',
            title: s.title,
            artist: s.artistName,
            album: s.albumName,
            duration: Duration(seconds: s.duration),
            artUri: _artUri(s.artworkUrl),
            playable: true,
          ),
        for (final a in r.albums)
          _browsableAlbum(a.id, a.name, a.artistName, a.artworkUrl),
        for (final ar in r.artists)
          MediaItem(
            id: BrowseIds.artist(ar.id),
            title: ar.name,
            artUri: ar.imageUrl != null ? Uri.parse(ar.imageUrl!) : null,
            playable: false,
          ),
      ];
      logAA('→ ${items.length} résultats');
      return items;
    } catch (e) {
      // Hors ligne : plutôt qu'une page de résultats vide, ce qu'on a sous la
      // main — les téléchargements, jouables sans réseau.
      logAA('search AA erreur : $e');
      return _downloadResults(query);
    }
  }

  /// Résultats de recherche pris dans les téléchargements.
  List<MediaItem> _downloadResults(String query) {
    final found = _searchDownloads(query);
    logAA('→ ${found.length} résultats locaux (hors ligne)');
    return [
      for (final (i, s) in found)
        MediaItem(
          id: 'DOWNLOADS_TRACK_$i',
          title: s.title,
          artist: s.artistName,
          album: s.albumName,
          duration: Duration(seconds: s.duration),
          playable: true,
        ),
    ];
  }

  @override
  Future<void> playFromMediaId(
    String mediaId, [
    Map<String, dynamic>? extras,
  ]) async {
    // Journalisé comme le reste de la navigation : sans ça, le diagnostic
    // Android Auto montre les listes affichées mais jamais ce qu'on a essayé
    // de jouer — c'est pourtant l'autre moitié de « Impossible de charger
    // votre sélection ».
    logAA('lecture demandée : $mediaId');
    // Les téléchargements se jouent sans réseau ni session : on les sert avant
    // d'attendre quoi que ce soit, sinon la seule chose encore écoutable hors
    // ligne resterait bloquée derrière l'attente du dépôt.
    if (mediaId.startsWith('DOWNLOADS')) {
      await _playDownloads(mediaId);
      return;
    }

    // La vignette de reprise de l'accueil Android Auto (idée #103).
    if (mediaId == BrowseIds.resume) {
      await _playResume();
      return;
    }

    // Le dossier local se joue sans session ni réseau : on ne fait attendre
    // personne derrière un serveur qui n'existe pas (idée #115).
    if (localMode || mediaId.startsWith('LOCAL_')) {
      await _awaitLocalMode();
      if (await _playLocal(mediaId)) return;
    }

    final repo = await _awaitRepository();
    if (repo == null) return;

    // Android Auto attend une réaction immédiate de la session, sinon il
    // affiche « impossible de lire la sélection ». On publie l'état de
    // chargement avant tout aller-réseau.
    playbackState.add(playbackState.value.copyWith(
      processingState: AudioProcessingState.loading,
      playing: false,
    ));

    final m = RegExp(
      r'^(ALBUM_(\d+)|ARTIST_(\d+)|PLAYLIST_(\d+)'
      r'|FAV|RECENT|ALL|DISCOVERY|POPULAR|RECENTPLAYS)'
      r'(?:_(PLAY|SHUFFLE|TRACK_(\d+)))?$',
    ).firstMatch(mediaId);

    try {
      if (mediaId.startsWith('RADIO_')) {
        final id = mediaId.substring('RADIO_'.length);
        final stations = _stationsCache ?? await radioRepository?.stations() ?? [];
        final s = stations.where((s) => s.id == id).firstOrNull;
        if (s != null) {
          await playRadio(url: s.streamUrl, title: s.name, logo: s.logo);
        }
        return;
      }

      // Un épisode choisi dans la voiture. La file devient la série, comme
      // dans l'app : « suivant » descend vers les épisodes plus anciens. Et
      // l'épisode reprend où on l'avait laissé — c'est tout l'intérêt.
      if (mediaId.startsWith('PODEP_')) {
        await _playPodcastEpisode(mediaId);
        return;
      }

      if (mediaId.startsWith(BrowseIds.livrePrefix)) {
        final id = int.tryParse(mediaId.substring(BrowseIds.livrePrefix.length));
        if (id != null) await jouerLivreVoiture(id);
        return;
      }

      if (mediaId.startsWith('BC_PLAY_')) {
        await _playBandcampFromId(mediaId);
        return;
      }

      if (mediaId.startsWith('POURTOI_')) {
        await _playPourToi(mediaId);
        return;
      }

      // Aléatoire chez quelqu'un d'autre, ou dans toute la maison. Traité à
      // part, comme les genres : un nom d'utilisateur ne se découpe pas à
      // l'expression régulière des autres catégories.
      if (mediaId.startsWith(BrowseIds.maisonShufflePrefix)) {
        final who = mediaId.substring(BrowseIds.maisonShufflePrefix.length);
        final songs = who.isEmpty ? const <Song>[] : await repo.randomSongsOf(who);
        if (songs.isEmpty) {
          logAA('→ bibliothèque vide');
          playbackState.add(playbackState.value.copyWith(
            processingState: AudioProcessingState.idle,
          ));
          return;
        }
        await playSongs(songs);
        return;
      }

      // « Tout lire » / « Lecture aléatoire » d'un genre. Traité à part : un
      // nom de genre peut contenir n'importe quoi (espaces, tirets bas), il
      // ne se découpe pas à l'expression régulière des autres catégories.
      if (mediaId.startsWith('GENRE_')) {
        final songs = await genreSongs(mediaId, repo);
        if (songs.isEmpty) {
          // Sans ça l'état reste sur « chargement » : dans la voiture, c'est
          // un écran qui tourne sans fin plutôt qu'un échec avouable.
          logAA('→ genre sans titre jouable');
          playbackState.add(playbackState.value.copyWith(
            processingState: AudioProcessingState.idle,
          ));
          return;
        }
        await playSongs(songs);
        return;
      }

      // Résultat de recherche AA : joue la liste à partir du titre choisi.
      if (mediaId.startsWith('SONG_')) {
        final id = int.parse(mediaId.substring('SONG_'.length));
        final idx = _searchCache.indexWhere((s) => s.id == id);
        if (idx >= 0) {
          await playSongs(_searchCache, startIndex: idx);
        }
        return;
      }

      if (m == null) {
        logAA('→ identifiant non jouable');
        return;
      }

      final prefix = m.group(1)!;
      final List<Song> songs;
      if (m.group(2) != null) {
        songs = await _albumSongs(repo, int.parse(m.group(2)!));
      } else if (m.group(3) != null) {
        songs = await _artistSongs(repo, int.parse(m.group(3)!));
      } else if (m.group(4) != null) {
        final pid = int.parse(m.group(4)!);
        songs = _playlistSongsCache[pid] ??
            [for (final e in (await playlistRepository?.songs(pid) ?? [])) e.song];
      } else if (prefix == 'RECENT') {
        // Toutes les chansons des ~10 albums les plus récents.
        final albums = await repo.recentAlbums();
        final all = <Song>[];
        for (final a in albums.take(10)) {
          all.addAll(await _albumSongs(repo, a.id));
        }
        songs = all;
      } else if (prefix == 'ALL') {
        songs = await repo.randomSongs();
      } else if (prefix == 'DISCOVERY') {
        songs = await repo.discoverySongs();
      } else if (prefix == 'POPULAR') {
        songs = _popularCache.isNotEmpty
            ? _popularCache
            : await repo.popularSongs(limit: 100);
      } else if (prefix == 'RECENTPLAYS') {
        songs = _recentPlaysCache.isNotEmpty
            ? _recentPlaysCache
            : await repo.recentSongs(limit: 50);
      } else {
        songs = await _favorites(repo);
      }
      if (songs.isEmpty) {
        logAA('→ aucun titre à jouer');
        return;
      }

      final action = m.group(5) ?? 'PLAY';
      if (action == 'SHUFFLE') {
        await playSongs(songs.toList()..shuffle());
      } else if (action.startsWith('TRACK_')) {
        final index = int.parse(m.group(6)!);
        await playSongs(songs, startIndex: index.clamp(0, songs.length - 1));
      } else {
        await playSongs(songs);
      }
    } catch (e) {
      // Retombe sur idle pour qu'Android Auto ne reste pas bloqué en
      // chargement si le serveur ne répond pas.
      logAA('ERREUR lecture : $e');
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
      ));
    }
  }

  /// Les titres d'un « Tout lire » / « Lecture aléatoire » de genre, dans
  /// l'ordre où ils doivent s'entendre. Le serveur sait filtrer par genre en
  /// une seule requête (le vivier des jeux) : on évite un détail par artiste
  /// puis par album, impensable au volant sur un genre qui compte cinquante
  /// artistes. Liste vide si l'identifiant n'est pas jouable — un genre seul
  /// se navigue, il ne se joue pas.
  @visibleForTesting
  Future<List<Song>> genreSongs(String mediaId, LibraryRepository repo) async {
    final rest = mediaId.substring('GENRE_'.length);
    final shuffle = rest.endsWith('_SHUFFLE');
    final suffix = shuffle ? '_SHUFFLE' : '_PLAY';
    if (!rest.endsWith(suffix)) return const [];
    final name = rest.substring(0, rest.length - suffix.length);
    if (name.isEmpty) return const [];
    // La même liste que la fiche du genre dans l'app, repli par artiste
    // compris : « aléatoire » doit dire la même chose aux deux endroits.
    return titresDuGenre(repo, name, shuffle: shuffle, journal: logAA);
  }

  /// « Tout lire », « Lecture aléatoire » ou un titre précis parmi les
  /// téléchargements — la liste jouable quoi qu'il arrive.
  Future<void> _playDownloads(String mediaId) async {
    final songs = downloads;
    if (songs.isEmpty) {
      logAA('téléchargements : aucun titre local');
      return;
    }
    final action = mediaId.substring(BrowseIds.downloads.length);
    if (action == '_SHUFFLE') {
      await playSongs(songs.toList()..shuffle());
      return;
    }
    final m = RegExp(r'^_TRACK_(\d+)$').firstMatch(action);
    final index = m == null
        ? 0
        : int.parse(m.group(1)!).clamp(0, songs.length - 1);
    await playSongs(songs, startIndex: index);
  }

  @override
  Future<dynamic> customAction(String name,
      [Map<String, dynamic>? extras]) async {
    if (name == 'toggleFavorite') {
      final id = _currentSongId;
      if (id == null) return;
      final cb = onToggleFavorite;
      if (cb != null) {
        // Passe par l'état Riverpod : bascule serveur + mise à jour optimiste,
        // que le binder répercute dans favoriteIds (donc sur l'icône).
        try {
          await cb(id);
        } catch (_) {}
      } else if (repository != null) {
        // Repli si l'app n'est pas liée (rare) : bascule directe via le dépôt.
        try {
          final nowFav = await repository!.toggleFavorite(id);
          updateFavorites({
            ...favoriteIds.where((e) => e != id),
            if (nowFav) id,
          });
        } catch (_) {}
      }
      return;
    }
    return super.customAction(name, extras);
  }

  void _broadcastState(PlaybackEvent event) {
    final playing = _player.playing;
    var processingState = switch (_player.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
    if (_switchingSource) {
      if (processingState == AudioProcessingState.idle) {
        processingState = AudioProcessingState.loading;
      } else if (processingState == AudioProcessingState.ready ||
          processingState == AudioProcessingState.buffering) {
        _switchingSource = false;
      }
    }
    playbackState.add(
      playbackState.value.copyWith(
        controls: _controls(playing),
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          // Annonce la recherche (bouton loupe / vocal Android Auto).
          MediaAction.playFromSearch,
          MediaAction.playFromMediaId,
        },
        androidCompactActionIndices: _enLivre ? const [1, 2, 3] : const [0, 1, 2],
        processingState: processingState,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: event.currentIndex,
      ),
    );
  }
}
