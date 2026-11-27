// L'écran d'une playlist : le bouton « Télécharger », la ligne qui dit ce que
// le téléphone garde, et la confirmation avant de tout retirer.
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gullify/api/api_client.dart';
import 'package:gullify/api/library_repository.dart';
import 'package:gullify/api/playlist_repository.dart';
import 'package:gullify/models/song.dart';
import 'package:gullify/screens/playlist_screen.dart';
import 'package:gullify/state/library.dart';
import 'package:gullify/state/offline.dart';
import 'package:gullify/state/offline_playlists.dart';
import 'package:gullify/state/player.dart';
import 'package:gullify/state/playlists.dart';
import 'package:gullify/theme.dart';

const _entries = [
  PlaylistEntry(
    song: Song(id: 1, title: 'Lumière de juillet', filePath: 'a.mp3',
        duration: 222, artistName: 'Les Brumes'),
    playlistSongId: 11,
  ),
  PlaylistEntry(
    song: Song(id: 2, title: 'Petit matin', filePath: 'b.mp3',
        duration: 245, artistName: 'Orchestre du Quai'),
    playlistSongId: 12,
  ),
];

class _FakePlayerActions extends Fake implements PlayerActions {}

class _Lib extends LibraryRepository {
  _Lib() : super(ApiClient(serverUrl: 'https://exemple.test'));

  @override
  String streamUrl(Song song) => 'https://exemple.test/stream/${song.id}';
}

class _Reseau extends OfflineNetwork {
  @override
  Future<bool> unmetered() async => true;

  @override
  Stream<void> changes() => const Stream.empty();
}

Widget _app(Directory dir, {Set<int> enPanne = const {}}) => ProviderScope(
      overrides: [
        playerActionsProvider.overrideWithValue(_FakePlayerActions()),
        currentMediaItemProvider
            .overrideWith((ref) => Stream<MediaItem?>.value(null)),
        playbackStateProvider
            .overrideWith((ref) => Stream.value(PlaybackState())),
        playlistSongsProvider(5).overrideWith((ref) async => _entries),
        offlineDirProvider.overrideWithValue(() async => dir),
        offlineFetcherProvider.overrideWithValue((url, path) async {
          if (enPanne.contains(int.parse(url.split('/').last))) {
            throw ApiException('network', 'coupé');
          }
          File(path).writeAsBytesSync([1, 2, 3]);
        }),
        libraryRepositoryProvider.overrideWithValue(_Lib()),
        offlineNetworkProvider.overrideWithValue(_Reseau()),
      ],
      child: MaterialApp(
        theme: gullifyThemeFor(GullifyAccent.indigo, dark: false),
        home: const PlaylistScreen(playlistId: 5, name: 'Route du dimanche'),
      ),
    );

/// Les fichiers sont de vraies écritures : on laisse le temps réel passer,
/// puis l'écran se redessine.
Future<void> _laisserFaire(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _bouton(String infobulle) => find.byTooltip(infobulle);

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('gullify_playlist_telecharger');
    addTearDown(() => dir.deleteSync(recursive: true));
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher.views.first;
    view.physicalSize = const Size(1200, 3000);
    view.devicePixelRatio = 2.0;
  });

  tearDown(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  testWidgets('télécharger, voir la ligne, puis retirer avec confirmation',
      (tester) async {
    await tester.pumpWidget(_app(dir));
    await _laisserFaire(tester);

    // Avant : un bouton, aucune ligne.
    expect(_bouton('Télécharger la playlist'), findsOneWidget);
    expect(find.textContaining('Téléchargée ·'), findsNothing);

    await tester.tap(_bouton('Télécharger la playlist'));
    await _laisserFaire(tester);

    expect(_bouton('Télécharger la playlist'), findsNothing);
    expect(
      _bouton('Téléchargée — toucher pour la retirer du téléphone'),
      findsOneWidget,
    );
    expect(
      find.text('Téléchargée · 2 titres — '
          'les titres ajoutés plus tard se téléchargent aussi.'),
      findsOneWidget,
    );
    expect(dir.listSync().where((f) => f.path.endsWith('.mp3')), hasLength(2));

    // Retirer demande confirmation : « Annuler » ne change rien.
    await tester.tap(
      _bouton('Téléchargée — toucher pour la retirer du téléphone'),
    );
    await _laisserFaire(tester);
    expect(find.text('Retirer du téléphone ?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await _laisserFaire(tester);
    expect(find.textContaining('Téléchargée ·'), findsOneWidget);

    await tester.tap(
      _bouton('Téléchargée — toucher pour la retirer du téléphone'),
    );
    await _laisserFaire(tester);
    await tester.tap(find.text('Retirer'));
    await _laisserFaire(tester);

    expect(_bouton('Télécharger la playlist'), findsOneWidget);
    expect(find.textContaining('Téléchargée ·'), findsNothing);
    expect(dir.listSync().where((f) => f.path.endsWith('.mp3')), isEmpty);
  });

  testWidgets('un titre qui échoue : la playlist reste gardée, et on peut '
      'finir', (tester) async {
    final enPanne = <int>{2};
    await tester.pumpWidget(_app(dir, enPanne: enPanne));
    await _laisserFaire(tester);

    await tester.tap(_bouton('Télécharger la playlist'));
    await _laisserFaire(tester);

    // Le titre 1 est descendu, le 2 attend : le bouton propose de finir.
    expect(_bouton('Télécharger les titres qui manquent'), findsOneWidget);
    expect(
      find.text('1 titre à télécharger — '
          'ils descendent seuls dès que tu es sur le Wi-Fi.'),
      findsOneWidget,
    );
    expect(dir.listSync().where((f) => f.path.endsWith('.mp3')), hasLength(1));

    enPanne.clear();
    await tester.tap(_bouton('Télécharger les titres qui manquent'));
    await _laisserFaire(tester);

    expect(find.textContaining('Téléchargée · 2 titres'), findsOneWidget);
    expect(dir.listSync().where((f) => f.path.endsWith('.mp3')), hasLength(2));
  });
}
