import 'api_client.dart';

class StatsGeneral {
  const StatsGeneral({
    required this.totalPlays,
    required this.totalListenTimeFormatted,
    required this.uniqueSongsPlayed,
    required this.completionRate,
    required this.totalSkips,
    required this.avgDurationFormatted,
  });

  factory StatsGeneral.fromJson(Map<String, dynamic> json) => StatsGeneral(
        totalPlays: (json['totalPlays'] as num?)?.toInt() ?? 0,
        totalListenTimeFormatted:
            json['totalListenTimeFormatted'] as String? ?? '0 min',
        uniqueSongsPlayed: (json['uniqueSongsPlayed'] as num?)?.toInt() ?? 0,
        completionRate: (json['completionRate'] as num?)?.toInt() ?? 0,
        totalSkips: (json['totalSkips'] as num?)?.toInt() ?? 0,
        avgDurationFormatted: json['avgDurationFormatted'] as String? ?? '—',
      );

  final int totalPlays;
  final String totalListenTimeFormatted;
  final int uniqueSongsPlayed;
  final int completionRate;
  final int totalSkips;
  final String avgDurationFormatted;
}

class StatsTopSong {
  const StatsTopSong({
    required this.title,
    required this.artistName,
    required this.albumId,
    required this.playCount,
    required this.artworkUrl,
  });

  final String title;
  final String artistName;
  final int albumId;
  final int playCount;
  final String artworkUrl;
}

class StatsTopArtist {
  const StatsTopArtist({
    required this.id,
    required this.name,
    required this.playCount,
    required this.imageUrl,
  });

  final int id;
  final String name;
  final int playCount;
  final String imageUrl;
}

class StatsTopAlbum {
  const StatsTopAlbum({
    required this.id,
    required this.name,
    required this.artistName,
    required this.playCount,
    required this.artworkUrl,
  });

  final int id;
  final String name;
  final String artistName;
  final int playCount;
  final String artworkUrl;
}

/// Série {labels, data} des graphiques du serveur.
class StatsChart {
  const StatsChart({required this.labels, required this.data});

  factory StatsChart.fromJson(Map<String, dynamic>? json) => StatsChart(
        labels: (json?['labels'] as List<dynamic>? ?? [])
            .map((e) => '$e')
            .toList(),
        data: (json?['data'] as List<dynamic>? ?? [])
            .map((e) => (e as num).toInt())
            .toList(),
      );

  final List<String> labels;
  final List<int> data;

  bool get isEmpty => data.isEmpty || data.every((v) => v == 0);
}

