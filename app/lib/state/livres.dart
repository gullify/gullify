import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/livres_repository.dart';
import '../audio/audio_handler.dart';
import 'auth.dart';
import 'offline.dart';
import 'player.dart';

/// Livres audio (serveur 1.26.0, app 3.105.0) : le dossier « Livres audio »
/// de la personne, la progression d'un appareil à l'autre, LibriVox.

final livresRepositoryProvider = Provider<LivresRepository>(
  (ref) => LivresRepository(ref.watch(apiClientProvider)),
);

/// Tous les livres : en cours d'abord (le plus récent en tête), puis par titre.
///
/// Sans reprise automatique : la carte « Reprendre » de l'accueil ne doit pas
/// relancer le serveur en boucle quand il n'a pas encore les livres (serveur
/// d'avant 1.26.0) — l'accueil et l'écran des livres se relisent au geste.
final livresProvider = FutureProvider<List<Livre>>(
  (ref) => ref.watch(livresRepositoryProvider).lister(),
  retry: (_, _) => null,
);

/// Ceux qu'on a commencés sans les finir : la carte « Reprendre ».
final livresEnCoursProvider = FutureProvider<List<Livre>>((ref) async {
  final tous = await ref.watch(livresProvider.future);
  return [for (final l in tous) if (l.enCours) l];
}, retry: (_, _) => null);

final livreDetailProvider = FutureProvider.family<LivreDetail, int>(
  (ref, id) async {
    try {
      return await ref.watch(livresRepositoryProvider).detail(id);
    } catch (_) {
      // Sans réseau, la fiche gardée avec le livre téléchargé.
      final garde = (await ref.read(livresGardesProvider.future))[id];
      if (garde != null) return garde.detail;
      rethrow;
    }
  },
);

/// La recherche dans LibriVox : (mots, toutes les langues ?).
final librivoxRechercheProvider = FutureProvider.autoDispose
    .family<LibrivoxRecherche, (String, bool)>(
  (ref, q) => ref
      .watch(livresRepositoryProvider)
      .librivoxChercher(q.$1.trim(), toutesLangues: q.$2),
);

final librivoxFicheProvider = FutureProvider.autoDispose.family<LibrivoxLivre, int>(
  (ref, id) => ref.watch(livresRepositoryProvider).librivoxLivre(id),
);

/// Le catalogue de Radio-Canada OHdio : (mots, combien). Sans mots, les livres
/// en vedette d'abord.
final ohdioRechercheProvider =
    FutureProvider.autoDispose.family<OhdioRecherche, (String, int)>(
  (ref, q) =>
      ref.watch(livresRepositoryProvider).ohdioChercher(q.$1.trim(), max: q.$2),
);

final ohdioFicheProvider = FutureProvider.autoDispose.family<OhdioLivre, int>(
  (ref, id) => ref.watch(livresRepositoryProvider).ohdioLivre(id),
);

/// Les téléchargements LibriVox du serveur. Tant qu'un est en cours, la liste
/// se relit toutes les 3 s (et la bibliothèque à la fin de chacun).
final librivoxTravauxProvider =
    FutureProvider.autoDispose<List<LibrivoxTravail>>((ref) async {
  final travaux = await ref.watch(livresRepositoryProvider).librivoxTravaux();
  if (travaux.any((t) => t.enCours)) {
    final minuterie = Timer(const Duration(seconds: 3), ref.invalidateSelf);
    ref.onDispose(minuterie.cancel);
  }
  return travaux;
});

// ── Lecture ──────────────────────────────────────────────────────────────────

final livreActionsProvider = Provider<LivreActions>((ref) => LivreActions(ref));

class LivreActions {
  LivreActions(this._ref);

  final Ref _ref;

