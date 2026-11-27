// Garder une playlist sur le téléphone : ses titres se téléchargent, ceux
// qu'on y ajoute ensuite aussi (sur Wi-Fi), ceux qu'on en retire s'en vont
// sauf si autre chose les retient, et l'écran s'ouvre sans réseau.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gullify/api/api_client.dart';
import 'package:gullify/api/library_repository.dart';
import 'package:gullify/api/playlist_repository.dart';
import 'package:gullify/models/song.dart';
import 'package:gullify/state/library.dart';
import 'package:gullify/state/offline.dart';
import 'package:gullify/state/offline_playlists.dart';
import 'package:gullify/state/playlists.dart';

Song _song(int id) => Song(
      id: id,
      title: 'Titre $id',
      filePath: '/musique/$id.mp3',
      artistName: 'Un artiste',
      duration: 200,
    );

PlaylistEntry _entry(int id) =>
    PlaylistEntry(song: _song(id), playlistSongId: 1000 + id);

class _Lib extends LibraryRepository {
  _Lib() : super(ApiClient(serverUrl: 'https://exemple.test'));

  @override
  String streamUrl(Song song) => 'https://exemple.test/stream/${song.id}';
}

/// Le serveur : les playlists et leurs titres, qu'on modifie à la main.
class _Serveur extends PlaylistRepository {
  _Serveur() : super(ApiClient(serverUrl: 'https://exemple.test'));

  final listes = <int, List<PlaylistEntry>>{};
  bool enLigne = true;
  final disparues = <int>{};

  @override
  Future<List<Playlist>> playlists() async {
    if (!enLigne) throw ApiException('network', 'pas de réseau');
    return [
      for (final e in listes.entries)
        Playlist(id: e.key, name: 'Liste ${e.key}', songCount: e.value.length),
    ];
  }

  @override
  Future<List<PlaylistEntry>> songs(int playlistId) async {
    if (!enLigne) throw ApiException('network', 'pas de réseau');
    if (disparues.contains(playlistId)) {
      throw ApiException('not_found', 'Playlist not found', statusCode: 404);
    }
    return listes[playlistId] ?? const [];
  }
}

class _Reseau extends OfflineNetwork {
  _Reseau(this.wifi);
  bool wifi;

  @override
  Future<bool> unmetered() async => wifi;

  @override
  Stream<void> changes() => const Stream.empty();
}

class _Monde {
  _Monde(this.dir) {
    container = _conteneur();
  }

  final Directory dir;
  final serveur = _Serveur();
  final reseau = _Reseau(true);

  /// Ce que le « réseau » a servi : un titre par fichier, comptés.
  final servis = <String, int>{};

  /// Titres dont le téléchargement échoue.
  final enPanne = <int>{};

  late ProviderContainer container;

  ProviderContainer _conteneur() {
    final c = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        offlineDirProvider.overrideWithValue(() async => dir),
        offlineFetcherProvider.overrideWithValue((url, path) async {
          final id = int.parse(url.split('/').last);
          if (enPanne.contains(id)) throw ApiException('network', 'coupé');
          servis[url] = (servis[url] ?? 0) + 1;
          File(path).writeAsBytesSync(List.filled(64, id));
        }),
        libraryRepositoryProvider.overrideWithValue(_Lib()),
        playlistRepositoryProvider.overrideWithValue(serveur),
        offlineNetworkProvider.overrideWithValue(reseau),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  /// Comme un redémarrage de l'app : tout est relu sur le disque.
  void redemarrer() {
    container.dispose();
    container = _conteneur();
  }

  OfflinePlaylists get playlists =>
      container.read(offlinePlaylistsProvider.notifier);
  OfflineManager get offline => container.read(offlineProvider.notifier);

  Future<Map<int, OfflineSong>> surLeTelephone() =>
      container.read(offlineProvider.future);

  Future<Set<int>> ids() async => (await surLeTelephone()).keys.toSet();

  Future<void> suivre(int id, List<int> titres) async {
    serveur.listes[id] = [for (final t in titres) _entry(t)];
    await container.read(offlinePlaylistsProvider.future);
    await playlists.suivre(id, 'Liste $id', serveur.listes[id]!);
  }
}

Future<void> _laisserPasser() => Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('gullify_offline_playlists');
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  test('suivre une playlist télécharge tous ses titres, une fois chacun',
      () async {
    final m = _Monde(dir);
    await m.suivre(1, [1, 2, 3]);

    expect(await m.ids(), {1, 2, 3});
    final dessus = await m.surLeTelephone();
    expect(dessus[2]!.sources, {sourcePlaylist(1)});
    expect(File(dessus[2]!.localPath).existsSync(), isTrue);
    expect(m.servis.values, everyElement(1));
    expect(m.playlists.manquants((await m.container.read(offlinePlaylistsProvider.future))[1]!), isEmpty);
  });

