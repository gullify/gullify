import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/bandcamp_repository.dart';
import '../api/pour_toi_repository.dart';
import '../audio/audio_handler.dart';
import '../audio/autoplay.dart';
import '../audio/equalizer.dart';
import '../audio/fade.dart';
import '../audio/prefetch.dart';
import '../models/song.dart';
import 'auth.dart';
import 'bandcamp.dart';
import 'favorites.dart';
import 'library.dart';
import 'livres.dart';
import 'local_library.dart';
import 'offline.dart';
import 'playlists.dart';
import 'podcasts.dart';
import 'pour_toi.dart';
import 'radio.dart';
import 'yt_downloads.dart';

/// Overridden in main() with the handler created by AudioService.init().
final audioHandlerProvider = Provider<GullifyAudioHandler>(
  (ref) => throw UnimplementedError('audioHandlerProvider must be overridden'),
);

/// Égaliseur système. Exposé à part du handler : l'écran de réglage n'a besoin
/// que de lui.
final equalizerProvider = Provider<GullifyEqualizer>(
  (ref) => ref.watch(audioHandlerProvider).equalizer,
);

/// Réglage du fondu à la lecture, à la pause et entre les titres (idée #75).
/// Exposé à part du handler, comme l'égaliseur : l'écran de réglage n'a besoin
/// que de lui.
final playbackFadeProvider = Provider<PlaybackFade>(
  (ref) => ref.watch(audioHandlerProvider).fade,
);

/// Tampon d'avance (idée #90) : les prochains titres de la file descendus sur
/// le disque pendant qu'on écoute. Exposé comme le fondu — l'écran de réglage
/// n'a besoin que de lui.
final playbackBufferProvider = Provider<PlaybackBuffer>(
  (ref) => ref.watch(audioHandlerProvider).buffer,
);

/// Lecture automatique (Pour toi) — réglable dans Paramètres → Lecture.
final autoplayProvider = Provider<Autoplay>(
  (ref) => ref.watch(audioHandlerProvider).autoplay,
);

