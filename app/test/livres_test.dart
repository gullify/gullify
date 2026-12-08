// Livres audio (app 3.105.0, serveur 1.26.0) : ce que l'app lit du serveur,
// les fiches de piste dans le lecteur, la progression retenue en fond (piste,
// position, vitesse, livre fini), et la mise en forme des durées.
import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gullify/api/api_client.dart';
import 'package:gullify/api/livres_repository.dart';
import 'package:gullify/audio/audio_handler.dart';
import 'package:gullify/screens/livres_screen.dart' show serveurTropAncienPourLivres;
import 'package:gullify/state/livres.dart';
import 'package:gullify/state/player.dart';

class _FakeClient extends Fake implements ApiClient {
  _FakeClient(this.response);

  final dynamic response;
  final List<Map<String, dynamic>> calls = [];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    calls.add({'path': path, ...?query});
    return response;
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? body,
    Map<String, dynamic>? form,
    Map<String, dynamic>? query,
  }) async {
    calls.add({'path': path, ...?query, 'body': body});
    return response;
  }

  @override
  String mediaUrl(String relative) => 'https://maison.test/$relative?token=T';
}

/// Un dépôt sans réseau qui note les progressions reçues.
class _FakeLivres extends Fake implements LivresRepository {
  final envois = <Map<String, Object>>[];

  @override
  Future<void> sauverProgression(
    int id, {
    required int piste,
    required double position,
    required double vitesse,
    bool termine = false,
  }) async {
    envois.add({
      'id': id,
      'piste': piste,
      'position': position,
      'vitesse': vitesse,
      'termine': termine,
    });
  }

  @override
  Future<List<Livre>> lister() async => const [];
}