  test('tout survit à un redémarrage : liste, ordre et raisons', () async {
    final m = _Monde(dir);
    await m.suivre(1, [3, 1, 2]);
    m.redemarrer();

    final gardees = await m.container.read(offlinePlaylistsProvider.future);
    expect(gardees[1]!.entries.map((e) => e.song.id), [3, 1, 2]);
    expect(gardees[1]!.name, 'Liste 1');
    expect((await m.surLeTelephone())[1]!.sources, {sourcePlaylist(1)});
  });

  test('un titre ajouté plus tard se télécharge tout seul sur le Wi-Fi',
      () async {
    final m = _Monde(dir);
    await m.suivre(1, [1, 2]);

    m.serveur.listes[1] = [_entry(1), _entry(2), _entry(9)];
    await m.playlists.toutMettreAJour();

    expect(await m.ids(), {1, 2, 9});
    expect((await m.surLeTelephone())[9]!.sources, {sourcePlaylist(1)});
  });

  test('sur données mobiles : la liste se met à jour, rien ne se télécharge',
      () async {
    final m = _Monde(dir);
    await m.suivre(1, [1]);
    m.reseau.wifi = false;

    m.serveur.listes[1] = [_entry(1), _entry(9)];
    await m.playlists.toutMettreAJour();

    final p = (await m.container.read(offlinePlaylistsProvider.future))[1]!;
    expect(p.entries.map((e) => e.song.id), [1, 9]);
    expect(await m.ids(), {1}); // 9 attend le Wi-Fi
    expect(m.playlists.manquants(p).map((s) => s.id), [9]);

    // Le bouton « télécharger ce qui manque » passe outre.
    await m.playlists.completer(1);
    expect(await m.ids(), {1, 9});
  });

  test('retour du Wi-Fi : ce qui attendait descend', () async {
    final m = _Monde(dir);
    await m.suivre(1, [1]);
    m.reseau.wifi = false;
    m.serveur.listes[1] = [_entry(1), _entry(9)];
    await m.playlists.toutMettreAJour();
    expect(await m.ids(), {1});

    m.reseau.wifi = true;
    await m.playlists.toutMettreAJour();
    expect(await m.ids(), {1, 9});
  });

  test('un titre retiré de la playlist quitte le téléphone', () async {
    final m = _Monde(dir);
    await m.suivre(1, [1, 2]);
    final chemin = (await m.surLeTelephone())[2]!.localPath;

    m.serveur.listes[1] = [_entry(1)];
    await m.playlists.toutMettreAJour();

    expect(await m.ids(), {1});
    expect(File(chemin).existsSync(), isFalse);
  });

  test('…sauf si un téléchargement à la main ou une autre playlist le garde',
      () async {
    final m = _Monde(dir);
    await m.offline.download(_song(2)); // à la main
    await m.suivre(1, [1, 2]);
    await m.suivre(2, [1, 3]);
    expect((await m.surLeTelephone())[2]!.sources,
        {kSourceManuelle, sourcePlaylist(1)});
    expect((await m.surLeTelephone())[1]!.sources,
        {sourcePlaylist(1), sourcePlaylist(2)});
    expect(m.servis.length, 3); // 1, 2 et 3 : jamais deux fois le même

    m.serveur.listes[1] = []; // la playlist 1 est vidée
    await m.playlists.toutMettreAJour();

    final dessus = await m.surLeTelephone();
    expect(dessus.keys.toSet(), {1, 2, 3});
    expect(dessus[2]!.sources, {kSourceManuelle});
    expect(dessus[1]!.sources, {sourcePlaylist(2)});
  });

  test('ne plus garder la playlist : ses titres partent, pas les autres',
      () async {
    final m = _Monde(dir);
    await m.offline.download(_song(2));
    await m.suivre(1, [1, 2]);
    await m.suivre(2, [1, 3]);

    await m.playlists.oublier(1);

    expect(await m.ids(), {1, 2, 3}); // 1 : liste 2 ; 2 : à la main
    await m.playlists.oublier(2);
    expect(await m.ids(), {2});
    expect(m.playlists.suit(1), isFalse);
  });

