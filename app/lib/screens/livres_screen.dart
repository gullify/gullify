import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/api_client.dart';
import '../api/livres_repository.dart';
import '../audio/audio_handler.dart';
import '../state/livres.dart';
import '../state/player.dart';
import '../widgets/album_card.dart' show kArtShadow;
import '../widgets/artwork.dart';
import '../widgets/glass_box.dart';
import '../widgets/mascot_empty.dart';
import 'shell_screen.dart';

/// Livres audio (app 3.105.0, serveur 1.26.0).
///
/// Les livres sont ceux du dossier « Livres audio » de la musique de chacun —
/// posés à la main, ou téléchargés de LibriVox (domaine public) depuis l'app —
/// et ceux de Radio-Canada OHdio (3.106.0), écoutés en ligne seulement.
/// Un livre se reprend où on l'avait laissé, sur n'importe quel appareil.

String? _couverture(WidgetRef ref, String? c) =>
    ref.read(livresRepositoryProvider).couvertureUrl(c);

/// Un serveur d'avant les livres audio (1.26.0) ou d'avant OHdio (1.27.0) :
/// le fichier manque (certaines installations répondent alors la page de
/// l'app web, en 200) ou l'action est inconnue.
bool serveurTropAncienPourLivres(Object e) =>
    e is ApiException &&
    (e.code == 'bad_response' ||
        e.statusCode == 404 && e.code != 'not_found' ||
        e.code == 'invalid_request' && e.message == 'Action inconnue');

const _serveurTropAncien = 'Le serveur de ta maison est trop ancien pour les '
    'livres audio : mets-le à jour (Paramètres → Infos du serveur).';

String _texteErreur(Object e) {
  if (serveurTropAncienPourLivres(e)) return _serveurTropAncien;
  if (e is ApiException) return e.message;
  return '$e'.replaceFirst('Exception: ', '');
}

void _erreur(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(_texteErreur(e))),
  );
}

Future<void> _jouer(BuildContext context, WidgetRef ref, int id,
    {bool depuisLeDebut = false}) async {
  try {
    await ref.read(livreActionsProvider).jouer(id, depuisLeDebut: depuisLeDebut);
  } catch (e) {
    if (context.mounted) _erreur(context, e);
  }
}

// ───────────────────────── La liste ─────────────────────────

class LivresScreen extends ConsumerWidget {
  const LivresScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final livres = ref.watch(livresProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Livres audio'),
        actions: [
          IconButton(
            tooltip: 'Trouver un livre',
            icon: const Icon(Icons.travel_explore_rounded),
            onPressed: () => context.push('/livres/ohdio'),
          ),
        ],
      ),
      bottomNavigationBar: const DetailDock(),
      body: RefreshIndicator(
        onRefresh: () async {
          // Relit aussi le dossier : un livre qu'on vient d'y poser apparaît.
          try {
            await ref.read(livresRepositoryProvider).scanner();
          } catch (_) {}
          ref.invalidate(librivoxTravauxProvider);
          return ref.refresh(livresProvider.future);
        },
        child: livres.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              MascotEmpty(
                message: 'Les livres ne répondent pas',
                hint: _texteErreur(e),
                action: FilledButton(
                  onPressed: () => ref.invalidate(livresProvider),
                  child: const Text('Réessayer'),
                ),
              ),
            ],
          ),
          data: (tous) => _Liste(livres: tous),
        ),
      ),
    );
  }
}

class _Liste extends ConsumerWidget {
  const _Liste({required this.livres});

