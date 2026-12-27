// Les graphiques des statistiques (idée #120). Ce qui se vérifie ici, c'est ce
// qu'un golden ne dit pas : que les graduations tombent sur des chiffres
// ronds, que la queue des genres se replie sur « Autres » au lieu de recycler
// une couleur, et qu'on peut lire n'importe quelle valeur au doigt. Les deux
// rendus de contrôle, eux, montrent le reste.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gullify/api/api_client.dart';
import 'package:gullify/api/stats_repository.dart';
import 'package:gullify/screens/stats_screen.dart';
import 'package:gullify/state/stats.dart';
import 'package:gullify/theme.dart';
import 'package:gullify/widgets/stats_chart.dart';

/// Trente jours d'écoutes, un sommet au milieu et des trous : de quoi voir la
/// courbe monter, redescendre et toucher la ligne de base.
const _daily = [
  3, 5, 2, 0, 6, 9, 4, 7, 11, 8, //
  6, 0, 2, 14, 17, 12, 9, 5, 3, 7,
  8, 10, 6, 4, 0, 2, 9, 13, 11, 6,
];

const _hourly = [
  0, 0, 0, 0, 0, 1, 2, 5, 9, 12, //
  8, 6, 7, 4, 3, 5, 8, 14, 19, 16,
  11, 7, 3, 1,
];

const _weekday = [4, 9, 2, 7, 5, 8, 7];

const _genres = [
  StatsGenre(label: 'Rock', count: 24, color: '#FF6384'),
  StatsGenre(label: 'Électro', count: 18, color: '#36A2EB'),
  StatsGenre(label: 'Hip-hop', count: 14, color: '#FFCE56'),
  StatsGenre(label: 'Jazz', count: 9, color: '#4BC0C0'),
  StatsGenre(label: 'Classique', count: 7, color: '#9966FF'),
  StatsGenre(label: 'Folk', count: 5, color: '#FF9F40'),
  // Au-delà du sixième, la queue n'a plus droit à une teinte : ces trois-là
  // doivent se retrouver sous « Autres » (3 + 2 + 1 = 6).
  StatsGenre(label: 'Reggae', count: 3, color: '#FF6384'),
  StatsGenre(label: 'Metal', count: 2, color: '#C9CBCF'),
  StatsGenre(label: 'Blues', count: 1, color: '#7BC8A4'),
];

ListeningStats _stats({
  List<int> daily = _daily,
  List<StatsGenre> genres = _genres,
}) => ListeningStats(
  general: const StatsGeneral(
    totalPlays: 212,
    totalListenTimeFormatted: '14 h',
    uniqueSongsPlayed: 96,
    completionRate: 78,
    totalSkips: 11,
    avgDurationFormatted: '3 min',
  ),
  topSongs: const [
    StatsTopSong(
      title: 'Première chanson',
      artistName: 'Artiste Test',
      albumId: 1,
      playCount: 21,
      artworkUrl: '',
    ),
  ],
  topArtists: const [
    StatsTopArtist(id: 1, name: 'Artiste Test', playCount: 48, imageUrl: ''),
  ],
  topAlbums: const [],
  dailyPlays: StatsChart(
    labels: [for (var i = 0; i < daily.length; i++) '${i + 1}/09'],
    data: daily,
  ),
  hourly: const StatsChart(
    labels: [
      '0h', '1h', '2h', '3h', '4h', '5h', '6h', '7h', //
      '8h', '9h', '10h', '11h', '12h', '13h', '14h', '15h',
      '16h', '17h', '18h', '19h', '20h', '21h', '22h', '23h',
    ],
    data: _hourly,
  ),
  weekday: const StatsChart(
    labels: ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'],
    data: _weekday,
  ),
  genres: genres,
  recentPlays: const [],
);