class StatsGenre {
  const StatsGenre({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;

  /// Couleur hex '#rrggbb' fournie par le serveur (palette web). L'app ne
  /// s'en sert plus depuis l'idée #120 : le serveur recycle dix couleurs sur
  /// quatorze genres, et l'écran des statistiques a désormais SA palette,
  /// vérifiée (voir widgets/stats_chart.dart). Le champ reste lu parce qu'il
  /// décrit ce que le serveur envoie, et que la page web, elle, s'en sert.
  final String color;
}

class RecentPlay {
  const RecentPlay({
    required this.title,
    required this.artistName,
    required this.albumId,
    required this.artworkUrl,
    required this.playedAt,
    required this.completed,
  });

  final String title;
  final String artistName;
  final int albumId;
  final String artworkUrl;
  final DateTime? playedAt;
  final bool completed;
}

class ListeningStats {
  const ListeningStats({
    required this.general,
    required this.topSongs,
    required this.topArtists,
    required this.topAlbums,
    required this.dailyPlays,
    required this.hourly,
    required this.weekday,
    required this.genres,
    required this.recentPlays,
  });

  final StatsGeneral general;
  final List<StatsTopSong> topSongs;
  final List<StatsTopArtist> topArtists;
  final List<StatsTopAlbum> topAlbums;
  final StatsChart dailyPlays;
  final StatsChart hourly;
  final StatsChart weekday;
  final List<StatsGenre> genres;
  final List<RecentPlay> recentPlays;

  bool get hasPlays => general.totalPlays > 0;
}

/// La période des chiffres et des tops. Ce sont des périodes de calendrier, à
/// l'heure du téléphone : la semaine va du dimanche au samedi, le mois
/// commence le 1er, l'année le 1er janvier.
enum PeriodeStats {
  semaine('Cette semaine', 'Aucune écoute cette semaine.'),
  mois('Ce mois', 'Aucune écoute ce mois-ci.'),
  annee('Cette année', 'Aucune écoute cette année.'),
  toujours('Depuis toujours', 'Aucune écoute.');

  const PeriodeStats(this.nom, this.vide);

  final String nom;

  /// Ce qui s'écrit à la place des tops quand la période est vide.
  final String vide;

  /// Le premier instant de la période ; null = pas de limite.
  DateTime? debut(DateTime maintenant) => switch (this) {
    // Le constructeur recule lui-même au mois (ou à l'année) d'avant.
    semaine => DateTime(
      maintenant.year,
      maintenant.month,
      // weekday : lundi = 1 … dimanche = 7, donc 0 jour à reculer le dimanche.
      maintenant.day - maintenant.weekday % 7,
    ),
    mois => DateTime(maintenant.year, maintenant.month),
    annee => DateTime(maintenant.year),
    toujours => null,
  };
}

class StatsRepository {
  StatsRepository(this._client);

  final ApiClient _client;

  String _abs(String relative) =>
      relative.isEmpty ? '' : _client.resourceUrl(relative);

  /// Efface tout l'historique d'écoute et les compteurs.
  Future<void> reset() => _client.post(
        'library.php',
        query: {'action': 'reset_stats'},
      );

  /// [depuis] : seulement les chiffres et les tops à partir de cet instant
  /// (serveur 1.28.0) ; les graphiques, genres et l'historique sont vides.
  Future<ListeningStats> stats({DateTime? depuis}) async {
    final data = await _client.get(
      'stats.php',
      query: {
        if (depuis != null) 'depuis': depuis.millisecondsSinceEpoch ~/ 1000,
      },
    ) as Map<String, dynamic>;
    // Un serveur d'avant ignore `depuis` et rend tout depuis toujours : ne pas
    // le faire passer pour « cette semaine ».
    if (depuis != null && data['depuis'] == null) {
      throw StateError(
        'Ton serveur ne connaît pas encore les périodes : mets-le à jour.',
      );
    }

    final genreChart = data['genreChart'] as Map<String, dynamic>? ?? {};
    final genreLabels =
        (genreChart['labels'] as List<dynamic>? ?? []).map((e) => '$e').toList();
    final genreData = (genreChart['data'] as List<dynamic>? ?? [])
        .map((e) => (e as num).toInt())
        .toList();
    final genreColors =
        (genreChart['colors'] as List<dynamic>? ?? []).map((e) => '$e').toList();

    return ListeningStats(
      general: StatsGeneral.fromJson(
        data['general'] as Map<String, dynamic>? ?? {},
      ),
      topSongs: (data['topSongs'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>()
          .map(
            (j) => StatsTopSong(
              title: j['title'] as String? ?? '',
              artistName: j['artist_name'] as String? ?? '',
              albumId: (j['album_id'] as num?)?.toInt() ?? 0,
              playCount: (j['play_count'] as num?)?.toInt() ?? 0,
              artworkUrl: _abs(j['artworkUrl'] as String? ?? ''),
            ),
          )
          .toList(),
      topArtists: (data['topArtists'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>()
          .map(
            (j) => StatsTopArtist(
              id: (j['id'] as num?)?.toInt() ?? 0,
              name: j['name'] as String? ?? '',
              playCount: (j['play_count'] as num?)?.toInt() ?? 0,
              imageUrl: _abs(j['imageUrl'] as String? ?? ''),
            ),
          )
          .toList(),
      topAlbums: (data['topAlbums'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>()
          .map(
            (j) => StatsTopAlbum(
              id: (j['id'] as num?)?.toInt() ?? 0,
              name: j['name'] as String? ?? '',
              artistName: j['artist_name'] as String? ?? '',
              playCount: (j['play_count'] as num?)?.toInt() ?? 0,
              artworkUrl: _abs(j['artworkUrl'] as String? ?? ''),
            ),
          )
          .toList(),
      dailyPlays:
          StatsChart.fromJson(data['dailyPlaysChart'] as Map<String, dynamic>?),
      hourly: StatsChart.fromJson(data['hourlyChart'] as Map<String, dynamic>?),
      weekday:
          StatsChart.fromJson(data['weekdayChart'] as Map<String, dynamic>?),
      genres: [
        for (var i = 0; i < genreLabels.length && i < genreData.length; i++)
          StatsGenre(
            label: genreLabels[i],
            count: genreData[i],
            color: i < genreColors.length ? genreColors[i] : '',
          ),
      ],
      recentPlays: (data['recentPlays'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>()
          .map(
            (j) => RecentPlay(
              title: j['title'] as String? ?? '',
              artistName: j['artist_name'] as String? ?? '',
              albumId: (j['album_id'] as num?)?.toInt() ?? 0,
              artworkUrl: _abs(j['artworkUrl'] as String? ?? ''),
              playedAt: DateTime.tryParse(
                (j['played_at_iso'] ?? j['played_at'] ?? '') as String,
              ),
              completed: j['completed'] == true,
            ),
          )
          .toList(),
    );
  }
}