  final List<Livre> livres;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enCours = [for (final l in livres) if (l.enCours) l];
    final aLire = [for (final l in livres) if (!l.enCours && !l.termine) l];
    final finis = [for (final l in livres) if (l.termine) l];
    final travaux = ref.watch(librivoxTravauxProvider).value ?? const [];
    // Un téléchargement qui vient de finir : la bibliothèque se relit.
    ref.listen(librivoxTravauxProvider, (avant, apres) {
      final avantEnCours = (avant?.value ?? const [])
          .where((t) => t.enCours)
          .map((t) => t.id)
          .toSet();
      final finis = (apres.value ?? const [])
          .where((t) => !t.enCours && avantEnCours.contains(t.id));
      if (finis.isNotEmpty) ref.invalidate(livresProvider);
    });
    final visibles = [for (final t in travaux) if (t.enCours || t.etat == 'erreur') t];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
      children: [
        for (final t in visibles) _TravailTile(travail: t),
        if (livres.isEmpty)
          MascotEmpty(
            message: 'Aucun livre pour l’instant',
            hint: 'Écoute gratuitement les livres de Radio-Canada OHdio, '
                'télécharge un classique libre de LibriVox, ou pose tes livres '
                'dans le dossier « Livres audio » de ta musique (un dossier par livre).',
            action: FilledButton.icon(
              icon: const Icon(Icons.travel_explore_rounded),
              label: const Text('Trouver un livre'),
              onPressed: () => context.push('/livres/ohdio'),
            ),
          ),
        if (enCours.isNotEmpty) ...[
          const _Titre('En cours'),
          for (final l in enCours) _LivreTile(livre: l),
        ],
        if (aLire.isNotEmpty) ...[
          _Titre(enCours.isEmpty && finis.isEmpty ? 'Mes livres' : 'À écouter'),
          for (final l in aLire) _LivreTile(livre: l),
        ],
        if (finis.isNotEmpty) ...[
          const _Titre('Terminés'),
          for (final l in finis) _LivreTile(livre: l),
        ],
        if (livres.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.travel_explore_rounded),
              label: const Text('Trouver un livre'),
              onPressed: () => context.push('/livres/ohdio'),
            ),
          ),
      ],
    );
  }
}

class _Titre extends StatelessWidget {
  const _Titre(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: Text(
          texte,
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
        ),
      );
}

/// Une ligne de livre : pochette, titre, auteur, avancement.
class _LivreTile extends ConsumerWidget {
  const _LivreTile({required this.livre});

  final Livre livre;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final p = livre.progression;
    final garde = ref.watch(livresGardesProvider).value?[livre.id];
    final sousTitre = [
      if (livre.auteur != null) livre.auteur!,
      if (livre.enCours)
        '${p!.pourcent} % · reste ${dureeLivre(livre.reste)}'
      else if (livre.termine)
        'Terminé'
      else if (livre.duree > 0)
        dureeLivre(livre.duree),
    ].join(' · ');
    return InkWell(
      onTap: () => context.push('/livres/${livre.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Artwork(
              url: _couverture(ref, livre.couverture),
              size: 64,
              icon: Icons.menu_book_rounded,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    livre.titre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sousTitre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
                  if (livre.enCours) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: p!.pourcent / 100,
                        minHeight: 4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (garde != null && garde.complet)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.download_done_rounded,
                    size: 18, color: scheme.primary),
              ),
            IconButton(
              tooltip: livre.enCours ? 'Reprendre' : 'Écouter',
              icon: Icon(Icons.play_circle_fill, size: 36, color: scheme.primary),
              onPressed: () => _jouer(context, ref, livre.id),
            ),
          ],
        ),
      ),
    );
  }
}

/// Un téléchargement LibriVox en cours sur le serveur.
class _TravailTile extends ConsumerWidget {
  const _TravailTile({required this.travail});

  final LibrivoxTravail travail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final erreur = travail.etat == 'erreur';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: GlassBox(
        radius: 16,
        blur: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Artwork(url: travail.couverture, size: 48, icon: Icons.menu_book_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      travail.titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      erreur
                          ? 'Échec : ${travail.erreur ?? 'inconnu'}'
                          : 'Téléchargement… ${travail.fait}/${travail.total}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: erreur ? scheme.error : scheme.onSurfaceVariant,
                      ),
                    ),
                    if (!erreur) ...[
                      const SizedBox(height: 6),
                      LinearProgressIndicator(value: travail.avance, minHeight: 3),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: erreur ? 'Réessayer' : 'Annuler',
                icon: Icon(erreur ? Icons.refresh_rounded : Icons.close_rounded),
                onPressed: () async {
                  final repo = ref.read(livresRepositoryProvider);
                  try {
                    if (erreur) {
                      await repo.librivoxTelecharger(travail.id);
                    } else {
                      await repo.librivoxAnnuler(travail.id);
                    }
                  } catch (e) {
                    if (context.mounted) _erreur(context, e);
                  }
                  ref.invalidate(librivoxTravauxProvider);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── La fiche d'un livre ─────────────────────────

class LivreScreen extends ConsumerWidget {
  const LivreScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(livreDetailProvider(id));
    return Scaffold(
      appBar: AppBar(),
      bottomNavigationBar: const DetailDock(),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => MascotEmpty(message: 'Livre introuvable', hint: _texteErreur(e)),
        data: (d) => RefreshIndicator(
          onRefresh: () => ref.refresh(livreDetailProvider(id).future),
          child: _Fiche(detail: d),
        ),
      ),
    );
  }
}

class _Fiche extends ConsumerWidget {
  const _Fiche({required this.detail});