Future<void> _pumpStats(
  WidgetTester tester, {
  ListeningStats? stats,
  bool dark = false,
  Future<ListeningStats> Function(PeriodeStats)? periode,
  Size taille = const Size(412, 1100),
}) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        statsProvider.overrideWith((ref) async => stats ?? _stats()),
        statsPeriodeProvider.overrideWith(
          (ref, p) => periode?.call(p) ?? Future.value(stats ?? _stats()),
        ),
      ],
      child: MaterialApp(
        theme: gullifyThemeFor(GullifyAccent.vert, dark: dark),
        home: Builder(
          // Comme main.dart : le dégradé global passe sous les écrans, qui
          // sont transparents. Sans lui, les cartes translucides se
          // peindraient sur du blanc et le rendu de contrôle mentirait.
          builder: (context) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: Theme.of(context)
                  .extension<GullifySurfaces>()
                  ?.background,
            ),
            child: const KeyedSubtree(
              key: Key('stats-root'),
              child: StatsScreen(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Une période : ses chiffres et un titre à son nom, sans graphiques.
ListeningStats _periode(String nom, int ecoutes) => ListeningStats(
  general: StatsGeneral(
    totalPlays: ecoutes,
    totalListenTimeFormatted: '1h',
    uniqueSongsPlayed: 1,
    completionRate: 50,
    totalSkips: 0,
    avgDurationFormatted: '3 min',
  ),
  topSongs: [
    if (ecoutes > 0)
      StatsTopSong(
        title: 'Titre $nom',
        artistName: 'Artiste',
        albumId: 1,
        playCount: ecoutes,
        artworkUrl: '',
      ),
  ],
  topArtists: const [],
  topAlbums: const [],
  dailyPlays: const StatsChart(labels: [], data: []),
  hourly: const StatsChart(labels: [], data: []),
  weekday: const StatsChart(labels: [], data: []),
  genres: const [],
  recentPlays: const [],
);

/// Assez haut pour que les tops soient à l'écran (la liste est paresseuse).
const _haut = Size(412, 2600);

class _FauxClient extends Fake implements ApiClient {
  _FauxClient(this.reponse);

  final Map<String, dynamic> reponse;
  Map<String, dynamic>? query;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    this.query = query;
    return reponse;
  }
}

void main() {
  group('niceCeil', () {
    test('les petites séries gardent leur maximum', () {
      expect(niceCeil(0), 1);
      expect(niceCeil(1), 1);
      expect(niceCeil(5), 5);
    });

    test('au-delà, la graduation tombe sur un chiffre rond', () {
      expect(niceCeil(7), 10);
      expect(niceCeil(17), 20);
      expect(niceCeil(37), 50);
      expect(niceCeil(120), 200);
      expect(niceCeil(640), 1000);
    });
  });

  testWidgets('la queue des genres se replie sur « Autres »', (tester) async {
    await _pumpStats(tester);

    expect(find.text('Rock'), findsOneWidget);
    expect(find.text('Folk'), findsOneWidget);
    // Les trois derniers ne s'écrivent plus : ils sont dans la queue.
    expect(find.text('Reggae'), findsNothing);
    expect(find.text('Blues'), findsNothing);
    expect(find.text('Autres'), findsOneWidget);
    // 3 + 2 + 1 sur 83 artistes classés, soit 7 %.
    expect(find.text('6 · 7 %'), findsOneWidget);
    expect(find.text('9 genres'), findsOneWidget);
  });

  testWidgets('sans queue, tous les genres gardent leur nom', (tester) async {
    await _pumpStats(tester, stats: _stats(genres: _genres.take(4).toList()));

    expect(find.text('Jazz'), findsOneWidget);
    expect(find.text('Autres'), findsNothing);
  });

  testWidgets('sans rien de touché, l\'en-tête donne le total', (tester) async {
    await _pumpStats(tester);

    // 4 + 9 + 2 + 7 + 5 + 8 + 7.
    expect(find.text('42 écoutes'), findsOneWidget);
  });

  testWidgets('toucher une barre écrit sa valeur dans l\'en-tête', (
    tester,
  ) async {
    await _pumpStats(tester);

    // Le dernier histogramme est « Par jour » : sept cases après la
    // gouttière des graduations. On touche la première.
    final chart = find.byType(StatsBarChart).last;
    final box = tester.getRect(chart);
    final slot = (box.width - kStatsGutter) / 7;
    await tester.tapAt(
      Offset(box.left + kStatsGutter + slot / 2, box.top + 40),
    );
    await tester.pump();

    expect(find.text('Lun · 4 écoutes'), findsOneWidget);
    expect(find.text('42 écoutes'), findsNothing);

    // Retouchée, la valeur se retire et le total revient.
    await tester.tapAt(
      Offset(box.left + kStatsGutter + slot / 2, box.top + 40),
    );
    await tester.pump();
    expect(find.text('42 écoutes'), findsOneWidget);
  });

  testWidgets('toucher la courbe écrit le jour touché', (tester) async {
    await _pumpStats(tester);

    final chart = find.byType(StatsTrendChart);
    final box = tester.getRect(chart);
    final slot = (box.width - kStatsGutter) / _daily.length;
    // La quatorzième case : le sommet de la série (14 écoutes).
    await tester.tapAt(
      Offset(box.left + kStatsGutter + slot * 13.5, box.top + 40),
    );
    await tester.pump();

    expect(find.text('14/09 · 14 écoutes'), findsOneWidget);
  });

  testWidgets('une série d\'un seul jour ne fait pas tomber la courbe', (
    tester,
  ) async {
    await _pumpStats(tester, stats: _stats(daily: const [3]));

    expect(find.byType(StatsTrendChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('la période', () {
    // La police des essais est large : la puce peut commencer hors de l'écran.
    Future<void> toucher(WidgetTester tester, String nom) async {
      await tester.ensureVisible(find.text(nom));
      await tester.pumpAndSettle();
      await tester.tap(find.text(nom));
    }

    test('commence le dimanche, le 1er du mois, le 1er janvier', () {
      // Le samedi 26 décembre 2026, en plein après-midi.
      final t = DateTime(2026, 12, 26, 15, 30);
      expect(PeriodeStats.semaine.debut(t), DateTime(2026, 12, 20));
      expect(PeriodeStats.mois.debut(t), DateTime(2026, 12));
      expect(PeriodeStats.annee.debut(t), DateTime(2026));
      expect(PeriodeStats.toujours.debut(t), isNull);
    });

    test('la semaine passe d\'un mois et d\'une année à l\'autre', () {
      // Le vendredi 1er janvier 2027 : la semaine a commencé en décembre.
      expect(
        PeriodeStats.semaine.debut(DateTime(2027, 1, 1, 0, 5)),
        DateTime(2026, 12, 27),
      );
      // Le dimanche lui-même, et le samedi soir qui ferme la même semaine.
      expect(
        PeriodeStats.semaine.debut(DateTime(2026, 12, 20)),
        DateTime(2026, 12, 20),
      );
      expect(
        PeriodeStats.semaine.debut(DateTime(2026, 12, 26, 23, 59)),
        DateTime(2026, 12, 20),
      );
    });

    test('le début part au serveur, qui doit le répéter', () async {
      final client = _FauxClient({
        'depuis': 1,
        'general': {'totalPlays': 3},
      });
      final debut = DateTime(2026, 12, 21);
      final s = await StatsRepository(client).stats(depuis: debut);
      expect(client.query, {'depuis': debut.millisecondsSinceEpoch ~/ 1000});
      expect(s.general.totalPlays, 3);

      // Sans période, la demande d'avant.
      await StatsRepository(client).stats();
      expect(client.query, isEmpty);

      // Un serveur d'avant rend tout : le dire, pas le montrer.
      final vieux = _FauxClient({
        'general': {'totalPlays': 2846},
      });
      await expectLater(
        StatsRepository(vieux).stats(depuis: debut),
        throwsStateError,
      );
    });

    testWidgets('chaque puce montre ses chiffres et ses tops', (tester) async {
      await _pumpStats(
        tester,
        taille: _haut,
        periode: (p) async => _periode(p.name, 100 + p.index),
      );

      // À l'ouverture : cette semaine ; les graphiques restent entiers.
      expect(find.text('100'), findsWidgets);
      expect(find.text('Titre semaine'), findsOneWidget);
      expect(find.text('212'), findsNothing);
      expect(find.text('30 derniers jours'), findsOneWidget);
      expect(find.text('Rock'), findsOneWidget);

      await toucher(tester, 'Ce mois');
      await tester.pumpAndSettle();
      expect(find.text('101'), findsWidgets);
      expect(find.text('Titre mois'), findsOneWidget);
      expect(find.text('Titre semaine'), findsNothing);

      await toucher(tester, 'Cette année');
      await tester.pumpAndSettle();
      expect(find.text('102'), findsWidgets);

      // « Depuis toujours » : l'écran d'avant.
      await toucher(tester, 'Depuis toujours');
      await tester.pumpAndSettle();
      expect(find.text('212'), findsOneWidget);
      expect(find.text('Première chanson'), findsOneWidget);
      expect(find.text('42 écoutes'), findsOneWidget);
    });

    testWidgets('une période sans écoute le dit', (tester) async {
      await _pumpStats(
        tester,
        taille: _haut,
        periode: (p) async => _periode('', 0),
      );

      expect(find.text('Aucune écoute cette semaine.'), findsOneWidget);
      expect(find.text('Top titres'), findsNothing);
      expect(find.text('30 derniers jours'), findsOneWidget);
    });

    testWidgets('une erreur ne retire que la période', (tester) async {
      var rate = true;
      await _pumpStats(
        tester,
        taille: _haut,
        periode: (p) async {
          if (rate) {
            throw StateError(
              'Ton serveur ne connaît pas encore les périodes : mets-le à jour.',
            );
          }
          return _periode(p.name, 7);
        },
      );
      await tester.pump();

      expect(find.textContaining('mets-le à jour'), findsOneWidget);
      expect(find.text('30 derniers jours'), findsOneWidget);
      expect(find.text('Top titres'), findsNothing);

      rate = false;
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(find.text('Titre semaine'), findsOneWidget);
    });

    testWidgets('la rangée glisse seule, la page ne remonte pas', (
      tester,
    ) async {
      await _pumpStats(tester);
      await tester.drag(find.text('30 derniers jours'), const Offset(0, -40));
      await tester.pumpAndSettle();
      final puce = find.widgetWithText(ChoiceChip, 'Ce mois');
      final avant = tester.getRect(puce);

      await tester.tapAt(Offset(300, avant.center.dy));
      await tester.pumpAndSettle();
      final apres = tester.getRect(puce);
      // Milieu de l'écran : 412 / 2.
      expect(tester.widget<ChoiceChip>(puce).selected, isTrue);
      expect(apres.center.dx, moreOrLessEquals(206, epsilon: 20));
      expect(apres.top, avant.top);
    });
  });

  testWidgets('les statistiques se rendent en clair', (tester) async {
    await _pumpStats(tester);
    await expectLater(
      find.byKey(const Key('stats-root')),
      matchesGoldenFile('goldens/stats_screen.png'),
    );
  });

  testWidgets('les statistiques se rendent en sombre', (tester) async {
    await _pumpStats(tester, dark: true);
    await expectLater(
      find.byKey(const Key('stats-root')),
      matchesGoldenFile('goldens/stats_screen_dark.png'),
    );
  });
}
