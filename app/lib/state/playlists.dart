import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/playlist_repository.dart';
import 'auth.dart';
import 'offline_playlists.dart';

final playlistRepositoryProvider = Provider<PlaylistRepository>(
  (ref) => PlaylistRepository(ref.watch(apiClientProvider)),
);

/// Une erreur qui veut dire « pas de réseau » (ou serveur muet), par
/// opposition à « cette playlist n'existe plus » ou « tu n'es plus connecté ».
bool _horsReseau(Object e) =>
    !(e is ApiException && (e.isUnauthenticated || e.statusCode == 404));

/// Les playlists du serveur. Sans réseau, celles qu'on a gardées sur le
/// téléphone : elles restent là où on les cherche.
final playlistsProvider = FutureProvider<List<Playlist>>((ref) async {
  try {
    return await ref.watch(playlistRepositoryProvider).playlists();
  } catch (e) {
    if (!_horsReseau(e)) rethrow;
    final gardees = (await ref.read(offlinePlaylistsProvider.future)).values;
    if (gardees.isEmpty) rethrow;
    return [
      for (final p in gardees)
        Playlist(id: p.id, name: p.name, songCount: p.entries.length),
    ];
  }
});

/// Les titres d'une playlist. Ceux que le serveur donne mettent à jour la
/// copie du téléphone (retraits, ajouts : ils se téléchargent seuls sur
/// Wi-Fi) ; sans réseau, on lit cette copie.
final playlistSongsProvider = FutureProvider.family<List<PlaylistEntry>, int>(
  (ref, id) async {
    try {
      final entries = await ref.watch(playlistRepositoryProvider).songs(id);
      // Pas pendant la construction : le suivi écrit dans son propre état.
      scheduleMicrotask(() async {
        try {
          final gardees = ref.read(offlinePlaylistsProvider.notifier);
          if (!gardees.suit(id)) return;
          await gardees.serveurDit(
            id,
            entries,
            telecharger: await ref.read(offlineNetworkProvider).unmetered(),
          );
        } catch (_) {}
      });
      return entries;
    } catch (e) {
      if (!_horsReseau(e)) rethrow;
      final gardee = (await ref.read(offlinePlaylistsProvider.future))[id];
      if (gardee == null) rethrow;
      return gardee.entries;
    }
  },
);

class PlaylistActions {
  PlaylistActions(this._ref);

  final Ref _ref;

  PlaylistRepository get _repo => _ref.read(playlistRepositoryProvider);

  Future<int> create(String name) async {
    final id = await _repo.create(name);
    _ref.invalidate(playlistsProvider);
    return id;
  }

  Future<void> rename(int id, String name) async {
    await _repo.rename(id, name);
    _ref.invalidate(playlistsProvider);
    try {
      await _ref.read(offlinePlaylistsProvider.notifier).renommer(id, name);
    } catch (_) {}
  }

  Future<void> delete(int id) async {
    await _repo.delete(id);
    _ref.invalidate(playlistsProvider);
    try {
      await _ref.read(offlinePlaylistsProvider.notifier).oublier(id);
    } catch (_) {}
  }

  Future<void> addSong(int playlistId, int songId) async {
    await _repo.addSong(playlistId, songId);
    _ref.invalidate(playlistsProvider);
    _ref.invalidate(playlistSongsProvider(playlistId));
  }

  /// Ajoute tout un album à une playlist ; rend le nombre de titres ajoutés.
  Future<int> addAlbum(int playlistId, int albumId) async {
    final added = await _repo.addAlbum(playlistId, albumId);
    _ref.invalidate(playlistsProvider);
    _ref.invalidate(playlistSongsProvider(playlistId));
    return added;
  }

  /// La playlist portant ce nom, créée si elle n'existe pas encore.
  Future<int> ensureNamed(String name) async {
    final wanted = name.trim().toLowerCase();
    for (final playlist in await _repo.playlists()) {
      if (playlist.name.trim().toLowerCase() == wanted) return playlist.id;
    }
    return create(name);
  }

  Future<void> removeSong(int playlistId, int playlistSongId) async {
    await _repo.removeSong(playlistSongId);
    _ref.invalidate(playlistsProvider);
    _ref.invalidate(playlistSongsProvider(playlistId));
  }
}

final playlistActionsProvider = Provider<PlaylistActions>(PlaylistActions.new);
