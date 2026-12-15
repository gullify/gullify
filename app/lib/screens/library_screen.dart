import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/library_repository.dart' show GenreCount, YearCount;
import '../models/album.dart';
import '../models/artist.dart';
import '../state/favorites.dart';
import '../state/library.dart';
import '../state/player.dart';
import '../state/playlists.dart';
import '../widgets/album_card.dart';
import '../widgets/alpha_grid.dart';
import '../widgets/artist_row.dart';
import '../widgets/artwork.dart';
import '../widgets/genre_mosaic.dart';
import '../widgets/glass_box.dart';
import '../widgets/glass_kit.dart';
import '../widgets/shuffle_library_button.dart';
import '../widgets/song_menu.dart';
import '../widgets/song_tile.dart';
import '../widgets/mascot_empty.dart';
import '../widgets/erreur_lisible.dart';

/// Vues du contrôle segmenté de la bibliothèque.
enum _LibView { artistes, albums, genres, annees, favoris, playlists }

/// Onglet « Bibliothèque » : titre + bouton d'ajout, contrôle segmenté en
/// verre Artistes / Albums / Genres / Années / Favoris / Playlists. Filtre
/// instantané, barre A-Z et aléatoire global conservés sur Artistes, Albums
/// et Genres.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  _LibView _view = _LibView.artistes;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Row(
                children: [
                  // Une ligne, toujours : sur un téléphone étroit, le titre
                  // rapetisse plutôt que de passer sous les deux boutons.
                  const Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Bibliothèque',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                          height: 1.02,
                        ),
                      ),
                    ),
                  ),
                  // Les livres audio (3.105.0) : à part de la musique.
                  GlassIconButton(
                    icon: Icons.menu_book_rounded,
                    tooltip: 'Livres audio',
                    size: 42,
                    onPressed: () => context.push('/livres'),
                  ),
                  const SizedBox(width: 8),
                  GlassIconButton(
                    icon: Icons.add,
                    tooltip: 'Ajouter de la musique',
                    size: 42,
                    onPressed: () => context.push('/yt-downloads'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: _SegmentedControl(
                view: _view,
                onViewChanged: (v) => setState(() => _view = v),
              ),
            ),
            Expanded(
              child: switch (_view) {
                _LibView.artistes => const _ArtistsView(),
                _LibView.albums => const _AlbumsView(),
                _LibView.genres => const _GenresView(),
                _LibView.annees => const _YearsView(),
                _LibView.favoris => const _FavoritesView(),
                _LibView.playlists => const _PlaylistsView(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Contrôle segmenté ─────────────────────────

class _SegmentedControl extends StatelessWidget {
  const _SegmentedControl({required this.view, required this.onViewChanged});

  final _LibView view;
  final ValueChanged<_LibView> onViewChanged;

  static const _labels = {
    _LibView.artistes: 'Artistes',
    _LibView.albums: 'Albums',
    _LibView.genres: 'Genres',
    _LibView.annees: 'Années',
    _LibView.favoris: 'Favoris',
    _LibView.playlists: 'Playlists',
  };

  @override
  Widget build(BuildContext context) {
    return GlassBox(
      radius: 16,
      blur: false,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final v in _LibView.values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: _SegmentButton(
                    label: _labels[v]!,
                    selected: v == view,
                    onTap: () => onViewChanged(v),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      height: 38,
      decoration: BoxDecoration(
        color: selected ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        // À cinq segments, l'étiquette la plus longue déborde sur les
        // petits écrans : on la rétrécit plutôt que de la tronquer.
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Vue Artistes ─────────────────────────

class _ArtistsView extends ConsumerStatefulWidget {
  const _ArtistsView();

  @override
  ConsumerState<_ArtistsView> createState() => _ArtistsViewState();
}

class _ArtistsViewState extends ConsumerState<_ArtistsView> {
  String? _genre; // null = tous

  @override
  Widget build(BuildContext context) {
    final genres = ref.watch(genresProvider).value ?? [];
    final artists = _genre == null
        ? ref.watch(artistsProvider)
        : ref.watch(artistsByGenreProvider(_genre!));

    return Column(
      children: [
        if (genres.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: const Text('Tous'),
                    selected: _genre == null,
                    onSelected: (_) => setState(() => _genre = null),
                  ),
                ),
                for (final g in genres)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      label: Text('${g.name} (${g.artistCount})'),
                      selected: _genre == g.name,
                      onSelected: (_) => setState(() => _genre = g.name),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ActionChip(
                    avatar: const Icon(Icons.tune, size: 18),
                    label: const Text('Gérer'),
                    onPressed: () => context.push('/genres'),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: artists.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErreurMouette(erreur: e, onReessayer: () => ref.invalidate(_genre == null ? artistsProvider : artistsByGenreProvider(_genre!))),
            data: (list) => AlphaGrid<Artist>(
              items: list,
              nameOf: (a) => a.name,
              hintText: 'Filtrer les artistes…',
              trailing: const ShuffleLibraryButton(),
              rowExtent: 72,
              onRefresh: () => _genre == null
                  ? ref.refresh(artistsProvider.future)
                  : ref.refresh(artistsByGenreProvider(_genre!).future),
              itemBuilder: (context, artist) => ArtistRow(artist: artist),
            ),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── Vue Albums ─────────────────────────

class _AlbumsView extends ConsumerWidget {
  const _AlbumsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(albumsProvider);
    return albums.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErreurMouette(erreur: e, onReessayer: () => ref.invalidate(albumsProvider)),
      data: (list) => AlphaGrid<Album>(
        items: list,
        nameOf: (a) => a.name,
        hintText: 'Filtrer les albums…',
        trailing: const ShuffleLibraryButton(),
        // 2 colonnes sur téléphone : (largeur − 52) / 2 ≈ 180.
        maxCrossAxisExtent: 200,
        childAspectRatio: 0.75,
        onRefresh: () => ref.refresh(albumsProvider.future),
        itemBuilder: (context, album) => AlbumGridCard(album: album),
      ),
    );
  }
}

// ───────────────────────── Vue Genres ─────────────────────────

/// Les genres de la bibliothèque en grille : mosaïque des pochettes, nom et
/// contenu. Un genre s'ouvre sur sa page (albums + artistes).
///
/// Deux puces en tête basculent sur les ORIGINES (Québec, France…) : la même
/// grille, d'où viennent les artistes plutôt que ce qu'ils jouent. Chaque
/// page croise ensuite l'autre axe (Rock → Québec, Québec → Rock).
class _GenresView extends ConsumerStatefulWidget {
  const _GenresView();

  @override
  ConsumerState<_GenresView> createState() => _GenresViewState();
}

class _GenresViewState extends ConsumerState<_GenresView> {
  bool _origines = false;

  @override
  Widget build(BuildContext context) {
    final provider = _origines ? originesProvider : genresProvider;
    final items = ref.watch(provider);
    final bascule = SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 17),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: ChoiceChip(
              label: const Text('Genres'),
              selected: !_origines,
              onSelected: (_) => setState(() => _origines = false),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: ChoiceChip(
              avatar: const Icon(Icons.public, size: 16),
              label: const Text('Origines'),
              selected: _origines,
              onSelected: (_) => setState(() => _origines = true),
            ),
          ),
        ],
      ),
    );

    return Column(
      children: [
        bascule,
        Expanded(
          child: items.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErreurMouette(erreur: e, onReessayer: () => ref.invalidate(provider)),
            data: (list) {
              if (list.isEmpty) {
                return _origines
                    ? const MascotEmpty(
                        message: 'Aucune origine pour l\'instant',
                        hint: 'Lance la détection des genres dans Paramètres '
                            '→ Bibliothèque : elle trouve aussi d\'où vient '
                            'chaque artiste.',
                      )
                    : const MascotEmpty(
                        message: 'Aucun genre pour l\'instant',
                        hint: 'Assigne un genre depuis la fiche d\'un artiste, '
                            'ou lance la détection automatique dans '
                            'Paramètres → Bibliothèque.',
                      );
              }
              return AlphaGrid<GenreCount>(
                items: list,
                nameOf: (g) => g.name,
                hintText: _origines
                    ? 'Filtrer les origines…'
                    : 'Filtrer les genres…',
                trailing: IconButton.filledTonal(
                  tooltip: 'Gérer les genres',
                  icon: const Icon(Icons.tune),
                  onPressed: () => context.push('/genres'),
                ),
                // Mêmes proportions que la grille d'albums : vignette carrée
                // + deux lignes de texte.
                maxCrossAxisExtent: 200,
                childAspectRatio: 0.75,
                onRefresh: () => ref.refresh(provider.future),
                itemBuilder: (context, genre) => _GenreCard(
                  genre: genre,
                  route: _origines ? '/origine' : '/genre',
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Carte de genre : mosaïque des pochettes radius 20 + ombre, nom 14/700,
/// « N artistes · N albums » 12 gris.
class _GenreCard extends StatelessWidget {
  const _GenreCard({required this.genre, this.route = '/genre'});

  final GenreCount genre;

  /// La page qu'ouvre la carte : `/genre` ou `/origine`.
  final String route;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = [
      '${genre.artistCount} artiste${genre.artistCount > 1 ? 's' : ''}',
      if (genre.albumCount > 0)
        '${genre.albumCount} album${genre.albumCount > 1 ? 's' : ''}',
    ].join(' · ');

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => context.push(
        '$route?name=${Uri.encodeQueryComponent(genre.name)}',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [kArtShadow],
              ),
              child: GenreMosaic(urls: genre.artworkUrls),
            ),
          ),
          const SizedBox(height: 9),
          Text(
            genre.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Vue Années ─────────────────────────

/// Les millésimes de la bibliothèque (idée #80), par décennie, du plus récent
/// au plus ancien. Une année s'ouvre sur sa page : sa radio et ses albums.
class _YearsView extends ConsumerWidget {
  const _YearsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final years = ref.watch(yearsProvider);
    return years.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErreurMouette(erreur: e, onReessayer: () => ref.invalidate(yearsProvider)),
      data: (list) {
        if (list.isEmpty) {
          return const MascotEmpty(
            message: 'Aucune année pour l\'instant',
            hint: 'L\'année vient de l\'album : elle apparaît ici dès qu\'un '
                'album de la bibliothèque en porte une.',
          );
        }
        // Les années arrivent déjà triées du plus récent au plus ancien : on
        // se contente de les couper en décennies.
        final decades = <int, List<YearCount>>{};
        for (final y in list) {
          (decades[y.decade] ??= []).add(y);
        }

        return RefreshIndicator(
          onRefresh: () => ref.refresh(yearsProvider.future),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              for (final decade in decades.keys) ...[
                SliverToBoxAdapter(
                  child: SectionTitle('Années ${decade % 100 ~/ 10}0'),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 200,
                      childAspectRatio: 0.75,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => _YearCard(year: decades[decade]![i]),
                      childCount: decades[decade]!.length,
                    ),
                  ),
                ),
              ],
              SliverToBoxAdapter(
                child: SizedBox(
                  height: MediaQuery.paddingOf(context).bottom + 18,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Carte d'année : mosaïque des pochettes, le millésime en gros, et ce
/// qu'il pèse.
class _YearCard extends StatelessWidget {
  const _YearCard({required this.year});

  final YearCount year;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = [
      '${year.albumCount} album${year.albumCount > 1 ? 's' : ''}',
      if (year.songCount > 0)
        '${year.songCount} titre${year.songCount > 1 ? 's' : ''}',
    ].join(' · ');

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => context.push('/year/${year.year}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [kArtShadow],
              ),
              child: GenreMosaic(
                urls: year.artworkUrls,
                icon: Icons.history,
              ),
            ),
          ),
          const SizedBox(height: 9),
          Text(
            '${year.year}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Vue Favoris ─────────────────────────

class _FavoritesView extends ConsumerWidget {
  const _FavoritesView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorites = ref.watch(allFavoritesProvider);

    return favorites.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErreurMouette(erreur: e, onReessayer: () => ref.invalidate(allFavoritesProvider)),
      data: (songs) {
        if (songs.isEmpty) {
          return const MascotEmpty(
            message: 'Aucun favori pour l\'instant',
            hint: 'Appuie sur le cœur d\'un titre pour le retrouver ici.',
          );
        }
        return RefreshIndicator(
          onRefresh: () => ref.refresh(allFavoritesProvider.future),
          child: ListView.builder(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 18,
            ),
            itemCount: songs.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      FilledButton.icon(
                        onPressed: () =>
                            ref.read(playerActionsProvider).playSongs(songs),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Lecture'),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Lecture aléatoire',
                        icon: const Icon(Icons.shuffle),
                        onPressed: () => ref
                            .read(playerActionsProvider)
                            .playSongs(songs.toList()..shuffle()),
                      ),
                      const Spacer(),
                      Text(
                        '${songs.length} titre${songs.length > 1 ? 's' : ''}',
                        style: TextStyle(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
              }
              final song = songs[i - 1];
              return SongTile(
                song: song,
                onTap: () => ref
                    .read(playerActionsProvider)
                    .playSongs(songs, startIndex: i - 1),
                onLongPress: () => showSongMenu(context, song),
              );
            },
          ),
        );
      },
    );
  }
}

// ───────────────────────── Vue Playlists ─────────────────────────

class _PlaylistsView extends ConsumerWidget {
  const _PlaylistsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(playlistsProvider);

    return playlists.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErreurMouette(erreur: e, onReessayer: () => ref.invalidate(playlistsProvider)),
      data: (list) => RefreshIndicator(
        onRefresh: () => ref.refresh(playlistsProvider.future),
        child: ListView(
          padding: EdgeInsets.only(
            top: 8,
            bottom: MediaQuery.paddingOf(context).bottom + 18,
          ),
          children: [
            _PlaylistRow(
              vignette: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.14),
                ),
                child: Icon(
                  Icons.add,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              name: 'Nouvelle playlist',
              subtitle: 'Créer',
              onTap: () async {
                final name = await promptPlaylistName(context);
                if (name == null) return;
                await ref.read(playlistActionsProvider).create(name);
              },
            ),
            for (final p in list)
              _PlaylistRow(
                vignette: Artwork(
                  url: null,
                  size: 44,
                  borderRadius: 12,
                  icon: Icons.queue_music,
                ),
                name: p.name,
                subtitle: '${p.songCount} titre${p.songCount > 1 ? 's' : ''}',
                onTap: () => context.push(
                  '/playlist/${p.id}'
                  '?name=${Uri.encodeQueryComponent(p.name)}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rangée de playlist : vignette 44 r12, nom 14.5/700, « N titres » gris.
class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
    required this.vignette,
    required this.name,
    required this.subtitle,
    required this.onTap,
  });

  final Widget vignette;
  final String name;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: [
              vignette,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right,
                  size: 24, color: Color(0xFFB6BAC1)),
            ],
          ),
        ),
      ),
    );
  }
}

// (promptPlaylistName vit dans widgets/song_menu.dart.)
