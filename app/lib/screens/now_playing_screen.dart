import 'dart:ui' show ImageFilter;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../audio/audio_handler.dart';
import '../ecoute/ecoute.dart';
import '../ecoute/ecoute_widgets.dart';
import '../models/song.dart';
import '../state/favorites.dart';
import '../state/keep_screen_on.dart';
import '../state/player.dart';
import '../state/sleep_timer.dart';
import '../widgets/livre_lecteur.dart';
import '../widgets/artwork.dart';
import '../widgets/chords_sheet.dart';
import '../widgets/download_ailleurs_button.dart';
import '../widgets/glass_box.dart';
import '../widgets/glass_kit.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/lyrics_sheet.dart';
import '../widgets/retro_chrome.dart';
import '../widgets/retro_lcd.dart';
import '../widgets/queue_list.dart';
import '../widgets/share_sheet.dart';
import 'shell_screen.dart' show SideNavigationScope;

class NowPlayingScreen extends ConsumerWidget {
  const NowPlayingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(currentMediaItemProvider).value;
    if (item == null) {
      // Nothing playing (e.g. after stop) — leave the screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && context.canPop()) context.pop();
      });
      return const Scaffold(body: SizedBox.shrink());
    }

    // « Écouter sur… » (3.99.0) : la musique joue sur un autre appareil du
    // Wi-Fi, le lecteur devient sa télécommande.
    if (ref.watch(cibleProvider) != null) return const TelecommandeScreen();

    // Sur tablette et grand écran, les commandes vivent dans la barre de
    // lecture du bas de la fenêtre : le lecteur ouvert n'a plus à les porter,
    // il montre la pochette et, à côté, ce qui suit.
    if (SideNavigationScope.visibleOf(context)) {
      return KeepScreenOnScope(child: _WideNowPlaying(item: item));
    }

    final state = ref.watch(playbackStateProvider).value;
    final actions = ref.read(playerActionsProvider);
    final scheme = Theme.of(context).colorScheme;
    final isRadio = item.extras?['radio'] == true;
    final songId = item.extras?['songId'] as int?;
    // Un titre du dossier local (idée #114) porte un identifiant NÉGATIF : il
    // ne vient d'aucun serveur, et paroles, accords, partage et favoris n'ont
    // alors rien à interroger.
    final server = (songId ?? 1) > 0;
    final albumId = item.extras?['albumId'] as int?;
    final artistId = item.extras?['artistId'] as int?;
    // Un livre audio (3.105.0) : reculer / avancer, vitesse, chapitres.
    final livreId = item.extras?[kLivre] as int?;

    // La pochette floutée remplit l'arrière-plan (design Liquid Glass).
    final light = scheme.brightness == Brightness.light;
    final artUrl = item.artUri?.toString();
    // Rétro Winamp (idée #82) : le lecteur devient un châssis. Barre de titre
    // hachurée, afficheur à segments, boutons de transport carrés — et pas de
    // pochette floutée derrière : une façade de 1999 est opaque (idée #83).
    final retro = isRetroSkin(context);
    // Apple Liquid Glass (idée #106) : « il y a plein d'endroits où il ne
    // s'affiche même pas, comme le player ». C'était vrai — le lecteur plein
    // écran n'avait pas UNE surface de verre : des commandes nues posées sur
    // un voile opaque. Elles se rangent maintenant sur deux vitres, la fiche
    // du titre et le pupitre, et le voile s'éclaircit pour qu'il reste
    // quelque chose à laisser passer.
    final liquid = isLiquidSkin(context);

    // Le bas du lecteur — la fiche du titre, le transport, les actions
    // secondaires — est nommé ici plutôt que déplié dans l'arbre : sous
    // l'Apple Liquid Glass, ces blocs se rangent sur deux vitres ; partout
    // ailleurs ils restent posés les uns sous les autres, à l'identique.
    final titleRow = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // Sous le rétro, le titre reste écrit en clair sur la tôle
                // (idée #85) : le vert est réservé à ce qui vit derrière une
                // vitre — et l'afficheur juste au-dessus le dit déjà.
                style: retro
                    ? const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: Color(0xFFF2F2F7),
                      )
                    : const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
              ),
              if (item.artist != null)
                _DetailLink(
                  text: item.artist!,
                  path: artistId == null ? null : '/artist/$artistId',
                  chevronSize: 18,
                  style: retro
                      ? lcdTextStyle(size: 18, color: const Color(0xFF8F8FA0))
                      : TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurfaceVariant,
                        ),
                ),
            ],
          ),
        ),
        if (songId != null) _FavoriteButton(songId: songId),
        // Un titre d'ailleurs (YouTube, Bandcamp) : on l'aime, on le garde.
        if (songId == null && item.extras?[kLivre] == null)
          DownloadAilleursButton(item: item),
      ],
    );

    final transport = livreId != null && !retro
        ? Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                iconSize: 32,
                tooltip: 'Chapitre précédent',
                icon: const Icon(Icons.skip_previous),
                onPressed: actions.previous,
              ),
              const LivreSautButton(avant: false, size: 38),
              IconButton(
                iconSize: 72,
                icon: Icon(
                  (state?.playing ?? false)
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_fill,
                  color: scheme.primary,
                ),
                onPressed: actions.togglePlayPause,
              ),
              const LivreSautButton(avant: true, size: 38),
              IconButton(
                iconSize: 32,
                tooltip: 'Chapitre suivant',
                icon: const Icon(Icons.skip_next),
                onPressed: actions.next,
              ),
            ],
          )
        : retro
        ? _RetroControls(state: state, isRadio: isRadio)
        : Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                icon: Icon(
                  Icons.shuffle,
                  color:
                      (state?.shuffleMode ?? AudioServiceShuffleMode.none) !=
                          AudioServiceShuffleMode.none
                      ? scheme.primary
                      : null,
                ),
                onPressed: isRadio ? null : actions.toggleShuffle,
              ),
              IconButton(
                iconSize: 40,
                icon: const Icon(Icons.skip_previous),
                onPressed: isRadio ? null : actions.previous,
              ),
              IconButton(
                iconSize: 72,
                icon: Icon(
                  (state?.playing ?? false)
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_fill,
                  color: scheme.primary,
                ),
                onPressed: actions.togglePlayPause,
              ),
              IconButton(
                iconSize: 40,
                icon: const Icon(Icons.skip_next),
                onPressed: isRadio ? null : actions.next,
              ),
              IconButton(
                icon: Icon(
                  switch (state?.repeatMode ?? AudioServiceRepeatMode.none) {
                    AudioServiceRepeatMode.one => Icons.repeat_one,
                    _ => Icons.repeat,
                  },
                  color:
                      (state?.repeatMode ?? AudioServiceRepeatMode.none) !=
                          AudioServiceRepeatMode.none
                      ? scheme.primary
                      : null,
                ),
                onPressed: isRadio ? null : actions.cycleRepeat,
              ),
            ],
          );

    final actionsRowContent = Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        if (livreId != null) ...[
          _actionPlate(retro, const LivreVitesseButton()),
          _actionPlate(
            retro,
            IconButton(
              icon: const Icon(Icons.format_list_numbered_rounded),
              tooltip: 'Chapitres',
              onPressed: () => showChapitresLivre(context, livreId),
            ),
          ),
        ],
        if (!isRadio && server && livreId == null)
          _actionPlate(
            retro,
            IconButton(
              icon: const Icon(Icons.lyrics_outlined),
              tooltip: 'Paroles',
              onPressed: () => showLyricsSheet(context),
            ),
          ),
        if (!isRadio && server && livreId == null)
          _actionPlate(
            retro,
            IconButton(
              icon: const ChordsIcon(),
              tooltip: 'Accords guitare',
              onPressed: () =>
                  showChordsSheet(context, item.extras?['filePath'] as String?),
            ),
          ),
        _actionPlate(retro, const EcouterSurButton()),
        _actionPlate(retro, const _SleepTimerButton()),
        _actionPlate(retro, const _KeepScreenOnButton()),
        if (!isRadio && songId != null && server)
          _actionPlate(
            retro,
            IconButton(
              icon: const Icon(Icons.ios_share_rounded),
              tooltip: 'Partager',
              onPressed: () => showShareSheet(
                context,
                ShareTarget.song(
                  Song(
                    id: songId,
                    title: item.title,
                    filePath: item.extras?['filePath'] as String? ?? '',
                    albumId: albumId,
                    albumName: item.album,
                    artistId: artistId,
                    artistName: item.artist,
                    artworkUrl: artUrl,
                  ),
                ),
              ),
            ),
          ),
        if (!isRadio && livreId == null)
          _actionPlate(
            retro,
            IconButton(
              icon: const Icon(Icons.queue_music),
              tooltip: "File d'attente",
              onPressed: () => _showQueue(context),
            ),
          ),
      ],
    );

    // Sept actions depuis « Écouter sur… » (3.99.0) : sur un téléphone étroit,
    // la rangée rapetisse un peu plutôt que de déborder.
    final actionsRow = LayoutBuilder(
      builder: (context, box) => FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: box.maxWidth.isFinite && box.maxWidth > 7 * 48
              ? box.maxWidth
              : 7 * 48,
          child: actionsRowContent,
        ),
      ),
    );

    // Swipe vers le bas pour fermer le lecteur (en plus de la flèche).
    return KeepScreenOnScope(
      child: Dismissible(
      key: const ValueKey('now-playing'),
      direction: DismissDirection.down,
      onDismissed: (_) => context.pop(),
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: retro
            ? RetroTitleBar(
                title: isRadio ? 'Radio' : item.album ?? 'GulliFY',
                onTitleTap: albumId == null
                    ? null
                    : () => _openDetail(context, '/album/$albumId'),
                onClose: () => context.pop(),
              )
            : AppBar(
                backgroundColor: Colors.transparent,
                // Sous l'Apple Liquid Glass, la flèche de fermeture devient
                // une lentille ronde — la même que partout ailleurs dans
                // l'app (idée #106). Elle garde sa place et sa taille.
                leading: liquid
                    ? Center(
                        child: GlassIconButton(
                          icon: Icons.keyboard_arrow_down,
                          tooltip: 'Fermer',
                          size: 40,
                          onPressed: () => context.pop(),
                        ),
                      )
                    : IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down, size: 32),
                        onPressed: () => context.pop(),
                      ),
                centerTitle: true,
                title: Column(
                  children: [
                    Text(
                      isRadio ? 'RADIO' : 'EN LECTURE DEPUIS',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1.6,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (item.album != null)
                      _DetailLink(
                        text: item.album!,
                        path: livreId != null
                            ? '/livres/$livreId'
                            : albumId == null
                            ? null
                            : '/album/$albumId',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Sous le rétro, rien de tout ça : le châssis gris est opaque, la
            // pochette floutée en filigrane appartient au verre.
            if (artUrl != null && !retro)
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                child: Artwork(url: artUrl, borderRadius: 0),
              ),
            if (!retro)
              DecoratedBox(
                decoration: BoxDecoration(
                  // Le voile qui rend le texte lisible par-dessus la pochette
                  // floutée. Sous l'Apple Liquid Glass il s'allège d'un bon
                  // tiers (idée #106) : la lisibilité passe désormais par les
                  // vitres, et un voile à 85 % ne laisserait rien à réfracter
                  // — c'est ce qui donnait « le verre ne s'affiche même pas ».
                  color: switch ((light, liquid)) {
                    (true, false) => const Color(0xD9FFFFFF),
                    (true, true) => const Color(0x8CFFFFFF),
                    (false, false) => const Color(0xBF0A0C12),
                    (false, true) => const Color(0x8C0A0C12),
                  },
                ),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    // La pochette prend toute la place laissée libre et se
                    // recentre dedans, sans jamais dépasser 340. Deux Spacer
                    // et un carré de taille fixe la faisaient déborder du bas
                    // de l'écran sur un petit téléphone : là, elle rétrécit
                    // plutôt que de pousser les commandes dehors.
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: retro
                                // La pochette est SERTIE dans une plaque de
                                // chrome (idée #85) : le cadre est en relief,
                                // la vitre en creux dessous. Pas d'ombre
                                // portée — un châssis ne flotte pas.
                                ? RetroBevel(
                                    gradient: winampChrome,
                                    padding: const EdgeInsets.all(7),
                                    child: RetroBevel(
                                      sunken: true,
                                      fill: winampLcd,
                                      padding: const EdgeInsets.all(2),
                                      child: Artwork(
                                        url: item.artUri?.toString(),
                                        borderRadius: 0,
                                        icon: isRadio
                                            ? Icons.radio
                                            : Icons.music_note,
                                      ),
                                    ),
                                  )
                                : DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(28),
                                      // Idée #107 : sous l'Apple Liquid Glass,
                                      // plus une seule surface ne traîne de
                                      // halo gris — la pochette non plus. Une
                                      // ombre de 35 % sur 44 px est faite pour
                                      // le gris perle de Gullify ; posée sur
                                      // un fond d'écran coloré, elle le salit.
                                      // Ailleurs, elle ne bouge pas.
                                      boxShadow: [
                                        BoxShadow(
                                          color: liquid
                                              ? const Color(0x2E141932)
                                              : const Color(0x59141932),
                                          blurRadius: liquid ? 24 : 44,
                                          offset: Offset(0, liquid ? 10 : 22),
                                        ),
                                      ],
                                    ),
                                    child: Artwork(
                                      url: item.artUri?.toString(),
                                      borderRadius: 28,
                                      icon: isRadio
                                          ? Icons.radio
                                          : Icons.music_note,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    // Rétro Winamp (idée #82) : l'afficheur du lecteur de 1999
                    // se glisse au-dessus du titre — temps à segments, cases
                    // creuses, voyants et analyseur de spectre.
                    if (retro) ...[
                      RetroLcd(item: item),
                      const SizedBox(height: 12),
                    ],
                    // Apple Liquid Glass (idée #106) : les commandes ne
                    // flottent plus sur le voile, elles se posent sur deux
                    // vitres — la FICHE (titre, artiste, favori, forme d'onde)
                    // et le PUPITRE (transport et actions secondaires). C'est
                    // la même matière que le dock et le mini-lecteur : le
                    // lecteur cesse d'être le seul écran sans verre.
                    if (liquid) ...[
                      GlassBox(
                        radius: 30,
                        // Hors du shell, le flou en direct reste coupé (voir
                        // GlassBox) : c'est la lentille peinte qui tient la
                        // surface, comme sur les autres écrans de détail.
                        blur: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                          child: Column(
                            children: [
                              titleRow,
                              if (!isRadio) ...[
                                const SizedBox(height: 4),
                                _Waveform(
                                  duration: item.duration,
                                  seed: item.title,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      GlassBox(
                        radius: 30,
                        blur: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
                          child: Column(children: [transport, actionsRow]),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      titleRow,
                      const SizedBox(height: 10),
                      if (!isRadio)
                        _Waveform(duration: item.duration, seed: item.title),
                      const SizedBox(height: 8),
                      transport,
                      const SizedBox(height: 8),
                      actionsRow,
                      const SizedBox(height: 16),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

/// Les actions secondaires du lecteur (paroles, accords, minuterie, partage,
/// file) prennent chacune leur case sous le rétro — des plaques plates, sans
/// relief : elles ne sont pas les commandes de transport (idée #85).
Widget _actionPlate(bool retro, Widget child) =>
    retro ? RetroPlate(child: child) : child;

/// Ouvre une page de détail depuis le lecteur plein écran : il se referme
/// d'abord, la destination s'ouvre au-dessus de la page d'où l'on vient
/// (mini-lecteur toujours là). On n'empile pas un écran sous le plein écran,
/// sinon la flèche « bas » du lecteur ramènerait à l'artiste.
void _openDetail(BuildContext context, String path) {
  final router = GoRouter.of(context);
  if (context.canPop()) router.pop();
  // Le lecteur a pu être ouvert depuis cette page même (album → lecture →
  // lecteur → « album ») : sa fermeture suffit, on n'empile pas un doublon.
  if (router.routerDelegate.currentConfiguration.uri.toString() == path) return;
  router.push(path);
}

/// Nom d'album ou d'artiste cliquable (idée #64) : chevron discret pour
/// signaler qu'on peut y aller, texte simple quand l'identifiant manque
/// (radio, pré-écoute YouTube, titre sans album connu).
class _DetailLink extends StatelessWidget {
  const _DetailLink({
    required this.text,
    required this.path,
    required this.style,
    this.chevronSize = 15,
  });

  final String text;
  final String? path;
  final TextStyle style;
  final double chevronSize;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final destination = path;
    if (destination == null) return label;

    return InkWell(
      onTap: () => _openDetail(context, destination),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: label),
            Icon(Icons.chevron_right, size: chevronSize, color: style.color),
          ],
        ),
      ),
    );
  }
}

class _SleepTimerButton extends ConsumerWidget {
  const _SleepTimerButton();

  String _label(SleepTimerState t) {
    if (t.endOfTrack) return 'Fin du titre';
    final r = t.remaining;
    if (r == null) return '';
    final m = (r.inSeconds / 60).ceil();
    return '$m min';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.watch(sleepTimerProvider);
    final scheme = Theme.of(context).colorScheme;

    return IconButton(
      tooltip: 'Minuterie de sommeil',
      icon: Badge(
        isLabelVisible: timer.active,
        label: Text(_label(timer)),
        child: Icon(
          timer.active ? Icons.bedtime : Icons.bedtime_outlined,
          color: timer.active ? scheme.primary : null,
        ),
      ),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        builder: (context) => Consumer(
          builder: (context, ref, _) {
            final t = ref.watch(sleepTimerProvider);
            final notifier = ref.read(sleepTimerProvider.notifier);
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: Text(
                      'Minuterie de sommeil',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: t.active
                        ? Text('Active · ${_label(t)}')
                        : const Text('La lecture se mettra en pause'),
                  ),
                  for (final minutes in [15, 30, 45, 60])
                    ListTile(
                      leading: const Icon(Icons.timer_outlined),
                      title: Text('$minutes minutes'),
                      onTap: () {
                        notifier.start(Duration(minutes: minutes));
                        Navigator.pop(context);
                      },
                    ),
                  ListTile(
                    leading: const Icon(Icons.music_note_outlined),
                    title: const Text('À la fin du titre'),
                    onTap: () {
                      notifier.startEndOfTrack();
                      Navigator.pop(context);
                    },
                  ),
                  if (t.active)
                    ListTile(
                      leading: Icon(
                        Icons.close,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      title: const Text('Annuler la minuterie'),
                      onTap: () {
                        notifier.cancel();
                        Navigator.pop(context);
                      },
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Garder l'écran allumé tant que le lecteur est ouvert (comme le mode
/// cuisine de GulliEATS) : paroles, accords, ou la pochette sur un support.
class _KeepScreenOnButton extends ConsumerWidget {
  const _KeepScreenOnButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(keepScreenOnProvider);
    return IconButton(
      tooltip: on ? 'L’écran reste allumé' : 'Garder l’écran allumé',
      isSelected: on,
      icon: Icon(
        on ? Icons.light_mode_rounded : Icons.light_mode_outlined,
        color: on ? Theme.of(context).colorScheme.primary : null,
      ),
      onPressed: () {
        ref.read(keepScreenOnProvider.notifier).toggle();
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                on
                    ? 'L’écran peut de nouveau s’éteindre'
                    : 'L’écran reste allumé tant que le lecteur est ouvert',
              ),
              duration: const Duration(seconds: 2),
            ),
          );
      },
    );
  }
}

class _FavoriteButton extends ConsumerWidget {
  const _FavoriteButton({required this.songId});

  final int songId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Les favoris sont tenus par le serveur : un titre du dossier local
    // (identifiant négatif, idée #114) n'a nulle part où se poser.
    if (songId < 0) return const SizedBox.shrink();
    final isFavorite =
        ref.watch(favoriteIdsProvider).value?.contains(songId) ?? false;
    return IconButton(
      icon: Icon(
        isFavorite ? Icons.favorite : Icons.favorite_border,
        color: isFavorite ? Theme.of(context).colorScheme.primary : null,
      ),
      tooltip: 'Favori',
      onPressed: () => ref.read(favoriteIdsProvider.notifier).toggle(songId),
    );
  }
}

/// Les boutons de transport du châssis (idée #83) : des plaques carrées
/// gravées, serrées les unes contre les autres comme sur la façade d'origine,
/// à la place des ronds de Material. Les bascules (aléatoire, répétition)
/// restent enfoncées tant qu'elles sont actives — en 1999, un état se lisait
/// au relief, pas à la couleur.
class _RetroControls extends ConsumerWidget {
  const _RetroControls({required this.state, required this.isRadio});

  final PlaybackState? state;
  final bool isRadio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(playerActionsProvider);
    final playing = state?.playing ?? false;
    final shuffle =
        (state?.shuffleMode ?? AudioServiceShuffleMode.none) !=
        AudioServiceShuffleMode.none;
    final repeat = state?.repeatMode ?? AudioServiceRepeatMode.none;
    final repeating = repeat != AudioServiceRepeatMode.none;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        RetroButton(
          width: 38,
          height: 30,
          tooltip: 'Lecture aléatoire',
          active: shuffle,
          onPressed: isRadio ? null : actions.toggleShuffle,
          child: Icon(
            Icons.shuffle,
            size: 15,
            color: shuffle ? winampGreen : winampInk,
          ),
        ),
        const SizedBox(width: 8),
        RetroButton(
          width: 44,
          height: 36,
          tooltip: 'Titre précédent',
          onPressed: isRadio ? null : actions.previous,
          child: const RetroGlyph(RetroGlyphKind.previous, size: 11),
        ),
        RetroButton(
          width: 56,
          height: 36,
          tooltip: playing ? 'Pause' : 'Lecture',
          onPressed: actions.togglePlayPause,
          child: RetroGlyph(
            playing ? RetroGlyphKind.pause : RetroGlyphKind.play,
            size: 13,
          ),
        ),
        RetroButton(
          width: 44,
          height: 36,
          tooltip: 'Titre suivant',
          onPressed: isRadio ? null : actions.next,
          child: const RetroGlyph(RetroGlyphKind.next, size: 11),
        ),
        const SizedBox(width: 8),
        RetroButton(
          width: 38,
          height: 30,
          tooltip: 'Répétition',
          active: repeating,
          onPressed: isRadio ? null : actions.cycleRepeat,
          child: Icon(
            repeat == AudioServiceRepeatMode.one
                ? Icons.repeat_one
                : Icons.repeat,
            size: 15,
            color: repeating ? winampGreen : winampInk,
          ),
        ),
      ],
    );
  }
}

/// Scrubber « forme d'onde » du design : barres déterministes par titre,
/// portion écoulée en couleur accent, glisser/taper pour naviguer. Sous le
/// rétro (idée #83), la même prise devient la rainure et le bloc coulissant
/// du lecteur de 1999 — une onde dessinée n'existait pas encore.
class _Waveform extends ConsumerWidget {
  const _Waveform({required this.duration, required this.seed});

  final Duration? duration;
  final String seed;

  static const _barCount = 44;

  List<double> _bars() {
    // Pseudo-aléatoire stable : même chanson, même onde.
    var h = seed.hashCode;
    final bars = <double>[];
    for (var i = 0; i < _barCount; i++) {
      h = 0x1fffffff & (h * 31 + i * 2654435761);
      final v = (h % 1000) / 1000;
      bars.add(0.25 + 0.75 * v);
    }
    return bars;
  }

  void _seekTo(WidgetRef ref, double dx, double width) {
    final total = duration;
    if (total == null || total == Duration.zero) return;
    final fraction = (dx / width).clamp(0.0, 1.0);
    ref
        .read(playerActionsProvider)
        .seek(Duration(milliseconds: (total.inMilliseconds * fraction).round()));
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final position = ref.watch(positionProvider).value ?? Duration.zero;
    final total = duration ?? Duration.zero;
    final progress = total.inMilliseconds > 0
        ? (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
    final bars = _bars();
    final retro = isRetroSkin(context);
    // Les temps sont écrits sur la tôle, pas derrière la vitre (idée #85) :
    // gris, en VT323 — le phosphore est réservé à ce qui s'affiche.
    final labelStyle = retro
        ? lcdTextStyle(size: 15, color: const Color(0xFF8F8FA0))
        : TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          );

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) =>
                _seekTo(ref, d.localPosition.dx, constraints.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _seekTo(ref, d.localPosition.dx, constraints.maxWidth),
            child: SizedBox(
              height: 56,
              // Rétro Winamp (idée #85) : la forme d'onde ne disparaît pas,
              // elle passe DERRIÈRE une vitre — barres carrées, phosphore
              // pour ce qui est joué, vert éteint pour la suite. Le geste de
              // navigation (taper, glisser) est le même qu'ailleurs.
              child: retro
                  ? RetroLcdPanel(
                      padding: const EdgeInsets.all(5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final (i, h) in bars.indexed) ...[
                            Expanded(
                              child: ColoredBox(
                                color: (i + 0.5) / _barCount <= progress
                                    ? winampGreen
                                    : winampGreenDim,
                                child: SizedBox(height: 6 + 40 * h),
                              ),
                            ),
                            if (i < _barCount - 1) const SizedBox(width: 1),
                          ],
                        ],
                      ),
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (i, h) in bars.indexed) ...[
                          Expanded(
                            child: Container(
                              height: 8 + 44 * h,
                              decoration: BoxDecoration(
                                color: (i + 0.5) / _barCount <= progress
                                    ? scheme.primary
                                    : scheme.onSurface.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                          if (i < _barCount - 1) const SizedBox(width: 2),
                        ],
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(_fmt(position), style: labelStyle),
            Text(_fmt(total), style: labelStyle),
          ],
        ),
      ],
    );
  }
}

void _showQueue(BuildContext context) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (context, controller) => QueueList(scrollController: controller),
    ),
  );
}

/// Le lecteur ouvert sur tablette ou grand écran.
///
/// Au téléphone, le lecteur occupe tout l'écran et porte tout : commandes,
/// paroles et file s'ouvrent en feuilles par-dessus. Sur un grand écran, ça
/// faisait une page vide autour d'une pochette, la liste cachée derrière un
/// bouton. Ici les rôles se répartissent : les commandes restent dans la
/// barre du bas, toujours au même endroit ; le lecteur ouvert montre la
/// pochette à gauche et, à droite, ce qui suit — la file et les paroles, en
/// onglets.
class _WideNowPlaying extends ConsumerStatefulWidget {
  const _WideNowPlaying({required this.item});

  final MediaItem item;

  @override
  ConsumerState<_WideNowPlaying> createState() => _WideNowPlayingState();
}

class _WideNowPlayingState extends ConsumerState<_WideNowPlaying> {
  final _lyricsScroll = ScrollController();

  @override
  void dispose() {
    _lyricsScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    final retro = isRetroSkin(context);
    final liquid = isLiquidSkin(context);
    final isRadio = item.extras?['radio'] == true;
    final songId = item.extras?['songId'] as int?;
    // Voir la mise en page téléphone : un identifiant négatif est un titre du
    // dossier local, sans serveur derrière lui.
    final server = (songId ?? 1) > 0;
    final albumId = item.extras?['albumId'] as int?;
    final artistId = item.extras?['artistId'] as int?;
    final artUrl = item.artUri?.toString();

    final left = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_down, size: 32),
              tooltip: 'Réduire le lecteur',
              onPressed: () => context.pop(),
            ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(retro ? 0 : 28),
                      boxShadow: retro
                          ? null
                          : const [
                              BoxShadow(
                                color: Color(0x40141932),
                                blurRadius: 40,
                                offset: Offset(0, 18),
                              ),
                            ],
                    ),
                    child: Artwork(
                      url: artUrl,
                      borderRadius: 28,
                      icon: isRadio ? Icons.radio : Icons.music_note,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (item.artist != null)
                        _DetailLink(
                          text: item.artist!,
                          path: artistId == null ? null : '/artist/$artistId',
                          chevronSize: 18,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: scheme.primary,
                          ),
                        ),
                      if (item.album != null)
                        _DetailLink(
                          text: item.album!,
                          path: albumId == null ? null : '/album/$albumId',
                          style: TextStyle(
                            fontSize: 14.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (songId != null) _FavoriteButton(songId: songId),
                if (songId == null && item.extras?[kLivre] == null)
          DownloadAilleursButton(item: item),
              ],
            ),
            const SizedBox(height: 10),
            // Les actions qui n'ont pas trouvé place ailleurs. Paroles et file
            // sont dans le panneau ; lecture, saut et progression, dans la
            // barre du bas.
            Row(
              children: [
                if (!isRadio && server)
                  IconButton(
                    icon: const ChordsIcon(),
                    tooltip: 'Accords guitare',
                    onPressed: () => showChordsSheet(
                      context,
                      item.extras?['filePath'] as String?,
                    ),
                  ),
                const _SleepTimerButton(),
                const _KeepScreenOnButton(),
                if (!isRadio && songId != null && server)
                  IconButton(
                    icon: const Icon(Icons.ios_share_rounded),
                    tooltip: 'Partager',
                    onPressed: () => showShareSheet(
                      context,
                      ShareTarget.song(
                        Song(
                          id: songId,
                          title: item.title,
                          filePath: item.extras?['filePath'] as String? ?? '',
                          albumId: albumId,
                          albumName: item.album,
                          artistId: artistId,
                          artistName: item.artist,
                          artworkUrl: artUrl,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

    // Une radio n'a ni file ni paroles : pas de panneau, la pochette seule.
    final panel = isRadio
        ? null
        : GlassBox(
            radius: 24,
            blur: false,
            // Pas d'ombre : elle tombait sur la barre de lecture, juste en
            // dessous, en bande grise.
            shadow: false,
            // Le fond coloré du verre masquait le survol et l'encre des lignes
            // de la file : sans ce Material, aucun retour visuel à la souris.
            child: Material(
              type: MaterialType.transparency,
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    const SizedBox(height: 6),
                    TabBar(
                      dividerColor: Colors.transparent,
                      tabs: const [
                        Tab(text: 'À suivre'),
                        Tab(text: 'Paroles'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          const QueueList(),
                          CurrentLyrics(
                            controller: _lyricsScroll,
                            showTitle: false,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Même fond qu'au téléphone : la pochette floutée, sous un voile.
          if (artUrl != null && !retro)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
              child: Artwork(url: artUrl, borderRadius: 0),
            ),
          if (!retro)
            DecoratedBox(
              decoration: BoxDecoration(
                color: switch ((light, liquid)) {
                  (true, false) => const Color(0xD9FFFFFF),
                  (true, true) => const Color(0x8CFFFFFF),
                  (false, false) => const Color(0xBF0A0C12),
                  (false, true) => const Color(0x8C0A0C12),
                },
              ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Le panneau garde une largeur de liste lisible ; la
                  // pochette prend le reste.
                  final panelWidth = (constraints.maxWidth * 0.38).clamp(
                    320.0,
                    440.0,
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: left),
                      if (panel != null) ...[
                        const SizedBox(width: 28),
                        SizedBox(width: panelWidth, child: panel),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