/// Keeps the handler's repository in sync with auth (needed by Android Auto)
/// and its offline map in sync with downloads.
final audioHandlerBinderProvider = Provider<void>((ref) {
  final handler = ref.watch(audioHandlerProvider);
  final auth = ref.watch(authProvider);
  final authenticated = auth.status == AuthStatus.authenticated;
  // Serveur muet au démarrage (voiture sans réseau) : la session n'est pas
  // « authentifiée », mais on connaît le serveur et le jeton. On lie quand
  // même les dépôts — ils échoueront tant qu'il n'y a pas de réseau, puis
  // répondront d'eux-mêmes dès son retour, ce qui recharge Android Auto.
  final usable = auth.serverUrl != null &&
      (auth.token?.isNotEmpty ?? false) &&
      auth.status != AuthStatus.needsServer;
  // Déconnecté, ou plus de serveur : le menu gardé pour la voiture était
  // celui d'un compte qui n'est plus là.
  // (Hors réseau, la session peut être « needsLogin » en gardant son jeton :
  // c'est justement là que le menu gardé sert. Seul un jeton parti l'efface.)
  if (auth.status == AuthStatus.needsServer ||
      (auth.status == AuthStatus.needsLogin && (auth.token?.isEmpty ?? true))) {
    unawaited(handler.menus.oublier());
  }
  handler.logAA('binder: auth=${auth.status.name}'
      '${!authenticated && usable ? ' (jeton hors ligne)' : ''}');
  // Chaque liaison est indépendante et protégée : une erreur sur l'une (ex.
  // client YouTube) ne doit jamais empêcher la bibliothèque de se lier ni
  // casser l'initialisation sans écran (voiture).
  try {
    handler.repository = usable ? ref.watch(libraryRepositoryProvider) : null;
    if (usable) handler.logAA('repository lié');
  } catch (e) {
    handler.logAA('ERREUR liaison repository: $e');
  }
  try {
    handler.pourToiRepository =
        usable ? ref.watch(pourToiRepositoryProvider) : null;
  } catch (e) {
    handler.logAA('ERREUR liaison pour toi: $e');
  }
  try {
    handler.radioRepository = usable ? ref.watch(radioRepositoryProvider) : null;
  } catch (e) {
    handler.logAA('ERREUR liaison radio: $e');
  }
  try {
    handler.ytRepository =
        usable ? ref.watch(ytDownloadsRepositoryProvider) : null;
  } catch (e) {
    handler.logAA('ERREUR liaison youtube: $e');
  }
  try {
    handler.playlistRepository =
        usable ? ref.watch(playlistRepositoryProvider) : null;
  } catch (e) {
    handler.logAA('ERREUR liaison playlists: $e');
  }
  try {
    handler.podcastsRepository =
        usable ? ref.watch(podcastsRepositoryProvider) : null;
  } catch (e) {
    handler.logAA('ERREUR liaison balados: $e');
  }
  try {
    handler.livresRepository =
        usable ? ref.watch(livresRepositoryProvider) : null;
  } catch (e) {
    handler.logAA('ERREUR liaison livres: $e');
  }
  try {
    handler.bandcampRepository =
        usable ? ref.watch(bandcampRepositoryProvider) : null;
  } catch (e) {
    handler.logAA('ERREUR liaison bandcamp: $e');
  }
  // Mode « dossier local » (idée #114) : le dossier tel qu'il se parcourt —
  // ses titres, ses albums, ses artistes. C'est ce qui remplace la
  // bibliothèque du serveur, dans l'app comme dans la voiture (idée #115).
  final localMode = auth.status == AuthStatus.local;
  try {
    final library = localMode ? ref.watch(localLibraryProvider).value : null;
    final songs = library?.songs ?? const <Song>[];
    LocalBrowseAlbum browsable(LocalAlbum a) => LocalBrowseAlbum(
          id: a.album.id,
          name: a.album.name,
          artist: a.album.artistName,
          artworkPath: a.album.artworkUrl,
          songs: a.songs,
        );
    handler.setLocalLibrary(
      mode: localMode,
      songs: songs,
      paths: {for (final s in songs) s.id: s.filePath},
      albums: [for (final a in library?.albums ?? const <LocalAlbum>[])
          browsable(a),],
      artists: [
        for (final ar in library?.artists ?? const <LocalArtist>[])
          LocalBrowseArtist(
            id: ar.artist.id,
            name: ar.artist.name,
            artworkPath: ar.artist.imageUrl,
            albums: [for (final a in ar.albums) browsable(a)],
            songs: ar.songs,
          ),
      ],
    );
  } catch (e) {
    handler.logAA('ERREUR liaison dossier local: $e');
  }
  // Les titres téléchargés : la seule chose qui reste jouable sans réseau,
  // donc ce qu'Android Auto affiche quand la bibliothèque ne répond pas. Ils
  // restent là en mode local (idée #115) : un titre descendu du serveur se
  // joue depuis son fichier, personne n'a besoin d'un réseau pour l'entendre.
  try {
    final downloads = (ref.watch(offlineProvider).value ?? {}).values.toList()
      ..sort((a, b) {
        final artist =
            (a.song.artistName ?? '').compareTo(b.song.artistName ?? '');
        return artist != 0 ? artist : a.song.title.compareTo(b.song.title);
      });
    handler.offlinePaths = {for (final o in downloads) o.song.id: o.localPath};
    handler.offlineSongs = [for (final o in downloads) o.song];
  } catch (_) {}
  // Les livres gardés sur le téléphone (3.105.0) : la voiture les joue depuis
  // leurs fichiers, et les liste même sans réseau.
  try {
    handler.livresGardes = {
      for (final e in (ref.watch(livresGardesProvider).value ?? {}).entries)
        e.key: (detail: e.value.detail, fichiers: e.value.fichiers),
    };
  } catch (_) {}
  // Le réessai d'Android Auto ne se contente pas de redemander la
  // bibliothèque : il rejoue aussi la restauration de session, seule façon de
  // retrouver l'utilisateur et ses favoris quand le réseau revient en route.
  handler.onRetrySession = () => ref.read(authProvider.notifier).refreshSession();
  // Cœur (favoris) dans la notification / Android Auto : bascule via l'état
  // Riverpod et tient l'icône à jour quand les favoris changent.
  try {
    if (authenticated) {
      handler.onToggleFavorite =
          (id) => ref.read(favoriteIdsProvider.notifier).toggle(id);
      handler.updateFavorites(ref.watch(favoriteIdsProvider).value ?? const {});
    } else {
      handler.onToggleFavorite = null;
      handler.updateFavorites(const {});
    }
  } catch (e) {
    handler.logAA('ERREUR liaison favoris: $e');
  }
});

