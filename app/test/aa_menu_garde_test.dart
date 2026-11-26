// Android Auto et les coupures de réseau : le menu ne disparaît plus.
//
// Avant, une coupure d'un instant (Android Auto redemande alors l'écran)
// remplaçait l'accueil par ses seuls raccourcis et chaque catégorie par un
// « Réessayer » ; et un « Pour toi » qui tardait une fois disparaissait sans
// jamais revenir. Maintenant le dernier menu qui a marché reste, avec un
// « Actualiser », et se recharge tout seul au retour du signal.
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gullify/api/api_client.dart';
import 'package:gullify/api/library_repository.dart';
import 'package:gullify/api/pour_toi_repository.dart';
import 'package:gullify/audio/audio_handler.dart';
import 'package:gullify/models/album.dart';
import 'package:gullify/models/song.dart';

Song _song(int id, String title) => Song(
      id: id,
      title: title,
      filePath: '/musique/$id.mp3',
      artistName: 'Les Cowboys Fringants',
      duration: 200,
    );

class _Repository extends LibraryRepository {
  _Repository() : super(ApiClient(serverUrl: 'https://exemple.test'));

  bool online = true;

  void _reseau() {
    if (!online) throw ApiException('network', 'pas de réseau');
  }

  @override
  Future<List<Song>> recentSongs({int limit = 50}) async {
    _reseau();
    return [_song(1, 'Les étoiles filantes'), _song(2, 'Toune d\'automne')];
  }

  @override
  Future<List<Album>> recentAlbums({int limit = 20}) async {
    _reseau();
    return const [Album(id: 7, name: 'Break syndical', artistName: 'CF')];
  }

  @override
  Future<List<Album>> albums({
    int limit = 5000,
    int offset = 0,
    String? genre,
    String? origine,
    int? year,
  }) async {
    _reseau();
    return const [Album(id: 1, name: 'Un album', artistName: 'Quelqu\'un')];
  }
}

class _PourToi extends PourToiRepository {
  _PourToi()
      : super(
          ApiClient(serverUrl: 'https://exemple.test'),
          LibraryRepository(ApiClient(serverUrl: 'https://exemple.test')),
        );

  bool online = true;
  int echecsRayon = 0;
  int appelsRayon = 0;

  @override
  Future<PourToiAccueil> accueil() async {
    if (!online) throw ApiException('network', 'pas de réseau');
    return const PourToiAccueil(rayons: [
      Rayon(id: 1, type: 'mix', titre: 'Mix Québécois', nombre: 45),
      Rayon(id: 2, type: 'mix', titre: 'Mix Ska', nombre: 44),
    ]);
  }

  @override
  Future<RayonDetail> rayon(int id) async {
    appelsRayon++;
    if (echecsRayon > 0) {
      echecsRayon--;
      throw ApiException('network', 'pas de réseau');
    }
    return RayonDetail(
      rayon: Rayon(id: id, type: 'mix', titre: 'Mix'),
      // Vide : le lecteur n'existe pas hors téléphone, on vérifie l'aiguillage.
      titres: const [],
    );
  }
}