final _detailJson = <String, dynamic>{
  'id': 7,
  'titre': 'Tour du monde en quatre-vingts jours',
  'auteur': 'Jules Verne',
  'lecteur': 'Faris',
  'duree': 300,
  'nb_chapitres': 4,
  'nb_pistes': 2,
  'source': 'librivox',
  'source_id': '486',
  'couverture': 'api/v2/livres.php?action=couverture&k=abc',
  'progression': {
    'piste': 1,
    'position': 12.5,
    'vitesse': 1.25,
    'termine': false,
    'lu': 112,
    'pourcent': 37,
  },
  'description': 'Phileas Fogg parie.',
  'pistes': [
    {'rang': 0, 'chemin': 'Maxime/Livres audio/V/01.mp3', 'titre': 'Le pari', 'duree': 100.0},
    {'rang': 1, 'chemin': 'Maxime/Livres audio/V/02.m4b', 'titre': 'Le voyage', 'duree': 200.0},
  ],
  'chapitres': [
    {'rang': 0, 'piste': 0, 'debut': 0, 'fin': null, 'titre': 'Le pari'},
    {'rang': 1, 'piste': 1, 'debut': 0, 'fin': 60, 'titre': 'Suez'},
    {'rang': 2, 'piste': 1, 'debut': 60, 'fin': 120, 'titre': 'Bombay'},
    {'rang': 3, 'piste': 1, 'debut': 120, 'fin': 200, 'titre': 'Calcutta'},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('serveur', () {
    test('la fiche d\'un livre se lit en entier', () async {
      final client = _FakeClient(_detailJson);
      final d = await LivresRepository(client).detail(7);
      expect(client.calls.single, {'path': 'livres.php', 'action': 'detail', 'id': 7});
      expect(d.livre.titre, 'Tour du monde en quatre-vingts jours');
      expect(d.livre.deLibrivox, isTrue);
      expect(d.livre.enCours, isTrue);
      expect(d.livre.reste, 188);
      expect(d.livre.progression!.vitesse, 1.25);
      expect(d.pistes.map((p) => p.titre), ['Le pari', 'Le voyage']);
      expect(d.chapitres, hasLength(4));
    });

    test('le chapitre d\'une position', () {
      final d = LivreDetail.fromJson(_detailJson);
      expect(d.chapitreA(0, 50), 0);
      expect(d.chapitreA(1, 0), 1);
      expect(d.chapitreA(1, 59), 1);
      expect(d.chapitreA(1, 75), 2);
      expect(d.chapitreA(1, 190), 3);
    });

    test('la progression part avec piste, position et vitesse', () async {
      final client = _FakeClient({'ok': true});
      await LivresRepository(client).sauverProgression(
        7,
        piste: 1,
        position: 12.345,
        vitesse: 1.5,
      );
      expect(client.calls.single['action'], 'progression');
      expect(client.calls.single['body'], {
        'id': 7,
        'piste': 1,
        'position': 12.3,
        'vitesse': 1.5,
        'termine': false,
      });
    });

    test('LibriVox : recherche, fiche, téléchargement', () async {
      final client = _FakeClient({
        'livres': [
          {
            'id': 486,
            'titre': 'Tour du monde',
            'auteur': 'Jules Verne',
            'langue': 'French',
            'duree': 29121,
            'sections': 37,
            'couverture': 'https://archive.org/services/img/x',
            'livre_id': null,
            'telechargement': 'en_cours',
          },
        ],
        'total': 1,
        'catalogue': false,
      });
      final r = await LivresRepository(client).librivoxChercher('verne', toutesLangues: true);
      expect(client.calls.single['langue'], 'toutes');
      expect(r.catalogue, isFalse);
      expect(r.livres.single.telechargement, 'en_cours');
      expect(r.livres.single.livreId, isNull);
    });

    test('adresses : la piste par stream.php, la pochette avec le jeton', () {
      final repo = LivresRepository(_FakeClient(null));
      expect(repo.pisteUrl('Maxime/Livres audio/a b.mp3'),
          'https://maison.test/stream.php?path=Maxime%2FLivres+audio%2Fa+b.mp3?token=T');
      expect(repo.couvertureUrl('api/v2/livres.php?action=couverture&k=abc'),
          startsWith('https://maison.test/api/v2/livres.php'));
      expect(repo.couvertureUrl('https://archive.org/x'), 'https://archive.org/x');
      expect(repo.couvertureUrl(null), isNull);
    });
  });

  group('OHdio', () {
    test('catalogue : recherche et marques', () async {
      final client = _FakeClient({
        'livres': [
          {
            'id': 106144,
            'titre': 'Mourir de froid',
            'auteur': 'Nathalie Plaat',
            'genre': 'Roman',
            'couverture': 'https://images.radio-canada.ca/x.jpg',
            'vedette': true,
            'livre_id': 12,
          },
        ],
        'total': 362,
        'disponible': true,
      });
      final r = await LivresRepository(client).ohdioChercher('plaat', max: 500);
      expect(client.calls.single,
          {'path': 'livres.php', 'action': 'ohdio_chercher', 'q': 'plaat', 'offset': 0, 'max': 500});
      expect(r.total, 362);
      expect(r.livres.single.vedette, isTrue);
      expect(r.livres.single.livreId, 12);
      expect(r.livres.single.genre, 'Roman');
    });

    test('fiche et ajout', () async {
      final fiche = OhdioLivre.fromJson({
        'id': 5,
        'titre': 'Kamouraska',
        'auteur': 'Anne Hébert',
        'lecteur': 'Une comédienne',
        'duree': 6423,
        'parties': [
          {'rang': 1, 'titre': 'Partie 1', 'duree': 2700},
          {'rang': 2, 'titre': 'Partie 2', 'duree': 3723},
        ],
        'livre_id': null,
      });
      expect(fiche.parties.map((p) => p.duree), [2700, 3723]);
      expect(fiche.livreId, isNull);
      final client = _FakeClient({'livre_id': 31});
      expect(await LivresRepository(client).ohdioAjouter(5), 31);
      expect(client.calls.single['action'], 'ohdio_ajouter');
      expect(client.calls.single['body'], {'id': 5});
    });

    test('une piste OHdio joue chez Radio-Canada ; le web prend le fichier AAC', () {
      final repo = LivresRepository(_FakeClient(null));
      const hlsEtAac = LivrePiste(
          rang: 0, chemin: 'ohdio:1', titre: 'P1', url: 'https://rc/m.m3u8', urlWeb: 'https://rc/m.aac');
      const hlsSeul = LivrePiste(rang: 1, chemin: 'ohdio:2', titre: 'P2', url: 'https://rc/n.m3u8');
      const fichier = LivrePiste(rang: 0, chemin: 'Maxime/Livres audio/a.mp3', titre: 'A');
      expect(GullifyAudioHandler.livrePisteUrl(hlsEtAac, repo, web: false), 'https://rc/m.m3u8');
      expect(GullifyAudioHandler.livrePisteUrl(hlsEtAac, repo, web: true), 'https://rc/m.aac');
      expect(GullifyAudioHandler.livrePisteUrl(hlsSeul, repo, web: true), 'https://rc/n.m3u8');
      expect(GullifyAudioHandler.livrePisteUrl(fichier, repo, web: false), startsWith('https://maison.test/stream.php'));
      final d = LivreDetail.fromJson({
        ..._detailJson,
        'source': 'ohdio',
        'pistes': [
          {'rang': 0, 'chemin': 'ohdio:1', 'titre': 'P1', 'duree': 10, 'url': 'u', 'url_web': null},
        ],
      });
      expect(d.livre.deOhdio, isTrue);
      expect(d.pistes.single.url, 'u');
      expect(d.pistes.single.urlWeb, isNull);
    });
  });

  test('un serveur d\'avant les livres se reconnaît', () {
    // Certaines installations répondent la page de l'app web (200) à un fichier absent.
    expect(serveurTropAncienPourLivres(ApiException('bad_response', 'x', statusCode: 200)), isTrue);
    expect(serveurTropAncienPourLivres(ApiException('invalid_request', 'Action inconnue')), isTrue);
    expect(serveurTropAncienPourLivres(ApiException('network', 'x', statusCode: 404)), isTrue);
    expect(serveurTropAncienPourLivres(ApiException('not_found', 'Livre introuvable', statusCode: 404)), isFalse);
    expect(serveurTropAncienPourLivres(ApiException('network', 'délai')), isFalse);
  });

  group('lecteur', () {
    test('une piste de livre : titre du chapitre, livre en album, repères', () {
      final handler = GullifyAudioHandler();
      final d = LivreDetail.fromJson(_detailJson);
      final premiere = handler.livreMediaItem(d, d.pistes[0], url: 'u0');
      expect(premiere.title, 'Le pari');
      expect(premiere.album, 'Tour du monde en quatre-vingts jours');
      expect(premiere.artist, 'Jules Verne');
      expect(premiere.duration, const Duration(seconds: 100));
      expect(premiere.extras, {kLivre: 7, kLivrePiste: 0});
      // Une piste à plusieurs chapitres (M4B) garde son propre titre.
      final seconde = handler.livreMediaItem(d, d.pistes[1], url: 'u1');
      expect(seconde.title, 'Le voyage');
    });
  });

  group('progression retenue', () {
    ({
      _FakeLivres repo,
      StreamController<MediaItem?> items,
      StreamController<Duration> positions,
      StreamController<PlaybackState> etats,
      ProviderContainer container,
    }) rig(List<MediaItem> file) {
      final repo = _FakeLivres();
      final items = StreamController<MediaItem?>.broadcast();
      final positions = StreamController<Duration>.broadcast();
      final etats = StreamController<PlaybackState>.broadcast();
      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          livresRepositoryProvider.overrideWithValue(repo),
          currentMediaItemProvider.overrideWith((ref) => items.stream),
          positionProvider.overrideWith((ref) => positions.stream),
          playbackStateProvider.overrideWith((ref) => etats.stream),
          queueProvider.overrideWith((ref) => Stream.value(file)),
        ],
      );
      container.listen(livreProgressionSyncProvider, (_, _) {});
      container.listen(queueProvider, (_, _) {});
      addTearDown(() {
        container.dispose();
        items.close();
        positions.close();
        etats.close();
      });
      return (repo: repo, items: items, positions: positions, etats: etats, container: container);
    }

    MediaItem piste(int rang, {int secondes = 600}) => MediaItem(
          id: 'u$rang',
          title: 'Piste $rang',
          duration: Duration(seconds: secondes),
          extras: {kLivre: 7, kLivrePiste: rang},
        );

    Future<void> laisser() => Future<void>.delayed(Duration.zero);

    test('toutes les vingt secondes, et dès un recul', () async {
      final file = [piste(0), piste(1)];
      final r = rig(file);
      await laisser();
      r.items.add(file[0]);
      await laisser();
      r.repo.envois.clear(); // l'arrivée sur la piste
      r.positions.add(const Duration(seconds: 10));
      await laisser();
      expect(r.repo.envois, isEmpty);
      r.positions.add(const Duration(seconds: 21));
      await laisser();
      expect(r.repo.envois.single['position'], 21.0);
      expect(r.repo.envois.single['piste'], 0);
      expect(r.repo.envois.single['termine'], false);
      r.positions.add(const Duration(seconds: 6)); // -15 s
      await laisser();
      expect(r.repo.envois.last['position'], 6.0);
    });

    test('la pause écrit la position', () async {
      final file = [piste(0)];
      final r = rig(file);
      await laisser();
      r.items.add(file[0]);
      await laisser();
      r.positions.add(const Duration(seconds: 5));
      await laisser();
      r.repo.envois.clear();
      r.etats.add(PlaybackState(playing: true));
      await laisser();
      r.etats.add(PlaybackState(playing: false));
      await laisser();
      expect(r.repo.envois.single['position'], 5.0);
    });

    test('la fin de la dernière piste marque le livre fini', () async {
      final file = [piste(0), piste(1, secondes: 100)];
      final r = rig(file);
      await laisser();
      r.items.add(file[1]);
      await laisser();
      r.positions.add(const Duration(seconds: 90));
      await laisser();
      expect(r.repo.envois.last['termine'], true);
    });

    test('la fin d\'une piste qui n\'est pas la dernière ne finit rien', () async {
      final file = [piste(0, secondes: 100), piste(1)];
      final r = rig(file);
      await laisser();
      r.items.add(file[0]);
      await laisser();
      r.positions.add(const Duration(seconds: 90));
      await laisser();
      expect(r.repo.envois.last['termine'], false);
    });

    test('un titre de musique n\'est pas suivi', () async {
      final r = rig(const []);
      await laisser();
      r.items.add(const MediaItem(id: 'x', title: 'Chanson', extras: {'songId': 3}));
      await laisser();
      r.positions.add(const Duration(seconds: 120));
      await laisser();
      expect(r.repo.envois, isEmpty);
    });
  });

  group('mise en forme', () {
    test('durées', () {
      expect(dureeLivre(29121), '8 h 05');
      expect(dureeLivre(2520), '42 min');
      expect(dureeLivre(50), '50 s');
    });

    test('vitesses', () {
      expect(vitesseTexte(1), '1×');
      expect(vitesseTexte(1.25), '1,25×');
      expect(vitesseTexte(1.5), '1,5×');
      expect(vitesseTexte(0.8), '0,8×');
    });
  });
}