  test('un titre qui échoue n\'arrête pas les autres, et se reprend',
      () async {
    final m = _Monde(dir);
    m.enPanne.add(2);
    m.serveur.listes[1] = [_entry(1), _entry(2), _entry(3)];
    await m.container.read(offlinePlaylistsProvider.future);

    await expectLater(
      m.playlists.suivre(1, 'Liste 1', m.serveur.listes[1]!),
      throwsStateError,
    );
    expect(await m.ids(), {1, 3});
    final p = (await m.container.read(offlinePlaylistsProvider.future))[1]!;
    expect(m.playlists.manquants(p).map((s) => s.id), [2]);
    // Pas de fichier à moitié descendu.
    expect(dir.listSync().where((f) => f.path.endsWith('/2.mp3')), isEmpty);

    m.enPanne.clear();
    await m.playlists.completer(1);
    expect(await m.ids(), {1, 2, 3});
  });

  test('deux demandes pour le même titre ne le descendent qu\'une fois',
      () async {
    final m = _Monde(dir);
    await Future.wait([
      m.offline.download(_song(5)),
      m.offline.download(_song(5), source: sourcePlaylist(1)),
    ]);
    expect(m.servis.values.single, 1);
    expect((await m.surLeTelephone())[5]!.sources,
        {kSourceManuelle, sourcePlaylist(1)});
  });

  test('un index d\'avant les playlists : tout vient d\'un téléchargement à '
      'la main', () async {
    final fichier = File('${dir.path}/7.mp3')..writeAsBytesSync([1, 2, 3]);
    File('${dir.path}/index.json').writeAsStringSync(jsonEncode([
      {'song': _song(7).toJson(), 'localPath': fichier.path, 'size': 3},
    ]));
    final m = _Monde(dir);

    expect((await m.surLeTelephone())[7]!.sources, {kSourceManuelle});
    await m.offline.release([7], sourcePlaylist(1)); // rien ne le retenait
    expect(await m.ids(), {7});
  });

  test('une playlist supprimée ailleurs n\'est plus gardée', () async {
    final m = _Monde(dir);
    await m.suivre(1, [1, 2]);

    m.serveur.disparues.add(1);
    await m.playlists.toutMettreAJour();

    expect(m.playlists.suit(1), isFalse);
    expect(await m.ids(), isEmpty);
  });

  test('sans réseau, rien n\'est retiré ni perdu', () async {
    final m = _Monde(dir);
    await m.suivre(1, [1, 2]);

    m.serveur.enLigne = false;
    await m.playlists.toutMettreAJour();

    expect(m.playlists.suit(1), isTrue);
    expect(await m.ids(), {1, 2});
  });

  test('« Tout supprimer » : les playlists ne se retéléchargent pas', () async {
    final m = _Monde(dir);
    await m.suivre(1, [1, 2]);

    await m.playlists.toutOublier();
    await m.offline.clear();
    await m.playlists.toutMettreAJour();

    expect(await m.ids(), isEmpty);
    expect(m.playlists.suit(1), isFalse);
  });

  group('l\'écran s\'ouvre sans réseau', () {
    test('une playlist gardée se lit sur le téléphone, dans l\'ordre',
        () async {
      final m = _Monde(dir);
      await m.suivre(1, [3, 1, 2]);

      m.serveur.enLigne = false;
      final liste = await m.container.read(playlistSongsProvider(1).future);
      expect(liste.map((e) => e.song.id), [3, 1, 2]);
    });

    test('une playlist non gardée garde son erreur', () async {
      final m = _Monde(dir);
      m.serveur.enLigne = false;
      await expectLater(
        m.container.read(playlistSongsProvider(4).future),
        throwsA(isA<ApiException>()),
      );
    });

    test('une playlist supprimée n\'est pas servie de la copie', () async {
      final m = _Monde(dir);
      await m.suivre(1, [1]);
      m.serveur.disparues.add(1);
      await expectLater(
        m.container.read(playlistSongsProvider(1).future),
        throwsA(isA<ApiException>()),
      );
    });

    test('la liste des playlists rend celles qu\'on a gardées', () async {
      final m = _Monde(dir);
      await m.suivre(1, [1, 2]);

      m.serveur.enLigne = false;
      final listes = await m.container.read(playlistsProvider.future);
      expect(listes.map((p) => (p.id, p.name, p.songCount)),
          [(1, 'Liste 1', 2)]);
    });

    test('ouvrir la playlist (en ligne) met la copie à jour et télécharge',
        () async {
      final m = _Monde(dir);
      await m.suivre(1, [1]);

      m.serveur.listes[1] = [_entry(1), _entry(8)];
      await m.container.read(playlistSongsProvider(1).future);
      await _laisserPasser();

      expect(await m.ids(), {1, 8});
    });
  });

  test('renommer met à jour le nom gardé', () async {
    final m = _Monde(dir);
    await m.suivre(1, [1]);
    await m.playlists.renommer(1, 'Route du dimanche');
    m.redemarrer();
    expect(
      (await m.container.read(offlinePlaylistsProvider.future))[1]!.name,
      'Route du dimanche',
    );
  });
}
