// « Reprendre ta musique » (3.108.0) : sur l'accueil, la carte qui relance
// d'un tap la file d'avant la fermeture de l'app, au titre et à la seconde
// près. Elle ne paraît que lecteur vide, et jamais sans écoute retenue.
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gullify/audio/audio_handler.dart';
import 'package:gullify/audio/resume_store.dart';
import 'package:gullify/models/song.dart';
import 'package:gullify/state/player.dart';
import 'package:gullify/widgets/musique_reprendre.dart';

Song _song(int id, String title) => Song(
      id: id,
      title: title,
      filePath: '/musique/$id.mp3',
      artistName: 'Les Vents du Nord',
      albumName: 'Un album',
      duration: 238,
    );

/// Lecteur de papier : la vraie reprise est éprouvée par
/// aa_resume_root_test.dart ; ici on veut savoir si la carte l'appelle.
class _FakeHandler extends Fake implements GullifyAudioHandler {
  _FakeHandler(this.resume, {this.reussit = true});

  @override
  final ResumeStore resume;
  final bool reussit;
  int relances = 0;

  @override
  Future<ResumePoint?> pointDeReprise() => resume.load();

  @override
  Future<bool> reprendreMusique() async {
    relances++;
    return reussit;
  }
}

Future<ResumeStore> _store({bool ecoute = true}) async {
  final dir = Directory.systemTemp.createTempSync('gullify_carte');
  addTearDown(() => dir.deleteSync(recursive: true));
  final store = ResumeStore()..useDirectoryForTest(dir);
  if (ecoute) {
    final songs = [_song(1, 'Avant'), _song(2, 'Matin clair')];
    await store.remember(songs, index: 1);
    await store.rememberPosition(const Duration(seconds: 102), songId: 2);
    // Une autre instance relit le disque, comme l'app au démarrage. Lue ici,
    // hors de l'horloge factice des essais d'écran (pas de vraie E/S là-bas).
    final relu = ResumeStore()..useDirectoryForTest(dir);
    await relu.load();
    return relu;
  }
  await store.load();
  return store;
}

Future<void> _pump(
  WidgetTester tester,
  GullifyAudioHandler handler, {
  MediaItem? enCours,
}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      audioHandlerProvider.overrideWithValue(handler),
      currentMediaItemProvider.overrideWith((ref) => Stream.value(enCours)),
    ],
    child: const MaterialApp(home: Scaffold(body: MusiqueReprendre())),
  ));
  // Le flux du titre courant, puis la lecture du disque.
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('elle montre ce qu\'on écoutait, là où on l\'a laissé',
      (tester) async {
    final store = await tester.runAsync(() => _store());
    await _pump(tester, _FakeHandler(store!));

    expect(find.text('REPRENDRE TA MUSIQUE'), findsOneWidget);
    expect(find.text('Matin clair'), findsOneWidget);
    expect(find.text('Les Vents du Nord · 1:42 sur 3:58'), findsOneWidget);
    final barre = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(barre.value, closeTo(102 / 238, 0.01));
  });

  testWidgets('rien du tout tant qu\'on n\'a jamais rien écouté',
      (tester) async {
    final store = await tester.runAsync(() => _store(ecoute: false));
    await _pump(tester, _FakeHandler(store!));

    expect(find.text('REPRENDRE TA MUSIQUE'), findsNothing);
  });

  testWidgets('cachée quand le lecteur a déjà quelque chose', (tester) async {
    final store = await tester.runAsync(() => _store());
    await _pump(
      tester,
      _FakeHandler(store!),
      enCours: const MediaItem(id: 'x', title: 'Une radio'),
    );

    expect(find.text('REPRENDRE TA MUSIQUE'), findsNothing);
  });

  testWidgets('un tap relance la reprise', (tester) async {
    final store = await tester.runAsync(() => _store());
    final handler = _FakeHandler(store!);
    await _pump(tester, handler);

    await tester.tap(find.byTooltip('Reprendre'));
    await tester.pump();
    expect(handler.relances, 1);
    expect(find.byType(SnackBar), findsNothing);

    // Toute la carte se touche, pas seulement le bouton rond.
    await tester.tap(find.text('Matin clair'));
    await tester.pump();
    expect(handler.relances, 2);
  });

  testWidgets('une reprise impossible le dit', (tester) async {
    final store = await tester.runAsync(() => _store());
    final handler = _FakeHandler(store!, reussit: false);
    await _pump(tester, handler);

    await tester.tap(find.byTooltip('Reprendre'));
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Cette écoute ne peut pas repartir pour l\'instant.'),
      findsOneWidget,
    );
  });

  testWidgets('elle disparaît quand la reprise est oubliée (changement de '
      'source)', (tester) async {
    final store = await tester.runAsync(() => _store());
    await _pump(tester, _FakeHandler(store!));
    expect(find.text('REPRENDRE TA MUSIQUE'), findsOneWidget);

    await tester.runAsync(store.forget);
    await tester.pump();
    await tester.pump();
    expect(find.text('REPRENDRE TA MUSIQUE'), findsNothing);
  });

  test('le vrai lecteur rend la reprise gardée sur le disque', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final store = await _store();
    final handler = GullifyAudioHandler();
    addTearDown(handler.player.dispose);
    final dir = Directory.systemTemp.createTempSync('gullify_carte_vrai');
    addTearDown(() => dir.deleteSync(recursive: true));
    final ecrit = ResumeStore()..useDirectoryForTest(dir);
    await ecrit.remember([_song(5, 'Cinq')], index: 0);
    handler.resume.useDirectoryForTest(dir);

    final point = await handler.pointDeReprise();
    expect(point?.song.title, 'Cinq');
    expect(await store.load(), isNotNull);
  });
}
