import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'screens/livres_screen.dart';
import 'screens/admin/music_root_screen.dart';
import 'screens/admin/user_edit_screen.dart';
import 'screens/admin/users_screen.dart';
import 'screens/aa_diagnostic_screen.dart';
import 'screens/bandcamp_discover_screen.dart';
import 'screens/change_password_screen.dart';
import 'screens/playback_diagnostic_screen.dart';
import 'screens/alarm_ring_screen.dart';
import 'screens/alarm_screen.dart';
import 'screens/album_screen.dart';
import 'screens/artist_screen.dart';
import 'screens/buffer_screen.dart';
import 'screens/changelog_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/equalizer_screen.dart';
import 'screens/fade_screen.dart';
import 'screens/favorites_screen.dart';
import 'screens/games/blind_test_game_screen.dart';
import 'screens/games/chrono_game_screen.dart';
import 'screens/games/cover_game_screen.dart';
import 'screens/games/duel_game_screen.dart';
import 'screens/games/party_screen.dart';
import 'screens/games/swipe_game_screen.dart';
import 'screens/games_screen.dart';
import 'screens/genre_screen.dart';
import 'screens/genres_screen.dart';
import 'screens/home_screen.dart';
import 'screens/ideas_screen.dart';
import 'screens/library_scan_screen.dart';
import 'screens/library_screen.dart';
import 'screens/local_library_screen.dart';
import 'screens/login_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/now_playing_screen.dart';
import 'screens/playlist_screen.dart';
import 'screens/podcast_show_screen.dart';
import 'screens/podcasts_screen.dart';
import 'api/podcasts_repository.dart';
import 'screens/popular_screen.dart';
import 'screens/rayon_screen.dart';
import 'screens/gouts_screen.dart';
import 'screens/artistes_bulles_screen.dart';
import 'screens/artistes_suggeres_screen.dart';
import 'screens/radio_edit_screen.dart';
import 'screens/radio_screen.dart';
import 'api/radio_repository.dart';
import 'screens/search_screen.dart';
import 'screens/server_info_screen.dart';
import 'screens/server_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/subsonic_screen.dart';
import 'screens/tv/tv_bandcamp.dart';
import 'screens/tv/tv_kit.dart';
import 'screens/tv/tv_collection_screens.dart';
import 'screens/tv/tv_connect_screens.dart';
import 'screens/tv/tv_party_page.dart';
import 'screens/tv/tv_solo_game_screen.dart';
import 'screens/tv_log_screen.dart';
import 'screens/tv/tv_album_screen.dart';
import 'screens/tv/tv_artist_screen.dart';
import 'screens/tv/tv_now_playing_screen.dart';
import 'screens/tv/tv_shell.dart';
import 'screens/user_library_screen.dart';
import 'screens/video_watch_screen.dart';
import 'screens/videos_screen.dart';
import 'screens/year_screen.dart';
import 'screens/yt_downloads_screen.dart';
import 'api/admin_repository.dart';
import 'models/server_user.dart';
import 'state/auth.dart';
import 'state/tv.dart';
import 'widgets/keyboard_guard.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/splash',
    // Le clavier ne suit jamais l'écran suivant (et ne laisse pas sa bande
    // vide derrière lui) : voir KeyboardDismissObserver.
    observers: [KeyboardDismissObserver()],
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      // Taper une adresse ou un mot de passe à la télécommande n'a rien à
      // voir avec le faire au doigt : sur téléviseur, ces deux écrans ont
      // leur propre clavier (voir TvTextEntry).
      GoRoute(
        path: '/server',
        builder: (_, _) => ref.read(tvModeProvider)
            ? const TvCanvas(child: TvServerScreen())
            : const ServerScreen(),
      ),
      // Mode « dossier local » (idée #114) : l'app sans serveur, sur un
      // dossier du téléphone. Une poignée d'écrans à part, hors de la coque —
      // rien de ce qu'elle contient ne marcherait sans serveur.
      GoRoute(path: '/local', builder: (_, _) => const LocalLibraryScreen()),
      GoRoute(
        path: '/local/search',
        builder: (_, _) => const LocalSearchScreen(),
      ),
      GoRoute(
        path: '/local/album/:id',
        builder: (_, state) =>
            LocalAlbumScreen(albumId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/local/artist/:id',
        builder: (_, state) =>
            LocalArtistScreen(artistId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/changer-mot-de-passe',
        builder: (_, _) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => ref.read(tvModeProvider)
            ? const TvLoginScreen()
            : const LoginScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => ShellScreen(navigationShell: shell),
        // Ordre = index du dock : 0 Accueil, 1 Bibliothèque, 2 Recherche,
        // 3 Radio, 4 Favoris, 5 Jeux, 6 Vidéos.
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/', builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                builder: (_, _) => const LibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/radio', builder: (_, _) => const RadioScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/favorites',
                builder: (_, _) => const FavoritesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/games', builder: (_, _) => const GamesScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/videos', builder: (_, _) => const VideosScreen()),
            ],
          ),
        ],
      ),
      // La lecture vidéo se fait hors du shell : plein écran, sans dock ni
      // mini-lecteur (et le paysage doit pouvoir tout prendre).
      GoRoute(
        path: '/videos/watch/:id',
        builder: (_, state) => VideoWatchScreen(
          videoId: state.pathParameters['id']!,
          title: state.uri.queryParameters['title'] ?? 'Vidéo',
        ),
      ),
      // Les parties se jouent hors du shell : plein écran, sans dock ni
      // mini-lecteur (qui dévoilerait le titre en cours de manche).
      GoRoute(
        path: '/games/chrono',
        builder: (_, _) => const ChronoGameScreen(),
      ),
      GoRoute(
        path: '/games/blind',
        builder: (_, _) => const BlindTestGameScreen(),
      ),
      GoRoute(path: '/games/cover', builder: (_, _) => const CoverGameScreen()),
      GoRoute(path: '/games/duel', builder: (_, _) => const DuelGameScreen()),
      GoRoute(path: '/games/swipe', builder: (_, _) => const SwipeGameScreen()),
      GoRoute(path: '/games/party', builder: (_, _) => const PartyScreen()),
      GoRoute(
        path: '/artist/:id',
        builder: (_, state) =>
            ArtistScreen(artistId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/album/:id',
        builder: (_, state) =>
            AlbumScreen(albumId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/playlist/:id',
        builder: (_, state) => PlaylistScreen(
          playlistId: int.parse(state.pathParameters['id']!),
          name: state.uri.queryParameters['name'] ?? 'Playlist',
        ),
      ),
      GoRoute(
        path: '/now-playing',
        // Glisse depuis le bas, cohérent avec la fermeture par swipe.
        pageBuilder: (_, state) => CustomTransitionPage(
          key: state.pageKey,
          child: const NowPlayingScreen(),
          transitionDuration: const Duration(milliseconds: 250),
          transitionsBuilder: (_, animation, _, child) => SlideTransition(
            position: animation.drive(
              Tween(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).chain(CurveTween(curve: Curves.easeOutCubic)),
            ),
            child: child,
          ),
        ),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(
        path: '/settings/server-info',
        builder: (_, _) => const ServerInfoScreen(),
      ),
      GoRoute(
        path: '/settings/subsonic',
        builder: (_, _) => const SubsonicScreen(),
      ),
      // Où est la musique sur la machine. Réservé aux administrateurs : c'est
      // le serveur qui tranche (403), l'app ne fait que cacher l'entrée.
      GoRoute(
        path: '/settings/music-root',
        builder: (_, _) => const MusicRootScreen(),
      ),
      // L'administration des comptes, réservée aux administrateurs : c'est le
      // serveur qui tranche (403), l'app ne fait que cacher l'entrée.
      GoRoute(
        path: '/settings/users',
        builder: (_, _) => const AdminUsersScreen(),
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, _) => const AdminUserScreen(),
          ),
          GoRoute(
            path: ':id',
            builder: (_, state) =>
                AdminUserScreen(user: state.extra as AdminUser?),
          ),
        ],
      ),
      GoRoute(
        path: '/settings/equalizer',
        builder: (_, _) => const EqualizerScreen(),
      ),
      GoRoute(path: '/settings/fade', builder: (_, _) => const FadeScreen()),
      GoRoute(
        path: '/settings/buffer',
        builder: (_, _) => const BufferScreen(),
      ),
      GoRoute(path: '/settings/alarm', builder: (_, _) => const AlarmScreen()),
      // Le réveil qui sonne (idée #81) : hors du shell, plein écran — il
      // s'ouvre souvent par-dessus l'écran verrouillé.
      GoRoute(path: '/alarm', builder: (_, _) => const AlarmRingScreen()),
      GoRoute(
        path: '/settings/downloads',
        builder: (_, _) => const DownloadsScreen(),
      ),
      GoRoute(
        path: '/yt-downloads',
        builder: (_, _) => const YtDownloadsScreen(),
      ),
      GoRoute(path: '/stats', builder: (_, _) => const StatsScreen()),
      GoRoute(path: '/popular', builder: (_, _) => const PopularScreen()),
      // Pour toi : un rayon (mix, découvertes…) et « Tes goûts ».
      GoRoute(
        path: '/pour-toi/:id',
        builder: (_, state) =>
            RayonScreen(id: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(path: '/gouts', builder: (_, _) => const GoutsScreen()),
      GoRoute(
        path: '/gouts/artistes',
        builder: (_, _) => const ArtistesBullesScreen(),
      ),
      // Accueil → Découvrir : aimés pas encore chez soi, puis suggérés.
      GoRoute(
        path: '/decouvrir/artistes',
        builder: (_, _) => const ArtistesSuggeresScreen(),
      ),
      // « Découvrir sur Bandcamp » (idée #111) : genres → sous-genres → liste.
      GoRoute(
        path: '/bandcamp',
        builder: (_, _) => const BandcampGenresScreen(),
      ),
      GoRoute(
        path: '/bandcamp/:genre',
        builder: (_, state) =>
            BandcampGenreScreen(genre: state.pathParameters['genre']!),
      ),
      GoRoute(
        path: '/bandcamp/:genre/:sub',
        builder: (_, state) {
          final sub = state.pathParameters['sub']!;
          return BandcampPlaylistScreen(
            genre: state.pathParameters['genre']!,
            subgenre: sub == kBcWholeGenre ? '' : sub,
          );
        },
      ),
      // Podcasts (idée #112) : la liste, puis une série et ses épisodes.
      // Livres audio (3.105.0) : la liste, LibriVox, la fiche d'un livre.
      GoRoute(path: '/livres', builder: (_, _) => const LivresScreen()),
      GoRoute(
        path: '/livres/librivox',
        builder: (_, _) => const LibrivoxScreen(),
      ),
      // Radio-Canada OHdio (3.106.0) : écoute en ligne seulement.
      GoRoute(
        path: '/livres/ohdio',
        builder: (_, _) => const OhdioScreen(),
      ),
      GoRoute(
        path: '/livres/ohdio/:id',
        builder: (_, state) => OhdioFicheScreen(
          id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/livres/librivox/:id',
        builder: (_, state) => LibrivoxFicheScreen(
          id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/livres/:id',
        builder: (_, state) => LivreScreen(
          id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
      GoRoute(path: '/podcasts', builder: (_, _) => const PodcastsScreen()),
      // Le flux passe en query : une adresse contient des « / ».
      GoRoute(
        path: '/podcasts/show',
        builder: (_, state) => PodcastShowScreen(
          feedUrl: state.uri.queryParameters['feed'] ?? '',
          known: state.extra as PodcastShow?,
        ),
      ),
      GoRoute(
        path: '/radio/edit',
        builder: (_, state) =>
            RadioEditScreen(station: state.extra as RadioStation?),
      ),
      GoRoute(
        path: '/settings/changelog',
        builder: (_, _) => const ChangelogScreen(),
      ),
      GoRoute(path: '/settings/ideas', builder: (_, _) => const IdeasScreen()),
      GoRoute(path: '/genres', builder: (_, _) => const GenresScreen()),
      // Le nom passe en query : un genre peut contenir « / ».
      GoRoute(
        path: '/genre',
        builder: (_, state) =>
            GenreScreen(genre: state.uri.queryParameters['name'] ?? ''),
      ),
      // Une origine de la bibliothèque (Québec, France…), croisée aux genres.
      GoRoute(
        path: '/origine',
        builder: (_, state) =>
            GenreScreen(origine: state.uri.queryParameters['name'] ?? ''),
      ),
      // La machine à remonter le temps (idée #80) : une année de la
      // bibliothèque, sa radio et ses albums.
      GoRoute(
        path: '/year/:year',
        builder: (_, state) =>
            YearScreen(year: int.tryParse(state.pathParameters['year']!) ?? 0),
      ),
      GoRoute(
        path: '/settings/scan',
        builder: (_, _) => const LibraryScanScreen(),
      ),
      GoRoute(
        path: '/settings/aa-diagnostic',
        builder: (_, _) => const AaDiagnosticScreen(),
      ),
      GoRoute(
        path: '/settings/playback-diagnostic',
        builder: (_, _) => const PlaybackDiagnosticScreen(),
      ),
      GoRoute(
        path: '/user-library',
        builder: (_, state) =>
            UserLibraryScreen(user: state.extra as ServerUser),
      ),
      // ── Google TV ────────────────────────────────────────────────────
      // Une interface entière en parallèle plutôt que des conditions dans les
      // écrans tactiles : les deux mises en page n'ont presque rien en commun,
      // et les mêler rendrait les deux illisibles.
      GoRoute(path: '/settings/tv-log', builder: (_, _) => const TvLogScreen()),
      GoRoute(
        path: '/tv',
        builder: (_, _) => const TvCanvas(child: TvShell()),
      ),
      GoRoute(
        path: '/tv/album/:id',
        builder: (_, state) => TvCanvas(
          child: TvAlbumScreen(albumId: int.parse(state.pathParameters['id']!)),
        ),
      ),
      GoRoute(
        path: '/tv/artist/:id',
        builder: (_, state) => TvCanvas(
          child: TvArtistScreen(
            artistId: int.parse(state.pathParameters['id']!),
          ),
        ),
      ),
      GoRoute(
        path: '/tv/playing',
        builder: (_, _) => const TvCanvas(child: TvNowPlayingScreen()),
      ),
      GoRoute(
        path: '/tv/genre/:name',
        builder: (_, state) => TvCanvas(
          child: TvGenreScreen(
            genre: Uri.decodeComponent(state.pathParameters['name']!),
          ),
        ),
      ),
      GoRoute(
        path: '/tv/playlist/:id',
        builder: (_, state) => TvCanvas(
          child: TvPlaylistScreen(
            id: int.parse(state.pathParameters['id']!),
            name: state.uri.queryParameters['name'] ?? 'Playlist',
          ),
        ),
      ),
      GoRoute(
        path: '/tv/bandcamp/:genre',
        builder: (_, state) => TvCanvas(
          child: TvBandcampGenreScreen(genre: state.pathParameters['genre']!),
        ),
      ),
      GoRoute(
        path: '/tv/bandcamp/:genre/:sub',
        builder: (_, state) => TvCanvas(
          child: TvBandcampSubgenreScreen(
            genre: state.pathParameters['genre']!,
            subgenre: state.pathParameters['sub']!,
          ),
        ),
      ),
      GoRoute(
        path: '/tv/party',
        builder: (_, _) => const TvCanvas(child: TvPartyPage()),
      ),
      GoRoute(
        path: '/tv/game/:id',
        builder: (_, state) => TvCanvas(
          child: TvSoloGameScreen(gameId: state.pathParameters['id']!),
        ),
      ),
    ],
    redirect: (context, state) {
      final status = ref.read(authProvider).status;
      final loc = state.matchedLocation;
      // Le réveil sonne quoi qu'il arrive : sa sonnerie est embarquée, elle ne
      // demande ni session ni réseau. Le renvoyer vers l'écran de connexion à
      // 7 h du matin serait le pire moment pour demander un mot de passe.
      if (loc == '/alarm') return null;
      final onAuthScreen = loc == '/splash' ||
          loc == '/server' ||
          loc == '/login' ||
          loc == '/changer-mot-de-passe';
      switch (status) {
        case AuthStatus.unknown:
          return loc == '/splash' ? null : '/splash';
        case AuthStatus.needsServer:
          return loc == '/server' ? null : '/server';
        case AuthStatus.needsLogin:
          return loc == '/login' ? null : '/login';
        case AuthStatus.mustChangePassword:
          // Rien d'autre tant que le mot de passe temporaire n'est pas changé.
          return loc == '/changer-mot-de-passe' ? null : '/changer-mot-de-passe';
        case AuthStatus.local:
          // Le dossier local et ce qui ne demande rien au serveur : le
          // lecteur, les réglages de lecture, les titres déjà descendus sur le
          // téléphone (idée #115) et le journal Android Auto. Tout le reste de
          // l'app s'appuie sur une session.
          const reachable = {
            '/now-playing',
            '/settings/equalizer',
            '/settings/fade',
            '/settings/buffer',
            '/settings/changelog',
            '/settings/downloads',
            '/settings/aa-diagnostic',
          };
          if (loc.startsWith('/local') || reachable.contains(loc)) return null;
          return '/local';
        case AuthStatus.authenticated:
          // Sur un téléviseur, l'accueil n'est pas la coque tactile : elle n'a
          // ni focus ni zone sûre, et son dock se manœuvre au doigt.
          final home = ref.read(tvModeProvider) ? '/tv' : '/';
          if (onAuthScreen) return home;
          return home == '/tv' && loc == '/' ? '/tv' : null;
      }
    },
  );

  // Re-run redirect whenever auth state changes.
  ref.listen(authProvider, (_, _) => router.refresh());
  // Idem quand on force l'interface TV depuis les réglages (essai sur
  // téléphone) : sans ça, le basculement n'aurait lieu qu'au prochain écran.
  ref.listen(tvModeProvider, (_, _) => router.refresh());
  ref.onDispose(router.dispose);
  return router;
});