  /// Ajoute un livre OHdio à mes livres (écoute en ligne) ; [jouer] le lance
  /// aussitôt. Rend son id de livre.
  Future<int> ajouterOhdio(int ohdioId, {bool jouer = false}) async {
    final id = await _ref.read(livresRepositoryProvider).ohdioAjouter(ohdioId);
    _ref.invalidate(livresProvider);
    _ref.invalidate(ohdioFicheProvider(ohdioId));
    if (jouer) await this.jouer(id);
    return id;
  }

  /// Joue le livre où on l'avait laissé (au début s'il est fini, ou si
  /// [depuisLeDebut]). Les pistes gardées sur le téléphone jouent sans réseau.
  Future<void> jouer(int id, {bool depuisLeDebut = false}) async {
    final repo = _ref.read(livresRepositoryProvider);
    final garde = (await _ref.read(livresGardesProvider.future))[id];
    LivreDetail detail;
    try {
      detail = await repo.detail(id);
    } catch (_) {
      if (garde == null) rethrow;
      detail = garde.detail;
    }
    final p = detail.livre.progression;
    final reprendre = !depuisLeDebut && p != null && !p.termine;
    if (depuisLeDebut || (p?.termine ?? false)) {
      unawaited(repo.oublier(id).catchError((_) {}));
    }
    await _ref.read(audioHandlerProvider).playLivre(
          detail,
          piste: reprendre ? p.piste : 0,
          position: reprendre
              ? Duration(milliseconds: (p.position * 1000).round())
              : Duration.zero,
          vitesse: p?.vitesse ?? 1,
          fichiers: garde?.fichiers ?? const {},
        );
    _ref.invalidate(livresProvider);
  }

  /// La vitesse du livre qui joue ; retenue avec la progression.
  Future<void> vitesse(double v) async {
    await _ref.read(audioHandlerProvider).setVitesseLivre(v);
    final sync = _ref.read(livreProgressionSyncProvider)..vitesse = v;
    sync.envoyer();
  }

  Future<void> recommencer(int id) async {
    await _ref.read(livresRepositoryProvider).oublier(id);
    _ref.invalidate(livresProvider);
    _ref.invalidate(livreDetailProvider(id));
  }

  Future<void> marquerTermine(Livre l) async {
    await _ref.read(livresRepositoryProvider).sauverProgression(
          l.id,
          piste: (l.nbPistes - 1).clamp(0, 1 << 20),
          position: 0,
          vitesse: l.progression?.vitesse ?? 1,
          termine: true,
        );
    _ref.invalidate(livresProvider);
    _ref.invalidate(livreDetailProvider(l.id));
  }
}

// ── Progression ──────────────────────────────────────────────────────────────

/// Toutes les 20 s d'écoute, à chaque saut en arrière, à la pause, en quittant
/// le livre : la position part au serveur. Comme un podcast, mais par livre
/// (piste + position + vitesse).
const _kSauverToutesLes = Duration(seconds: 20);

/// Moins que ça à la fin de la dernière piste : le livre est fini.
const _kFin = Duration(seconds: 30);

class LivreProgressionSync {
  LivreProgressionSync(this._ref);

  final Ref _ref;

  /// Lus à l'arrivée sur un livre, pas à l'envoi : le dernier envoi part à
  /// la fermeture du fournisseur, où Riverpod interdit toute lecture.
  LivresRepository? _repo;

  /// La vitesse du lecteur (l'état de lecture la publie).
  double vitesse = 1;
  int? livre;
  int piste = 0;
  bool dernierePiste = false;
  Duration duree = Duration.zero;
  Duration position = Duration.zero;
  Duration envoye = Duration.zero;

  bool _ferme = false;

  bool get _aLaFin =>
      dernierePiste && duree > Duration.zero && position >= duree - _kFin;

  void envoyer({bool rafraichir = false}) {
    final id = livre;
    final repo = _repo;
    if (id == null || repo == null) return;
    envoye = position;
    final termine = _aLaFin;
    final vitesse = this.vitesse;
    unawaited(() async {
      try {
        await repo.sauverProgression(
              id,
              piste: piste,
              position: position.inMilliseconds / 1000,
              vitesse: vitesse,
              termine: termine,
            );
        if ((rafraichir || termine) && !_ferme) _ref.invalidate(livresProvider);
      } catch (_) {
        // Sans réseau : la prochaine occasion réécrira la position.
      }
    }());
  }