  final LivreDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final livre = detail.livre;
    final p = livre.progression;
    final item = ref.watch(currentMediaItemProvider).value;
    final joue = item?.extras?[kLivre] == livre.id;
    // Le chapitre en cours : celui qui joue, sinon celui de la progression.
    final courant = joue
        ? ref.read(audioHandlerProvider).chapitreCourant
        : p != null && p.commence
            ? detail.chapitreA(p.piste, p.position)
            : null;
    if (joue) ref.watch(positionProvider.select((p) => (p.value?.inSeconds ?? 0) ~/ 5));

    final gardes = ref.watch(livresGardesProvider).value ?? const {};
    final garde = gardes[livre.id];
    final enTelechargement =
        ref.read(livresGardesProvider.notifier).telechargement(livre.id);

    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
      children: [
        Center(
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [kArtShadow],
            ),
            child: Artwork(
              url: _couverture(ref, livre.couverture),
              size: 220,
              borderRadius: 14,
              icon: Icons.menu_book_rounded,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
          child: Column(
            children: [
              Text(
                livre.titre,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              if (livre.auteur != null) ...[
                const SizedBox(height: 4),
                Text(
                  livre.auteur!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                [
                  if (livre.duree > 0) dureeLivre(livre.duree),
                  '${detail.chapitres.length} chapitre${detail.chapitres.length > 1 ? 's' : ''}',
                  if (livre.deLibrivox) 'LibriVox',
                  if (livre.deOhdio) 'OHdio · en ligne',
                ].join(' · '),
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
              if (livre.lecteur != null) ...[
                const SizedBox(height: 2),
                Text(
                  'Lu par ${livre.lecteur}',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
        if (p != null && p.commence)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 16, 32, 0),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: p.pourcent / 100, minHeight: 5),
                ),
                const SizedBox(height: 6),
                Text(
                  '${p.pourcent} % · reste ${dureeLivre(livre.reste)}'
                  '${(p.vitesse - 1).abs() > 0.001 ? ' · ${vitesseTexte(p.vitesse)}' : ''}',
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(
              p != null && p.commence ? 'Reprendre' : livre.termine ? 'Réécouter' : 'Écouter',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            onPressed: () => _jouer(context, ref, livre.id),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            children: [
              // OHdio : écoute en ligne seulement, rien ne se garde.
              if (!kIsWeb && !livre.deOhdio)
                TextButton.icon(
                  icon: Icon(garde?.complet == true
                      ? Icons.download_done_rounded
                      : Icons.download_rounded),
                  label: Text(garde?.complet == true
                      ? 'Sur le téléphone'
                      : enTelechargement || garde != null
                          ? 'Téléchargement… ${((garde?.avance ?? 0) * 100).round()} %'
                          : 'Garder sur le téléphone'),
                  onPressed: () => _garder(context, ref, garde, enTelechargement),
                ),
              if (p != null && (p.commence || p.termine))
                TextButton.icon(
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('Recommencer'),
                  onPressed: () => _jouer(context, ref, livre.id, depuisLeDebut: true),
                ),
              if (!livre.termine)
                TextButton.icon(
                  icon: const Icon(Icons.done_all_rounded),
                  label: const Text('Marquer comme lu'),
                  onPressed: () => ref.read(livreActionsProvider).marquerTermine(livre),
                ),
              if (livre.deLibrivox || livre.deOhdio)
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Retirer'),
                  onPressed: () => _retirer(context, ref, livre),
                ),
            ],
          ),
        ),
        if ((detail.description ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _Description(texte: detail.description!),
          ),
        const _Titre('Chapitres'),
        for (var i = 0; i < detail.chapitres.length; i++)
          ListTile(
            dense: true,
            leading: SizedBox(
              width: 28,
              child: i == courant
                  ? Icon(joue ? Icons.graphic_eq : Icons.bookmark_rounded,
                      color: scheme.primary, size: 20)
                  : Text(
                      '${i + 1}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
            ),
            title: Text(
              detail.chapitres[i].titre,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: i == courant ? FontWeight.w800 : FontWeight.w500,
                color: i == courant ? scheme.primary : null,
              ),
            ),
            onTap: () => _chapitre(context, ref, detail, i, joue),
          ),
      ],
    );
  }

  Future<void> _chapitre(BuildContext context, WidgetRef ref, LivreDetail d,
      int i, bool joue) async {
    final c = d.chapitres[i];
    final handler = ref.read(audioHandlerProvider);
    if (!joue) {
      await _jouer(context, ref, d.livre.id);
    }
    await handler.allerAuChapitre(c);
  }

  Future<void> _garder(BuildContext context, WidgetRef ref, LivreGarde? garde,
      bool enCours) async {
    final gardes = ref.read(livresGardesProvider.notifier);
    if (garde?.complet == true || enCours) {
      final oui = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(enCours ? 'Arrêter le téléchargement ?' : 'Retirer du téléphone ?'),
          content: const Text('Le livre reste dans ta bibliothèque, sur le serveur.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Retirer')),
          ],
        ),
      );
      if (oui == true) await gardes.supprimer(detail.livre.id);
      return;
    }
    try {
      await gardes.telecharger(detail.livre.id);
    } catch (e) {
      if (context.mounted) _erreur(context, e);
    }
  }