Directory _tempDir() {
  final dir = Directory.systemTemp.createTempSync('gullify_menu_garde');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

GullifyAudioHandler _handler(_Repository repo, _PourToi pourToi, Directory dir) {
  final handler = GullifyAudioHandler();
  addTearDown(handler.player.dispose);
  handler.reloadDelays = const [Duration(milliseconds: 5)];
  handler.accueilAttente = const Duration(milliseconds: 20);
  handler.rayonReessai = const Duration(milliseconds: 5);
  handler.resume.useDirectoryForTest(dir);
  handler.menus.dossier = dir;
  handler.repository = repo;
  handler.pourToiRepository = pourToi;
  return handler;
}

String? _section(MediaItem m) =>
    m.extras?[GullifyAudioHandler.titreDeSection] as String?;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('une coupure garde l\'accueil entier, mix compris, avec « Actualiser »',
      () async {
    final repo = _Repository();
    final pourToi = _PourToi();
    final h = _handler(repo, pourToi, _tempDir());

    final avant = await h.getChildren(BrowseIds.home);
    expect(avant.map((m) => m.title), contains('Mix Québécois'));

    repo.online = false;
    pourToi.online = false;
    final pendant = await h.getChildren(BrowseIds.home);

    expect(pendant.map((m) => m.title),
        containsAll(<String>['Mix Québécois', 'Mix Ska', 'Break syndical']));
    final actualiser =
        pendant.firstWhere((m) => m.id == BrowseIds.retry(BrowseIds.home));
    expect(actualiser.title, 'Actualiser');
    // Dans « Pour la route », en haut de l'écran : à portée de doigt.
    expect(_section(actualiser), GullifyAudioHandler.sectionRoute);
  });

  test('« Actualiser » recharge l\'accueil dès que le serveur répond',
      () async {
    final repo = _Repository();
    final pourToi = _PourToi();
    final h = _handler(repo, pourToi, _tempDir());
    await h.getChildren(BrowseIds.home);
    repo.online = false;
    await h.getChildren(BrowseIds.home);

    repo.online = true;
    final apres = await h.getChildren(BrowseIds.retry(BrowseIds.home));
    expect(apres.map((m) => m.title), contains('Mix Québécois'));
    expect(apres.map((m) => m.title), isNot(contains('Actualiser')));
  });

  test('une catégorie déjà vue reste à l\'écran pendant la coupure', () async {
    final repo = _Repository();
    final h = _handler(repo, _PourToi(), _tempDir());
    expect((await h.getChildren(BrowseIds.albums)).map((m) => m.title),
        contains('Un album'));

    repo.online = false;
    final pendant = await h.getChildren(BrowseIds.albums);
    expect(pendant.first.id, BrowseIds.retry(BrowseIds.albums));
    expect(pendant.map((m) => m.title), contains('Un album'));
  });

  test('« Pour toi » qui tarde seul : les mix d\'avant restent', () async {
    final repo = _Repository();
    final pourToi = _PourToi();
    final h = _handler(repo, pourToi, _tempDir());
    await h.getChildren(BrowseIds.home);

    pourToi.online = false; // la bibliothèque répond, Pour toi non
    final home = await h.getChildren(BrowseIds.home);
    expect(
      home.where((m) => _section(m) == GullifyAudioHandler.sectionPourToi)
          .map((m) => m.title),
      ['Mix Québécois', 'Mix Ska'],
    );
  });

  test('relancée sans réseau, l\'app retrouve l\'accueil sur le disque',
      () async {
    final dir = _tempDir();
    final repo = _Repository();
    final h1 = _handler(repo, _PourToi(), dir);
    await h1.getChildren(BrowseIds.home);
    await h1.menus.ecrituresFinies();

    final horsLigne = _Repository()..online = false;
    final h2 = _handler(horsLigne, _PourToi()..online = false, dir);
    final home = await h2.getChildren(BrowseIds.home);
    expect(home.map((m) => m.title), contains('Mix Québécois'));
  });

  test('lancer un mix survit à une coupure d\'un instant', () async {
    final pourToi = _PourToi()..echecsRayon = 2;
    final h = _handler(_Repository(), pourToi, _tempDir());
    await h.playFromMediaId('POURTOI_1');
    // Deux échecs, puis le troisième essai obtient le mix.
    expect(pourToi.appelsRayon, 3);
    expect(h.playbackState.value.processingState, AudioProcessingState.idle);
  });

  test('déconnexion : le menu gardé est oublié', () async {
    final dir = _tempDir();
    final repo = _Repository();
    final h = _handler(repo, _PourToi(), dir);
    await h.getChildren(BrowseIds.home);
    await h.menus.ecrituresFinies();
    await h.menus.oublier();
    expect(await h.menus.lire(BrowseIds.home), isNull);
    expect(File('${dir.path}/aa_menu.json').existsSync(), isFalse);
  });
}
