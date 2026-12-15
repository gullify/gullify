import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/playlist_repository.dart';
import '../state/offline.dart';
import '../state/offline_playlists.dart';
import '../state/player.dart';
import '../state/playlists.dart';
import 'shell_screen.dart';
import '../widgets/song_menu.dart';
import '../widgets/song_tile.dart';
import '../widgets/mascot_empty.dart';
import '../widgets/erreur_lisible.dart';

class PlaylistScreen extends ConsumerWidget {
  const PlaylistScreen({
    super.key,
    required this.playlistId,
    required this.name,
  });

  final int playlistId;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(playlistSongsProvider(playlistId));
    final actions = ref.read(playlistActionsProvider);

    return Scaffold(
      bottomNavigationBar: const DetailDock(),
      appBar: AppBar(
        title: Text(name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) async {
              switch (value) {
                case 'rename':
                  final newName =
                      await promptPlaylistName(context, initial: name);
                  if (newName == null) return;
                  await actions.rename(playlistId, newName);
                  if (context.mounted) {
                    context.pushReplacement(
                      '/playlist/$playlistId?name=${Uri.encodeQueryComponent(newName)}',
                    );
                  }
                case 'delete':
                  await actions.delete(playlistId);
                  if (context.mounted) context.pop();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Renommer')),
              PopupMenuItem(value: 'delete', child: Text('Supprimer')),
            ],
          ),
        ],
      ),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErreurMouette(erreur: e, onReessayer: () => ref.invalidate(playlistSongsProvider(playlistId))),
        data: (list) {
          if (list.isEmpty) {
            return const MascotEmpty(
              message: 'Playlist vide',
              hint: 'Ajoute des titres depuis leur menu (appui long).',
            );
          }
          final songs = [for (final e in list) e.song];
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Lecture'),
                        onPressed: () =>
                            ref.read(playerActionsProvider).playSongs(songs),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Lecture aléatoire',
                      icon: const Icon(Icons.shuffle),
                      onPressed: () => ref
                          .read(playerActionsProvider)
                          .playSongs(songs.toList()..shuffle()),
                    ),
                    if (offlineSupported) ...[
                      const SizedBox(width: 8),
                      _BoutonTelecharger(
                        playlistId: playlistId,
                        name: name,
                        entries: list,
                      ),
                    ],
                  ],
                ),
              ),
              if (offlineSupported) _LigneTelechargement(playlistId: playlistId),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) => Dismissible(
                    key: ValueKey(list[i].playlistSongId),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: Theme.of(context).colorScheme.errorContainer,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      child: const Icon(Icons.delete),
                    ),
                    onDismissed: (_) => actions.removeSong(
                      playlistId,
                      list[i].playlistSongId,
                    ),
                    child: SongTile(
                      song: list[i].song,
                      onTap: () => ref
                          .read(playerActionsProvider)
                          .playSongs(songs, startIndex: i),
                      onLongPress: () => showSongMenu(context, list[i].song),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

String _titres(int n) => n == 1 ? '1 titre' : '$n titres';

/// « Télécharger » : garde la playlist sur le téléphone (sa liste et ses
/// titres, y compris ceux qu'on y ajoutera). Trois états : pas gardée, gardée
/// mais incomplète (la flèche reprend ce qui manque), gardée et complète (la
/// coche, qui propose de la retirer).
class _BoutonTelecharger extends ConsumerWidget {
  const _BoutonTelecharger({
    required this.playlistId,
    required this.name,
    required this.entries,
  });

  final int playlistId;
  final String name;
  final List<PlaylistEntry> entries;

  Future<bool> _confirmer(BuildContext context, String titre, String texte,
      String oui) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(titre),
        content: Text(texte),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(oui),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suivies = ref.watch(offlinePlaylistsProvider).value ?? const {};
    ref.watch(offlineProvider); // les « restants » suivent les téléchargements
    final progres = ref.watch(offlineProgressProvider)[playlistId];
    final gardees = ref.read(offlinePlaylistsProvider.notifier);
    final suivie = suivies[playlistId];
    final messenger = ScaffoldMessenger.of(context);

    Future<void> lancer(Future<void> Function() travail, String fini) async {
      try {
        await travail();
        messenger.showSnackBar(SnackBar(content: Text(fini)));
      } catch (_) {
        messenger.showSnackBar(const SnackBar(
          content: Text(
            'Certains titres n\'ont pas pu être téléchargés. '
            'Touche le bouton pour réessayer.',
          ),
        ));
      }
    }

    if (progres != null) {
      return Tooltip(
        message: 'Téléchargement : ${progres.done} / ${progres.total}',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () async {
            final stop = await _confirmer(
              context,
              'Arrêter le téléchargement ?',
              'La playlist ne sera plus gardée sur le téléphone, et ses '
                  'titres déjà descendus seront retirés.',
              'Arrêter',
            );
            if (stop) await gardees.oublier(playlistId);
          },
          child: SizedBox(
            width: 48,
            height: 48,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: CircularProgressIndicator(
                strokeWidth: 3,
                value: progres.total > 0 ? progres.done / progres.total : null,
              ),
            ),
          ),
        ),
      );
    }
    if (suivie == null) {
      return IconButton.outlined(
        tooltip: 'Télécharger la playlist',
        icon: const Icon(Icons.download_outlined),
        onPressed: () => lancer(
          () => gardees.suivre(playlistId, name, entries),
          'Playlist téléchargée',
        ),
      );
    }
    if (gardees.manquants(suivie).isNotEmpty) {
      return IconButton.outlined(
        tooltip: 'Télécharger les titres qui manquent',
        icon: const Icon(Icons.download),
        onPressed: () =>
            lancer(() => gardees.completer(playlistId), 'Playlist téléchargée'),
      );
    }
    return IconButton.filledTonal(
      tooltip: 'Téléchargée — toucher pour la retirer du téléphone',
      icon: const Icon(Icons.download_done),
      onPressed: () async {
        final oui = await _confirmer(
          context,
          'Retirer du téléphone ?',
          'Les titres téléchargés pour cette playlist seront supprimés, sauf '
              'ceux qu\'une autre playlist ou un téléchargement à la main '
              'garde. La playlist reste sur ton serveur.',
          'Retirer',
        );
        if (oui) await gardees.oublier(playlistId);
      },
    );
  }
}

/// La ligne sous les boutons : ce que le téléphone garde de cette playlist.
class _LigneTelechargement extends ConsumerWidget {
  const _LigneTelechargement({required this.playlistId});

  final int playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suivie = ref.watch(offlinePlaylistsProvider).value?[playlistId];
    if (suivie == null) return const SizedBox.shrink();
    ref.watch(offlineProvider);
    final progres = ref.watch(offlineProgressProvider)[playlistId];
    final restants =
        ref.read(offlinePlaylistsProvider.notifier).manquants(suivie).length;
    final texte = progres != null
        ? 'Téléchargement · ${progres.done} / ${progres.total}'
        : restants > 0
            ? '${_titres(restants)} à télécharger — '
                'ils descendent seuls dès que tu es sur le Wi-Fi.'
            : 'Téléchargée · ${_titres(suivie.entries.length)} — '
                'les titres ajoutés plus tard se téléchargent aussi.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Icon(
            restants > 0 || progres != null
                ? Icons.downloading
                : Icons.download_done,
            size: 16,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texte,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