  void suivre(MediaItem? item, List<MediaItem> file) {
    final extras = item?.extras;
    final id = extras?[kLivre] as int?;
    final rang = extras?[kLivrePiste] as int?;
    if (id == livre && rang == piste) {
      final connue = item?.duration;
      if (connue != null && connue > Duration.zero) duree = connue;
      return;
    }
    // On quitte une piste (ou le livre) : où on en était part maintenant.
    if (livre != null && id != livre) envoyer(rafraichir: true);
    if (id != null) {
      _repo = _ref.read(livresRepositoryProvider);
    }
    livre = id;
    piste = rang ?? 0;
    duree = item?.duration ?? Duration.zero;
    dernierePiste = id != null &&
        !file.any((i) =>
            i.extras?[kLivre] == id && ((i.extras?[kLivrePiste] as int?) ?? 0) > piste);
    position = Duration.zero;
    envoye = Duration.zero;
    if (id != null) envoyer();
  }
}

final livreProgressionSyncProvider = Provider<LivreProgressionSync>((ref) {
  final sync = LivreProgressionSync(ref);
  ref.listen(currentMediaItemProvider, (_, next) {
    sync.suivre(next.value, ref.read(queueProvider).value ?? const []);
  });
  ref.listen(positionProvider, (_, next) {
    if (sync.livre == null) return;
    final ici = next.value;
    if (ici == null) return;
    sync.position = ici;
    final recul = ici < sync.envoye - const Duration(seconds: 2);
    if (recul || ici - sync.envoye >= _kSauverToutesLes) sync.envoyer();
  });
  ref.listen(playbackStateProvider, (prev, next) {
    final v = next.value?.speed;
    if (v != null && v > 0) sync.vitesse = v;
    final avant = prev?.value?.playing ?? false;
    final maintenant = next.value?.playing ?? false;
    final fini = next.value?.processingState == AudioProcessingState.completed;
    if (sync.livre != null && ((avant && !maintenant) || fini)) {
      sync.envoyer(rafraichir: true);
    }
  });
  ref.onDispose(() {
    sync.envoyer();
    sync._ferme = true;
  });
  return sync;
});

// ── Livres gardés sur le téléphone ───────────────────────────────────────────

class LivreGarde {
  const LivreGarde({
    required this.brut,
    required this.fichiers,
    required this.total,
  });

  factory LivreGarde.fromJson(Map<String, dynamic> j) => LivreGarde(
        brut: j['livre'] as Map<String, dynamic>,
        fichiers: {
          for (final e in (j['fichiers'] as Map? ?? const {}).entries)
            int.parse(e.key as String): e.value as String,
        },
        total: (j['total'] as num?)?.toInt() ?? 0,
      );

  /// La fiche du serveur, telle quelle (pistes, chapitres).
  final Map<String, dynamic> brut;

  /// Rang de piste → fichier sur le téléphone.
  final Map<int, String> fichiers;
  final int total;

  LivreDetail get detail => LivreDetail.fromJson(brut);
  bool get complet => fichiers.length >= total && total > 0;
  double get avance => total <= 0 ? 0 : fichiers.length / total;

  LivreGarde avec(int rang, String chemin) =>
      LivreGarde(brut: brut, fichiers: {...fichiers, rang: chemin}, total: total);

  Map<String, dynamic> toJson() => {
        'livre': brut,
        'fichiers': {for (final e in fichiers.entries) '${e.key}': e.value},
        'total': total,
      };
}

/// Les livres téléchargés sur le téléphone (`offline/livres/<id>/`), à part
/// des titres : un livre se garde ou s'efface en entier.
class LivresGardes extends AsyncNotifier<Map<int, LivreGarde>> {
  final _enCours = <int>{};

