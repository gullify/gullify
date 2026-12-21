// Bouton « lecture » du casque, de la montre ou de la voiture, app fermée
// (3.109.0, Tempus #1440) : le système réveille l'app et appelle play() sur un
// lecteur vide. Avant, rien ne se passait ; la dernière écoute reprend
// maintenant, au titre et à la seconde près.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gullify/api/library_repository.dart';
import 'package:gullify/audio/audio_handler.dart';
import 'package:gullify/audio/resume_store.dart';
import 'package:gullify/models/song.dart';

Song _song(int id, String title) => Song(
      id: id,
      title: title,
      filePath: '/musique/$id.mp3',
      artistName: 'Un artiste',
      albumName: 'Un album',
      duration: 200,
    );

class _FakeRepo extends Fake implements LibraryRepository {}

/// Le vrai lecteur, sauf qu'il note la file au lieu de la faire jouer
/// (pas d'ExoPlayer dans un essai).
class _Espion extends GullifyAudioHandler {
  final lancements = <({List<Song> songs, int index, Duration? position})>[];

  @override
  Future<void> playSongs(
    List<Song> songs, {
    int startIndex = 0,
    Duration? startPosition,
  }) async {
    // Le temps d'aller chercher la session, pour le double appui.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    lancements.add((songs: songs, index: startIndex, position: startPosition));
  }
}

Future<_Espion> _handler({bool ecoute = true}) async {
  final dir = Directory.systemTemp.createTempSync('gullify_bouton');
  addTearDown(() => dir.deleteSync(recursive: true));
  if (ecoute) {
    final store = ResumeStore()..useDirectoryForTest(dir);
    await store.remember([_song(1, 'Premier'), _song(2, 'Deuxième')], index: 1);
    await store.rememberPosition(const Duration(seconds: 73), songId: 2);
  }
  final handler = _Espion();
  addTearDown(handler.player.dispose);
  handler.resume.useDirectoryForTest(dir);
  handler.setLocalLibrary(mode: false);
  handler.repository = _FakeRepo();
  return handler;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('« lecture » sur un lecteur vide reprend la dernière écoute', () async {
    final handler = await _handler();

    await handler.play();

    expect(handler.lancements, hasLength(1));
    final l = handler.lancements.single;
    expect([for (final s in l.songs) s.title], ['Premier', 'Deuxième']);
    expect(l.index, 1);
    expect(l.position, const Duration(seconds: 73));
  });

  test('deux appuis rapprochés ne lancent la reprise qu\'une fois', () async {
    final handler = await _handler();

    await Future.wait([handler.play(), handler.play()]);

    expect(handler.lancements, hasLength(1));
  });

  test('rien à reprendre : il ne se passe rien, sans erreur', () async {
    final handler = await _handler(ecoute: false);

    await handler.play();

    expect(handler.lancements, isEmpty);
  });
}
