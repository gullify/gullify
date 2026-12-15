import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/audio_handler.dart';
import '../state/livres.dart';
import '../state/player.dart';
import 'erreur_lisible.dart';

/// Les commandes du lecteur propres aux livres audio (app 3.105.0) : reculer
/// de 15 s, avancer de 30 s, la vitesse du livre, ses chapitres.

/// L'icône d'un saut : la flèche ronde et le nombre de secondes dedans.
class IconeSaut extends StatelessWidget {
  const IconeSaut({super.key, required this.secondes, this.size = 34});

  /// Négatif = reculer.
  final int secondes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fleche = Icon(Icons.replay, size: size);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (secondes < 0)
            fleche
          else
            Transform.flip(flipX: true, child: fleche),
          Padding(
            padding: EdgeInsets.only(top: size * 0.08),
            child: Text(
              '${secondes.abs()}',
              style: TextStyle(
                fontSize: size * 0.27,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LivreSautButton extends ConsumerWidget {
  const LivreSautButton({super.key, required this.avant, this.size = 34});

  final bool avant;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.read(audioHandlerProvider);
    return IconButton(
      tooltip: avant
          ? 'Avancer de ${kLivreAvance.inSeconds} s'
          : 'Reculer de ${kLivreRecul.inSeconds} s',
      icon: IconeSaut(
        secondes: avant ? kLivreAvance.inSeconds : -kLivreRecul.inSeconds,
        size: size,
      ),
      onPressed: avant ? handler.fastForward : handler.rewind,
    );
  }
}

/// La vitesse du livre, en toutes lettres (« 1,25× ») : un tap ouvre le choix.
class LivreVitesseButton extends ConsumerWidget {
  const LivreVitesseButton({super.key, this.cycle = false});

  /// Un tap passe à la vitesse suivante au lieu d'ouvrir le choix (barre de
  /// lecture des grands écrans, qui n'a pas de navigateur au-dessus d'elle).
  final bool cycle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // La vitesse vit dans l'état de lecture : le bouton suit les changements.
    final vitesse = ref.watch(playbackStateProvider).value?.speed ??
        ref.read(audioHandlerProvider).vitesseLivre;
    final scheme = Theme.of(context).colorScheme;
    return TextButton(
      onPressed: () {
        if (!cycle) {
          showVitesseLivre(context);
          return;
        }
        final i = vitessesLivre.indexWhere((v) => v > vitesse + 0.001);
        ref
            .read(livreActionsProvider)
            .vitesse(i < 0 ? vitessesLivre.first : vitessesLivre[i]);
      },
      style: TextButton.styleFrom(
        foregroundColor:
            (vitesse - 1).abs() > 0.001 ? scheme.primary : scheme.onSurface,
        minimumSize: const Size(48, 48),
      ),
      child: Text(
        vitesseTexte(vitesse),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    );
  }
}

Future<void> showVitesseLivre(BuildContext context) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final actuelle = ref.watch(playbackStateProvider).value?.speed ?? 1;
          final scheme = Theme.of(context).colorScheme;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Vitesse de lecture',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Retenue pour ce livre, sur tous tes appareils.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final v in vitessesLivre)
                        ChoiceChip(
                          label: Text(vitesseTexte(v)),
                          selected: (v - actuelle).abs() < 0.001,
                          onSelected: (_) =>
                              ref.read(livreActionsProvider).vitesse(v),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

/// Les chapitres du livre qui joue ; le chapitre en cours est marqué, un tap
/// y va.
Future<void> showChapitresLivre(BuildContext context, int livreId) =>
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (context, controleur) => Consumer(
          builder: (context, ref, _) {
            final detail = ref.watch(livreDetailProvider(livreId));
            // La position fait avancer la marque du chapitre en cours.
            ref.watch(positionProvider);
            final handler = ref.read(audioHandlerProvider);
            final courant = handler.chapitreCourant;
            final scheme = Theme.of(context).colorScheme;
            return detail.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErreurMouette(erreur: e, onReessayer: () => ref.invalidate(livreDetailProvider(livreId))),
              data: (d) => ListView.builder(
                controller: controleur,
                itemCount: d.chapitres.length,
                itemBuilder: (context, i) {
                  final c = d.chapitres[i];
                  final ici = i == courant;
                  return ListTile(
                    leading: SizedBox(
                      width: 32,
                      child: ici
                          ? Icon(Icons.graphic_eq, color: scheme.primary)
                          : Text(
                              '${i + 1}',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                    ),
                    title: Text(
                      c.titre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: ici ? FontWeight.w800 : FontWeight.w500,
                        color: ici ? scheme.primary : null,
                      ),
                    ),
                    onTap: () {
                      handler.allerAuChapitre(c);
                      Navigator.of(context).pop();
                    },
                  );
                },
              ),
            );
          },
        ),
      ),
    );
