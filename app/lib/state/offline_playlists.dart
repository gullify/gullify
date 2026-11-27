import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/playlist_repository.dart';
import '../models/song.dart';
import 'offline.dart';
import 'playlists.dart';

/// Une playlist « gardée sur le téléphone » : sa liste (dans l'ordre) est
/// retenue ici pour que l'écran s'ouvre sans réseau, et ses titres sont
/// téléchargés — ceux qu'on y ajoutera plus tard aussi.
class FollowedPlaylist {
  const FollowedPlaylist({
    required this.id,
    required this.name,
    required this.entries,
  });

  factory FollowedPlaylist.fromJson(Map<String, dynamic> j) => FollowedPlaylist(
        id: (j['id'] as num).toInt(),
        name: j['name'] as String,
        entries: [
          for (final e in (j['entries'] as List<dynamic>).cast<Map<String, dynamic>>())
            PlaylistEntry(
              song: Song.fromJson(e['song'] as Map<String, dynamic>),
              playlistSongId: (e['psid'] as num).toInt(),
            ),
        ],
      );

  final int id;
  final String name;
  final List<PlaylistEntry> entries;

  List<Song> get songs => [for (final e in entries) e.song];

  FollowedPlaylist copyWith({String? name, List<PlaylistEntry>? entries}) =>
      FollowedPlaylist(
        id: id,
        name: name ?? this.name,
        entries: entries ?? this.entries,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'entries': [
          for (final e in entries)
            {'song': e.song.toJson(), 'psid': e.playlistSongId},
        ],
      };
}

/// Le réseau, du point de vue des téléchargements automatiques : on ne
/// descend des titres tout seul que sur un réseau sans compteur (Wi-Fi,
/// câble). Remplacé par les essais.
class OfflineNetwork {
  const OfflineNetwork();

  Future<bool> unmetered() async {
    try {
      final c = await Connectivity().checkConnectivity();
      return c.contains(ConnectivityResult.wifi) ||
          c.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return false; // dans le doute, on ménage les données du forfait
    }
  }

  /// Un changement de réseau (retour du Wi-Fi) : de quoi relancer la mise à jour.
  Stream<void> changes() =>
      Connectivity().onConnectivityChanged.map((_) {});
}

final offlineNetworkProvider =
    Provider<OfflineNetwork>((ref) => const OfflineNetwork());

/// Où en est le téléchargement d'une playlist : « 12 / 40 ».
class SyncProgress {
  const SyncProgress(this.done, this.total);
  final int done;
  final int total;
}

class OfflineProgress extends Notifier<Map<int, SyncProgress>> {
  @override
  Map<int, SyncProgress> build() => const {};

  void set(int id, SyncProgress? p) {
    final next = Map<int, SyncProgress>.of(state);
    if (p == null) {
      next.remove(id);
    } else {
      next[id] = p;
    }
    state = next;
  }
}

final offlineProgressProvider =
    NotifierProvider<OfflineProgress, Map<int, SyncProgress>>(
  OfflineProgress.new,
);

class OfflinePlaylists extends AsyncNotifier<Map<int, FollowedPlaylist>> {
  /// Les playlists en cours de remplissage : une seule passe à la fois.
  final _occupees = <int>{};

  Future<File> _fichier() async {
    final d = await ref.read(offlineDirProvider)();
    return File('${d.path}/playlists.json');
  }

  @override
  Future<Map<int, FollowedPlaylist>> build() async {
    if (!offlineSupported) return {};
    try {
      final f = await _fichier();
      if (!f.existsSync()) return {};
      final list = jsonDecode(await f.readAsString()) as List<dynamic>;
      return {
        for (final e in list.cast<Map<String, dynamic>>())
          (e['id'] as num).toInt(): FollowedPlaylist.fromJson(e),
      };
    } catch (_) {
      return {}; // pas de dossier (essais), ou fichier abîmé
    }
  }

  /// Attend que le fichier soit lu. Ensuite, on lit l'état et on le change
  /// sans rien attendre entre les deux (`_ecrire` le pose avant d'écrire).
  Future<void> _pret() async {
    if (state.value == null) await future;
  }

  Future<void> _ecrire(Map<int, FollowedPlaylist> map) async {
    state = AsyncData(map);
    try {
      final f = await _fichier();
      await f.writeAsString(jsonEncode([for (final p in map.values) p.toJson()]));
    } catch (_) {
      // L'état en mémoire tient ; le fichier sera réécrit au prochain changement.
    }
  }

  bool suit(int id) => (state.value ?? const {}).containsKey(id);

  /// Garde cette playlist sur le téléphone, et télécharge ses titres.
  /// [entries] est la liste telle que l'écran la montre. Lève une exception si
  /// un titre n'a pas pu descendre (le reste est quand même téléchargé).
  Future<void> suivre(int id, String name, List<PlaylistEntry> entries) async {
    await _pret();
    final map = Map<int, FollowedPlaylist>.of(state.value ?? const {});
    map[id] = FollowedPlaylist(id: id, name: name, entries: entries);
    await _ecrire(map);
    await _remplir(id);
  }

  /// Ne plus garder cette playlist : ses titres que personne d'autre ne
  /// retient quittent le téléphone.
  Future<void> oublier(int id) async {
    await _pret();
    final map = Map<int, FollowedPlaylist>.of(state.value ?? const {});
    final p = map.remove(id);
    if (p == null) return;
    await _ecrire(map);
    await ref
        .read(offlineProvider.notifier)
        .release([for (final s in p.songs) s.id], sourcePlaylist(id));
  }