  Future<void> _retirer(BuildContext context, WidgetRef ref, Livre livre) async {
    final oui = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Retirer ce livre ?'),
        content: Text(
          livre.deOhdio
              ? 'Il quitte ta liste, avec ton avancement. Il reste sur OHdio : '
                  'tu pourras le rajouter quand tu veux.'
              : 'Ses fichiers téléchargés de LibriVox seront effacés du serveur. '
                  'Tu pourras le retélécharger quand tu veux.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Retirer')),
        ],
      ),
    );
    if (oui != true) return;
    try {
      await ref.read(livresRepositoryProvider).supprimer(livre.id);
      await ref.read(livresGardesProvider.notifier).supprimer(livre.id);
      ref.invalidate(livresProvider);
      if (context.mounted) context.pop();
    } catch (e) {
      if (context.mounted) _erreur(context, e);
    }
  }
}

/// Le résumé, replié à quatre lignes.
class _Description extends StatefulWidget {
  const _Description({required this.texte});

  final String texte;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  bool _ouvert = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => setState(() => _ouvert = !_ouvert),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Text(
          widget.texte.replaceAll(RegExp(r'\n{2,}'), '\n'),
          maxLines: _ouvert ? null : 4,
          overflow: _ouvert ? TextOverflow.visible : TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13.5, height: 1.4, color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

// ───────────────────────── LibriVox ─────────────────────────

class LibrivoxScreen extends ConsumerStatefulWidget {
  const LibrivoxScreen({super.key});

  @override
  ConsumerState<LibrivoxScreen> createState() => _LibrivoxScreenState();
}

class _LibrivoxScreenState extends ConsumerState<LibrivoxScreen> {
  final _controleur = TextEditingController();
  Timer? _attente;
  String _q = '';
  bool _toutes = false;

  @override
  void dispose() {
    _attente?.cancel();
    _controleur.dispose();
    super.dispose();
  }

  void _frappe(String v) {
    _attente?.cancel();
    _attente = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _q = v.trim());
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final resultats = ref.watch(librivoxRechercheProvider((_q, _toutes)));
    return Scaffold(
      appBar: AppBar(title: const Text('LibriVox')),
      // (On y arrive par Radio-Canada OHdio, l'écran « Trouver un livre ».)
      bottomNavigationBar: const DetailDock(),
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
            child: Text(
              'Des classiques du domaine public, lus par des bénévoles. Gratuits '
              'et libres : le livre choisi se télécharge dans ta bibliothèque.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: GlassBox(
              radius: 16,
              blur: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(Icons.search, size: 22, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _controleur,
                        onChanged: _frappe,
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(
                          hintText: 'Un titre, un auteur…',
                          isDense: true,
                          border: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    if (_controleur.text.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _controleur.clear();
                          _frappe('');
                        },
                        child: Icon(Icons.close, size: 20, color: scheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: FilterChip(
                avatar: const Icon(Icons.translate, size: 18),
                label: const Text('Toutes les langues'),
                selected: _toutes,
                onSelected: (v) => setState(() => _toutes = v),
              ),
            ),
          ),
          ...resultats.when(
            loading: () => const [
              Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
            error: (e, _) => [MascotEmpty(message: 'LibriVox ne répond pas', hint: _texteErreur(e))],
            data: (r) => [
              if (!r.catalogue)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                  child: Text(
                    'Le serveur prépare le catalogue complet (une vingtaine de '
                    'minutes la première fois) : en attendant, la recherche se '
                    'fait par titre et par auteur.',
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                  ),
                ),
              if (r.livres.isEmpty)
                MascotEmpty(
                  message: _q.isEmpty ? 'Cherche un titre ou un auteur' : 'Rien trouvé',
                  hint: _q.isEmpty
                      ? null
                      : 'LibriVox ne garde que le domaine public : des classiques, '
                          'pas les nouveautés.',
                ),
              if (_q.isEmpty && r.livres.isNotEmpty)
                _Titre(_toutes ? 'Ajouts récents' : 'Ajouts récents en français'),
              for (final l in r.livres) _LibrivoxTile(livre: l),
              if (r.total > r.livres.length)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '${r.total} livres en tout : précise ta recherche.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LibrivoxTile extends ConsumerWidget {
  const _LibrivoxTile({required this.livre});

  final LibrivoxLivre livre;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Artwork(url: livre.couverture, size: 52, icon: Icons.menu_book_rounded),
      title: Text(livre.titre, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (livre.auteur.isNotEmpty) livre.auteur,
          if (livre.duree > 0) dureeLivre(livre.duree),
          if (livre.langue != 'French') livre.langue,
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: livre.livreId != null
          ? Icon(Icons.check_circle_rounded, color: scheme.primary)
          : livre.telechargement == 'en_cours'
              ? const SizedBox(
                  width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : null,
      onTap: () => context.push('/livres/librivox/${livre.id}'),
    );
  }
}

class LibrivoxFicheScreen extends ConsumerWidget {
  const LibrivoxFicheScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fiche = ref.watch(librivoxFicheProvider(id));
    final travaux = ref.watch(librivoxTravauxProvider).value ?? const [];
    final travail = travaux.where((t) => t.id == id).firstOrNull;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(),
      bottomNavigationBar: const DetailDock(),
      body: fiche.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => MascotEmpty(message: 'Livre introuvable', hint: _texteErreur(e)),
        data: (l) {
          final livreId = travail?.livreId ?? l.livreId;
          return ListView(
            padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
            children: [
              Center(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: const [kArtShadow],
                  ),
                  child: Artwork(
                    url: l.couverture,
                    size: 200,
                    borderRadius: 14,
                    icon: Icons.menu_book_rounded,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
                child: Column(
                  children: [
                    Text(
                      l.titre,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [if (l.auteur.isNotEmpty) l.auteur, if (l.annee != null && l.annee != '0') l.annee!]
                          .join(' · '),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (l.duree > 0) dureeLivre(l.duree),
                        '${l.sections} partie${l.sections > 1 ? 's' : ''}',
                        l.langue,
                      ].join(' · '),
                      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                    ),
                    if (l.lecteurs.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Lu par ${l.lecteurs}',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
                child: livreId != null
                    ? FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Écouter'),
                        onPressed: () => _jouer(context, ref, livreId),
                      )
                    : travail != null && travail.enCours
                        ? Column(
                            children: [
                              LinearProgressIndicator(value: travail.avance, minHeight: 5),
                              const SizedBox(height: 8),
                              Text('Téléchargement… ${travail.fait}/${travail.total}'),
                            ],
                          )
                        : FilledButton.icon(
                            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                            icon: const Icon(Icons.download_rounded),
                            label: Text(travail?.etat == 'erreur'
                                ? 'Réessayer le téléchargement'
                                : 'Ajouter à ma bibliothèque'),
                            onPressed: () async {
                              try {
                                await ref.read(livresRepositoryProvider).librivoxTelecharger(id);
                              } catch (e) {
                                if (context.mounted) _erreur(context, e);
                              }
                              ref.invalidate(librivoxTravauxProvider);
                            },
                          ),
              ),
              if (travail?.etat == 'erreur')
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                  child: Text(
                    travail!.erreur ?? 'Le téléchargement a échoué.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              if (l.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: _Description(texte: l.description),
                ),
              if (l.liste.isNotEmpty) ...[
                const _Titre('Parties'),
                for (var i = 0; i < l.liste.length; i++)
                  ListTile(
                    dense: true,
                    leading: SizedBox(
                      width: 28,
                      child: Text('${i + 1}', textAlign: TextAlign.center),
                    ),
                    title: Text(l.liste[i].titre, maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: l.liste[i].duree > 0
                        ? Text(dureeLivre(l.liste[i].duree),
                            style: TextStyle(color: scheme.onSurfaceVariant))
                        : null,
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ───────────────────────── Radio-Canada OHdio ─────────────────────────

/// Trouver un livre : le catalogue de Radio-Canada OHdio (livres québécois et
/// canadiens, gratuits, écoutés en ligne), et un lien vers LibriVox.
class OhdioScreen extends ConsumerStatefulWidget {
  const OhdioScreen({super.key});

  @override
  ConsumerState<OhdioScreen> createState() => _OhdioScreenState();
}

class _OhdioScreenState extends ConsumerState<OhdioScreen> {
  static const _page = 40;
  final _controleur = TextEditingController();
  Timer? _attente;
  String _q = '';
  int _max = _page;
  OhdioRecherche? _dernier;

  @override
  void dispose() {
    _attente?.cancel();
    _controleur.dispose();
    super.dispose();
  }

  void _frappe(String v) {
    _attente?.cancel();
    _attente = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _q = v.trim();
          _max = _page;
        });
      }
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final resultats = ref.watch(ohdioRechercheProvider((_q, _max)));
    // Pendant une nouvelle recherche (ou « Voir plus »), la liste d'avant
    // reste affichée.
    if (resultats.hasValue) _dernier = resultats.value;
    final r = resultats.value ?? _dernier;
    final chargement = resultats.isLoading;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trouver un livre'),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.public_rounded, size: 20),
            label: const Text('LibriVox'),
            onPressed: () => context.push('/livres/librivox'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: const DetailDock(),
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
            child: Text(
              'Les livres audio de Radio-Canada OHdio : des auteurs d’ici, lus '
              'par des comédiens, gratuits. Ils s’écoutent en ligne seulement.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: GlassBox(
              radius: 16,
              blur: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Icon(Icons.search, size: 22, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _controleur,
                        onChanged: _frappe,
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(
                          hintText: 'Un titre, un auteur, un genre…',
                          isDense: true,
                          border: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    if (_controleur.text.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _controleur.clear();
                          _frappe('');
                        },
                        child: Icon(Icons.close, size: 20, color: scheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (resultats.hasError && r == null)
            MascotEmpty(
              message: 'OHdio ne répond pas',
              hint: _texteErreur(resultats.error!),
              action: FilledButton(
                onPressed: () => ref.invalidate(ohdioRechercheProvider((_q, _max))),
                child: const Text('Réessayer'),
              ),
            )
          else if (r == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (!r.disponible)
              const MascotEmpty(
                message: 'OHdio ne répond pas',
                hint: 'Le site de Radio-Canada est injoignable pour l’instant.',
              )
            else if (r.livres.isEmpty)
              MascotEmpty(
                message: 'Rien trouvé',
                hint: 'Essaie LibriVox : des classiques libres, à télécharger.',
                action: OutlinedButton(
                  onPressed: () => context.push('/livres/librivox'),
                  child: const Text('Chercher sur LibriVox'),
                ),
              ),
            for (var i = 0; i < r.livres.length; i++) ...[
              if (_q.isEmpty && i == 0 && r.livres[i].vedette) const _Titre('En vedette'),
              if (_q.isEmpty && i > 0 && r.livres[i - 1].vedette && !r.livres[i].vedette)
                const _Titre('Tous les livres'),
              _OhdioTile(livre: r.livres[i]),
            ],
            if (r.total > r.livres.length)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: chargement
                      ? const CircularProgressIndicator()
                      : OutlinedButton(
                          onPressed: () => setState(() => _max = 500),
                          child: Text('Voir les ${r.total} livres'),
                        ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _OhdioTile extends StatelessWidget {
  const _OhdioTile({required this.livre});

  final OhdioLivre livre;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Artwork(url: livre.couverture, size: 52, icon: Icons.menu_book_rounded),
      title: Text(livre.titre, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (livre.auteur.isNotEmpty) livre.auteur,
          if (livre.genre != null) livre.genre!,
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: livre.livreId != null
          ? Icon(Icons.check_circle_rounded, color: scheme.primary)
          : null,
      onTap: () => context.push('/livres/ohdio/${livre.id}'),
    );
  }
}

class OhdioFicheScreen extends ConsumerStatefulWidget {
  const OhdioFicheScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<OhdioFicheScreen> createState() => _OhdioFicheScreenState();
}

class _OhdioFicheScreenState extends ConsumerState<OhdioFicheScreen> {
  bool _occupe = false;

  Future<void> _ajouter({required bool jouer}) async {
    setState(() => _occupe = true);
    try {
      await ref.read(livreActionsProvider).ajouterOhdio(widget.id, jouer: jouer);
      if (!jouer && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ajouté à tes livres')),
        );
      }
    } catch (e) {
      if (mounted) _erreur(context, e);
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fiche = ref.watch(ohdioFicheProvider(widget.id));
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(),
      bottomNavigationBar: const DetailDock(),
      body: fiche.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => MascotEmpty(message: 'Livre introuvable', hint: _texteErreur(e)),
        data: (l) => ListView(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
          children: [
            Center(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [kArtShadow],
                ),
                child: Artwork(
                  url: l.couverture,
                  size: 220,
                  borderRadius: 14,
                  icon: Icons.menu_book_rounded,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
              child: Column(
                children: [
                  Text(
                    l.titre,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                  ),
                  if (l.auteur.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      l.auteur,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (l.duree > 0) dureeLivre(l.duree),
                      '${l.parties.length} partie${l.parties.length > 1 ? 's' : ''}',
                      'OHdio · en ligne',
                    ].join(' · '),
                    style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
                  if (l.lecteur.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Lu par ${l.lecteur}',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: _occupe
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow_rounded),
                label: const Text(
                  'Écouter',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                onPressed: _occupe
                    ? null
                    : l.livreId != null
                        ? () => _jouer(context, ref, l.livreId!)
                        : () => _ajouter(jouer: true),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Center(
                child: l.livreId != null
                    ? TextButton.icon(
                        icon: const Icon(Icons.check_circle_rounded),
                        label: const Text('Dans mes livres'),
                        onPressed: () => context.push('/livres/${l.livreId}'),
                      )
                    : TextButton.icon(
                        icon: const Icon(Icons.bookmark_add_outlined),
                        label: const Text('Ajouter à mes livres'),
                        onPressed: _occupe ? null : () => _ajouter(jouer: false),
                      ),
              ),
            ),
            if (l.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: _Description(texte: l.description),
              ),
            if (l.parties.isNotEmpty) ...[
              const _Titre('Parties'),
              for (var i = 0; i < l.parties.length; i++)
                ListTile(
                  dense: true,
                  leading: SizedBox(
                    width: 28,
                    child: Text('${i + 1}', textAlign: TextAlign.center),
                  ),
                  title: Text(l.parties[i].titre, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: l.parties[i].duree > 0
                      ? Text(dureeLivre(l.parties[i].duree),
                          style: TextStyle(color: scheme.onSurfaceVariant))
                      : null,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Accueil : « Reprendre » ─────────────────────────

/// La carte « Reprendre » de l'accueil : le livre en cours le plus récent,
/// d'un tap. Rien du tout quand aucun livre n'est commencé.
class LivresReprendre extends ConsumerWidget {
  const LivresReprendre({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enCours = ref.watch(livresEnCoursProvider);
    final livres = enCours.hasError ? const <Livre>[] : enCours.value ?? const <Livre>[];
    if (livres.isEmpty) return const SizedBox.shrink();
    final l = livres.first;
    final p = l.progression!;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      child: GlassBox(
        radius: 20,
        blur: false,
        child: InkWell(
          onTap: () => context.push('/livres/${l.id}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Artwork(url: _couverture(ref, l.couverture), size: 56, icon: Icons.menu_book_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'REPRENDRE TON LIVRE',
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l.titre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${p.pourcent} % · reste ${dureeLivre(l.reste)}',
                        style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(value: p.pourcent / 100, minHeight: 4),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Reprendre',
                  icon: Icon(Icons.play_circle_fill, size: 40, color: scheme.primary),
                  onPressed: () => _jouer(context, ref, l.id),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