  Future<Directory> _dossier() async {
    final d = Directory('${(await ref.read(offlineDirProvider)()).path}/livres');
    await d.create(recursive: true);
    return d;
  }

  @override
  Future<Map<int, LivreGarde>> build() async {
    if (kIsWeb) return const {};
    try {
      final f = File('${(await _dossier()).path}/index.json');
      if (!await f.exists()) return const {};
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      return {
        for (final e in j.entries)
          int.parse(e.key): LivreGarde.fromJson(e.value as Map<String, dynamic>),
      };
    } catch (_) {
      return const {};
    }
  }

  bool telechargement(int id) => _enCours.contains(id);

  Future<void> _ecrire(Map<int, LivreGarde> tous) async {
    state = AsyncData(tous);
    final f = File('${(await _dossier()).path}/index.json');
    await f.writeAsString(jsonEncode({
      for (final e in tous.entries) '${e.key}': e.value.toJson(),
    }));
  }

  /// Descend tout le livre ; reprend là où un téléchargement coupé s'était
  /// arrêté (les pistes déjà là restent).
  Future<void> telecharger(int id) async {
    if (kIsWeb || _enCours.contains(id)) return;
    _enCours.add(id);
    try {
      final repo = ref.read(livresRepositoryProvider);
      final brut = await repo.detailBrut(id);
      final detail = LivreDetail.fromJson(brut);
      final avant = (state.value ?? const {})[id];
      var garde = LivreGarde(
        brut: brut,
        fichiers: avant?.fichiers ?? const {},
        total: detail.pistes.length,
      );
      await _ecrire({...?state.value, id: garde});
      final dossier = Directory('${(await _dossier()).path}/$id');
      await dossier.create(recursive: true);
      for (final p in detail.pistes) {
        if (!_enCours.contains(id)) return; // effacé pendant le téléchargement
        final deja = garde.fichiers[p.rang];
        if (deja != null && await File(deja).exists()) continue;
        final point = p.chemin.lastIndexOf('.');
        final ext = point >= 0 ? p.chemin.substring(point + 1) : 'mp3';
        final chemin = '${dossier.path}/${p.rang}.$ext';
        try {
          await ref.read(offlineFetcherProvider)(repo.pisteUrl(p.chemin), chemin);
        } catch (_) {
          try {
            await File(chemin).delete();
          } catch (_) {}
          rethrow;
        }
        garde = garde.avec(p.rang, chemin);
        await _ecrire({...?state.value, id: garde});
      }
    } finally {
      _enCours.remove(id);
      ref.notifyListeners();
    }
  }

  Future<void> supprimer(int id) async {
    _enCours.remove(id);
    try {
      await Directory('${(await _dossier()).path}/$id').delete(recursive: true);
    } catch (_) {}
    final tous = Map<int, LivreGarde>.of(state.value ?? const {})..remove(id);
    await _ecrire(tous);
  }
}

final livresGardesProvider =
    AsyncNotifierProvider<LivresGardes, Map<int, LivreGarde>>(LivresGardes.new);

// ── Mise en forme ────────────────────────────────────────────────────────────

/// « 8 h 05 », « 42 min », « 50 s ».
String dureeLivre(int secondes) {
  if (secondes >= 3600) {
    final h = secondes ~/ 3600;
    final m = (secondes % 3600) ~/ 60;
    return '$h h ${m.toString().padLeft(2, '0')}';
  }
  if (secondes >= 60) return '${(secondes / 60).round()} min';
  return '$secondes s';
}

/// Les vitesses proposées.
const vitessesLivre = [0.8, 0.9, 1.0, 1.1, 1.2, 1.3, 1.5, 1.75, 2.0];

String vitesseTexte(double v) {
  final t = v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
  return '${t.endsWith('.') ? t.substring(0, t.length - 1) : t}×'
      .replaceAll('.', ',');
}