final currentMediaItemProvider = StreamProvider<MediaItem?>(
  (ref) => ref.watch(audioHandlerProvider).mediaItem,
);

final playbackStateProvider = StreamProvider<PlaybackState>(
  (ref) => ref.watch(audioHandlerProvider).playbackState,
);

final positionProvider = StreamProvider<Duration>(
  (ref) => AudioService.position,
);

final queueProvider = StreamProvider<List<MediaItem>>(
  (ref) => ref.watch(audioHandlerProvider).queue,
);

class PlayerActions {
  PlayerActions(this._handler);

  final GullifyAudioHandler _handler;

  Future<void> playSongs(List<Song> songs, {int startIndex = 0}) =>
      _handler.playSongs(songs, startIndex: startIndex);

  /// Une liste recommandée (Pour toi) : chaque titre garde son origine, que
  /// l'écoute renverra au serveur.
  Future<void> playRecos(List<RecoSong> recos, {int startIndex = 0}) =>
      _handler.playRecos(recos, startIndex: startIndex);

  Future<void> togglePlayPause() =>
      _handler.playbackState.value.playing ? _handler.pause() : _handler.play();

  Future<void> next() => _handler.skipToNext();
  Future<void> previous() => _handler.skipToPrevious();
  Future<void> seek(Duration position) => _handler.seek(position);
  Future<void> skipToQueueItem(int index) => _handler.skipToQueueItem(index);

  Future<void> playNext(Song song) => _handler.playNext(song);
  Future<void> addToQueue(Song song) => _handler.addToQueue(song);
  Future<void> moveQueueItem(int from, int to) =>
      _handler.moveQueueItem(from, to);
  Future<void> removeQueueItemAt(int index) =>
      _handler.removeQueueItemAt(index);
  Future<void> clearQueue() => _handler.clearQueueExceptCurrent();

  /// Ferme le lecteur (balayage vers le bas du mini-lecteur, idée #66) et
  /// renvoie de quoi le rouvrir tel quel.
  Future<({List<MediaItem> queue, int index, Duration position})> dismiss() =>
      _handler.dismiss();

  Future<void> restoreQueue(
    List<MediaItem> items, {
    int index = 0,
    Duration position = Duration.zero,
  }) =>
      _handler.restoreQueue(items, index: index, position: position);

  Future<void> playRadio({
    required String url,
    required String title,
    String? logo,
  }) =>
      _handler.playRadio(url: url, title: title, logo: logo);

  /// Une liste de lecture tirée d'un genre Bandcamp (idée #111).
  Future<void> playBandcamp(
    List<BcTrack> tracks,
    BandcampRepository repo, {
    int startIndex = 0,
  }) =>
      _handler.playBandcamp(tracks, startIndex: startIndex, repo: repo);

  Future<void> toggleShuffle() {
    final current = _handler.playbackState.value.shuffleMode;
    return _handler.setShuffleMode(
      current == AudioServiceShuffleMode.none
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
    );
  }

  Future<void> cycleRepeat() {
    final current = _handler.playbackState.value.repeatMode;
    return _handler.setRepeatMode(switch (current) {
      AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group =>
        AudioServiceRepeatMode.one,
      AudioServiceRepeatMode.one => AudioServiceRepeatMode.none,
    });
  }
}

final playerActionsProvider = Provider<PlayerActions>(
  (ref) => PlayerActions(ref.watch(audioHandlerProvider)),
);
