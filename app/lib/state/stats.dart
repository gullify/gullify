import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/stats_repository.dart';
import 'auth.dart';

final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => StatsRepository(ref.watch(apiClientProvider)),
);

final statsProvider = FutureProvider<ListeningStats>(
  (ref) => ref.watch(statsRepositoryProvider).stats(),
);

/// Les chiffres et les tops d'une période. Relus à chaque ouverture de l'écran.
/// « Depuis toujours », c'est [statsProvider].
final statsPeriodeProvider = FutureProvider.autoDispose
    .family<ListeningStats, PeriodeStats>(
      (ref, periode) => ref
          .watch(statsRepositoryProvider)
          .stats(depuis: periode.debut(DateTime.now())),
      retry: (_, _) => null,
    );
