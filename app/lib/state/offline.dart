import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../models/song.dart';
import 'library.dart';

bool get offlineSupported => !kIsWeb;

/// Pourquoi un titre est sur le téléphone : demandé à la main (menu du titre,
/// album) ou gardé par une playlist suivie (`pl:<id>`). Un titre ne quitte le
/// téléphone que quand plus aucune raison ne le retient.
const kSourceManuelle = 'manual';
String sourcePlaylist(int playlistId) => 'pl:$playlistId';

class OfflineSong {
  const OfflineSong({
    required this.song,
    required this.localPath,
    required this.size,
    this.sources = const {kSourceManuelle},
  });

  factory OfflineSong.fromJson(Map<String, dynamic> j) => OfflineSong(
        song: Song.fromJson(j['song'] as Map<String, dynamic>),
        localPath: j['localPath'] as String,
        size: (j['size'] as num?)?.toInt() ?? 0,
        // Un index d'avant les playlists n'a pas de raisons : tout y a été
        // téléchargé à la main.
        sources: {
          for (final x in (j['sources'] as List<dynamic>? ?? const []))
            x as String,
        }..removeWhere((x) => x.isEmpty),
      ).normalise();

  final Song song;
  final String localPath;
  final int size;
  final Set<String> sources;

  OfflineSong normalise() => sources.isEmpty
      ? OfflineSong(
          song: song,
          localPath: localPath,
          size: size,
          sources: const {kSourceManuelle},
        )
      : this;

  OfflineSong withSources(Set<String> next) => OfflineSong(
        song: song,
        localPath: localPath,
        size: size,
        sources: next,
      );

  Map<String, dynamic> toJson() => {
        'song': song.toJson(),
        'localPath': localPath,
        'size': size,
        'sources': sources.toList(),
      };
}

/// Où se rangent les téléchargements. Les essais le remplacent par un dossier
/// jetable (pas de plugin de dossiers hors téléphone).
final offlineDirProvider = Provider<Future<Directory> Function()>((ref) {
  Directory? dir;
  return () async {
    if (dir != null) return dir!;
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory('${docs.path}/offline');
    await d.create(recursive: true);
    return dir = d;
  };
});

/// Ce qui descend un fichier du serveur vers le téléphone (remplacé par les
/// essais, qui n'ont pas de réseau).
final offlineFetcherProvider =
    Provider<Future<void> Function(String url, String path)>(
  (ref) => (url, path) async {
    await Dio().download(url, path);
  },
);

/// Downloaded songs, keyed by song id. Index persisted as JSON next to the
/// audio files in `<documents>/offline/`.
class OfflineManager extends AsyncNotifier<Map<int, OfflineSong>> {
  Future<Directory> _offlineDir() => ref.read(offlineDirProvider)();

  /// Les téléchargements en cours, par titre : deux demandes pour le même
  /// titre (à la main pendant qu'une playlist se remplit) n'en font qu'un.
  final _enCours = <int, Future<void>>{};

  File _indexFile(Directory d) => File('${d.path}/index.json');

  @override
  Future<Map<int, OfflineSong>> build() async {
    if (!offlineSupported) return {};
    final f = _indexFile(await _offlineDir());
    if (!f.existsSync()) return {};
    try {
      final list = jsonDecode(await f.readAsString()) as List<dynamic>;
      return {
        for (final e in list.map(
          (e) => OfflineSong.fromJson(e as Map<String, dynamic>),
        ))
          if (File(e.localPath).existsSync()) e.song.id: e,
      };
    } catch (_) {
      return {};
    }
  }

  /// Les écritures de l'index se suivent : deux à la fois se mélangeraient.
  Future<void> _ecritures = Future<void>.value();

  /// L'état change TOUT DE SUITE (avant la moindre attente) : celui qui lit
  /// ensuite l'index voit toujours le dernier mot, et deux téléchargements
  /// rapprochés ne s'écrasent pas. Le fichier suit, dans l'ordre.
  Future<void> _commit(Map<int, OfflineSong> map) {
    state = AsyncData(map);
    final json = jsonEncode([for (final o in map.values) o.toJson()]);
    return _ecritures = _ecritures.then((_) async {
      final d = await _offlineDir();
      await _indexFile(d).writeAsString(json);
    });
  }

