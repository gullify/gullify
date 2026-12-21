import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/resume_store.dart';
import '../state/player.dart';
import 'artwork.dart';
import 'glass_box.dart';
import 'song_tile.dart' show formatDuration;

/// Ce qu'on écoutait avant de fermer l'app : la file gardée sur le téléphone
/// (ou dans le navigateur) pour Android Auto, relue pour l'accueil (3.108.0).
/// Se relit à chaque reprise retenue ou oubliée (changement de source).
final repriseMusiqueProvider = FutureProvider<ResumePoint?>((ref) {
  final handler = ref.watch(audioHandlerProvider);
  final sub = handler.resume.changements.listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return handler.pointDeReprise();
});

/// « Reprendre ta musique » (3.108.0) : la carte de l'accueil qui relance
/// d'un tap la file d'avant, au titre et à la seconde près — comme la carte
/// des livres juste en dessous. Seulement quand le lecteur est vide (à
/// l'ouverture de l'app) : dès que quelque chose joue, le mini-lecteur prend
/// le relais. Rien du tout si on n'a encore jamais rien écouté.
class MusiqueReprendre extends ConsumerStatefulWidget {
  const MusiqueReprendre({super.key});

  @override
  ConsumerState<MusiqueReprendre> createState() => _MusiqueReprendreState();
}

class _MusiqueReprendreState extends ConsumerState<MusiqueReprendre> {
  bool _relance = false;

  Future<void> _reprendre() async {
    if (_relance) return;
    setState(() => _relance = true);
    var reparti = false;
    try {
      reparti = await ref.read(audioHandlerProvider).reprendreMusique();
    } catch (_) {
      reparti = false;
    }
    if (!mounted) return;
    setState(() => _relance = false);
    if (!reparti) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Cette écoute ne peut pas repartir pour l\'instant.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Quelque chose est chargé dans le lecteur : le mini-lecteur suffit.
    final enCours = ref.watch(currentMediaItemProvider).value;
    if (enCours != null) return const SizedBox.shrink();
    final reprise = ref.watch(repriseMusiqueProvider);
    final point = reprise.hasError ? null : reprise.value;
    if (point == null) return const SizedBox.shrink();
    final s = point.song;
    final scheme = Theme.of(context).colorScheme;
    final position = point.position.inSeconds;
    final ou = position > 0 && s.duration > 0
        ? '${formatDuration(position)} sur ${formatDuration(s.duration)}'
        : (s.duration > 0 ? formatDuration(s.duration) : null);
    final sousTitre = [
      if (s.artistName?.isNotEmpty ?? false) s.artistName!,
      ?ou,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      child: GlassBox(
        radius: 20,
        blur: false,
        child: InkWell(
          onTap: _reprendre,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Artwork(url: s.artworkUrl, size: 56, icon: Icons.music_note_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'REPRENDRE TA MUSIQUE',
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      if (sousTitre.isNotEmpty)
                        Text(
                          sousTitre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                        ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(value: point.progress, minHeight: 4),
                      ),
                    ],
                  ),
                ),
                if (_relance)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                  )
                else
                  IconButton(
                    tooltip: 'Reprendre',
                    icon: Icon(Icons.play_circle_fill, size: 40, color: scheme.primary),
                    onPressed: _reprendre,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