  /// Plus aucune playlist suivie (« Tout supprimer » des téléchargements :
  /// les fichiers sont déjà partis, il ne faut pas les redescendre).
  Future<void> toutOublier() async {
    await _ecrire({});
  }

  Future<void> renommer(int id, String name) async {
    await _pret();
    final map = Map<int, FollowedPlaylist>.of(state.value ?? const {});
    final p = map[id];
    if (p == null || p.name == name) return;
    map[id] = p.copyWith(name: name);
    await _ecrire(map);
  }

  /// Le serveur vient de donner la liste de cette playlist : on la retient, on
  /// relâche les titres qui n'y sont plus, et — si [telecharger] — on
  /// descend ceux qui manquent.
  Future<void> serveurDit(
    int id,
    List<PlaylistEntry> entries, {
    required bool telecharger,
  }) async {
    await _pret();
    final map = Map<int, FollowedPlaylist>.of(state.value ?? const {});
    final p = map[id];
    if (p == null) return;
    final partis = {for (final s in p.songs) s.id}
      ..removeAll([for (final e in entries) e.song.id]);
    map[id] = p.copyWith(entries: entries);
    await _ecrire(map);
    if (partis.isNotEmpty) {
      await ref
          .read(offlineProvider.notifier)
          .release(partis, sourcePlaylist(id));
    }
    if (telecharger) await _remplir(id, silencieux: true);
  }

  /// Compare chaque playlist suivie au serveur. Les ajouts ne se téléchargent
  /// que sur un réseau sans compteur, sauf si [force].
  Future<void> toutMettreAJour({bool force = false}) async {
    if (!offlineSupported) return;
    final libre = force || await ref.read(offlineNetworkProvider).unmetered();
    await _pret();
    for (final id in (state.value ?? const {}).keys.toList()) {
      await mettreAJour(id, telecharger: libre);
    }
  }

  Future<void> mettreAJour(int id, {required bool telecharger}) async {
    if (!suit(id)) return;
    try {
      final entries = await ref.read(playlistRepositoryProvider).songs(id);
      await serveurDit(id, entries, telecharger: telecharger);
    } on ApiException catch (e) {
      // Supprimée depuis un autre appareil : on ne la garde pas pour rien.
      if (e.code == 'not_found' || e.statusCode == 404) await oublier(id);
      // Sinon (pas de réseau, serveur muet) : on réessaiera.
    } catch (_) {}
  }

  /// Les titres de la playlist qui ne sont pas (encore) sur le téléphone.
  List<Song> manquants(FollowedPlaylist p) {
    final dessus = ref.read(offlineProvider).value ?? const {};
    return [
      for (final s in p.songs)
        if (!(dessus[s.id]?.sources.contains(sourcePlaylist(p.id)) ?? false)) s,
    ];
  }

  /// Descend ce qui manque. Un titre qui échoue n'arrête pas les autres.
  /// Lève [ApiException]-like seulement si [silencieux] est faux.
  Future<void> _remplir(int id, {bool silencieux = false}) async {
    if (!_occupees.add(id)) return;
    final progres = ref.read(offlineProgressProvider.notifier);
    var echecs = 0;
    try {
      await _pret();
      final p = (state.value ?? const {})[id];
      if (p == null) return;
      final aFaire = manquants(p);
      if (aFaire.isEmpty) return;
      final total = aFaire.length;
      var fait = 0;
      progres.set(id, SyncProgress(0, total));
      for (final s in aFaire) {
        // Retirée de la liste pendant qu'on télécharge : on s'arrête là.
        if (!suit(id)) break;
        try {
          await ref
              .read(offlineProvider.notifier)
              .download(s, source: sourcePlaylist(id));
        } catch (_) {
          echecs++;
        }
        fait++;
        progres.set(id, SyncProgress(fait, total));
      }
    } finally {
      progres.set(id, null);
      _occupees.remove(id);
    }
    if (echecs > 0 && !silencieux) {
      throw StateError('$echecs titre(s) non téléchargé(s)');
    }
  }

  /// « Télécharger maintenant » : ce qui attendait le Wi-Fi descend tout de suite.
  Future<void> completer(int id) => _remplir(id);
}

final offlinePlaylistsProvider =
    AsyncNotifierProvider<OfflinePlaylists, Map<int, FollowedPlaylist>>(
  OfflinePlaylists.new,
);

/// La mise à jour automatique des playlists suivies : à l'ouverture de l'app
/// et à chaque changement de réseau (retour du Wi-Fi). À regarder une fois,
/// depuis le coffre de l'app.
final offlineAutoSyncProvider = Provider<void>((ref) {
  if (!offlineSupported) return;
  final reseau = ref.read(offlineNetworkProvider);
  Timer? attente;
  void lancer() {
    attente?.cancel();
    // Les changements de réseau arrivent en rafale : une seule passe.
    attente = Timer(const Duration(seconds: 3), () {
      unawaited(
        ref.read(offlinePlaylistsProvider.notifier).toutMettreAJour(),
      );
    });
  }

  lancer();
  StreamSubscription<void>? abonnement;
  try {
    abonnement = reseau.changes().listen((_) => lancer());
  } catch (_) {}
  ref.onDispose(() {
    attente?.cancel();
    abonnement?.cancel();
  });
});