  /// Télécharge un titre pour la raison [source]. S'il est déjà là, la raison
  /// s'ajoute simplement à celles qui le retiennent.
  Future<void> download(Song song, {String source = kSourceManuelle}) async {
    if (!offlineSupported) return;
    final enCours = _enCours[song.id];
    if (enCours != null) {
      await enCours;
    } else {
      final travail = _fetch(song);
      _enCours[song.id] = travail;
      try {
        await travail;
      } finally {
        _enCours.remove(song.id);
      }
    }
    // L'état est relu APRÈS l'attente : d'autres téléchargements ont pu
    // s'inscrire entre-temps, et ne doivent pas être écrasés.
    final current = Map<int, OfflineSong>.of(state.value ?? {});
    final have = current[song.id];
    if (have == null || have.sources.contains(source)) return;
    current[song.id] = have.withSources({...have.sources, source});
    await _commit(current);
  }

  Future<void> _fetch(Song song) async {
    if ((state.value ?? {}).containsKey(song.id)) return;
    final d = await _offlineDir();
    final dot = song.filePath.lastIndexOf('.');
    final ext = dot >= 0 ? song.filePath.substring(dot + 1) : 'mp3';
    final path = '${d.path}/${song.id}.$ext';
    final url = ref.read(libraryRepositoryProvider).streamUrl(song);
    try {
      await ref.read(offlineFetcherProvider)(url, path);
    } catch (_) {
      // Un fichier à moitié descendu ne doit pas rester là.
      try {
        await File(path).delete();
      } catch (_) {}
      rethrow;
    }
    final current = Map<int, OfflineSong>.of(state.value ?? {});
    current[song.id] = OfflineSong(
      song: song,
      localPath: path,
      size: File(path).lengthSync(),
      sources: const {},
    );
    await _commit(current);
  }

  Future<void> downloadAll(List<Song> songs, {String source = kSourceManuelle}) async {
    for (final s in songs) {
      await download(s, source: source);
    }
  }

  /// [source] ne retient plus ces titres. Ceux que personne d'autre ne
  /// retient quittent le téléphone.
  Future<void> release(Iterable<int> songIds, String source) async {
    final current = Map<int, OfflineSong>.of(state.value ?? {});
    final aSupprimer = <String>[];
    var change = false;
    for (final id in songIds) {
      final o = current[id];
      if (o == null || !o.sources.contains(source)) continue;
      final left = {...o.sources}..remove(source);
      change = true;
      if (left.isEmpty) {
        current.remove(id);
        aSupprimer.add(o.localPath);
      } else {
        current[id] = o.withSources(left);
      }
    }
    if (!change) return;
    // L'index d'abord, les fichiers ensuite : rien d'attendu entre la lecture
    // de l'état et son changement.
    final fini = _commit(current);
    for (final chemin in aSupprimer) {
      try {
        await File(chemin).delete();
      } catch (_) {}
    }
    await fini;
  }

  Future<void> remove(int songId) async {
    final current = Map<int, OfflineSong>.of(state.value ?? {});
    final removed = current.remove(songId);
    final fini = _commit(current);
    if (removed != null) {
      try {
        await File(removed.localPath).delete();
      } catch (_) {}
    }
    await fini;
  }

  Future<void> clear() async {
    final current = state.value ?? {};
    for (final o in current.values) {
      try {
        await File(o.localPath).delete();
      } catch (_) {}
    }
    await _commit({});
  }

  int totalSize() => (state.value?.values ?? const Iterable<OfflineSong>.empty())
      .fold(0, (sum, o) => sum + o.size);
}

final offlineProvider =
    AsyncNotifierProvider<OfflineManager, Map<int, OfflineSong>>(
  OfflineManager.new,
);
