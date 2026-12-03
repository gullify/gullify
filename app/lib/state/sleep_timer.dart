import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/fade.dart';
import 'player.dart';

/// Minuterie d'arrêt : la musique baisse doucement pendant les [kSleepFade]
/// dernières secondes puis la lecture s'arrête ; ou, avec `endOfTrack`, le
/// titre en cours s'éteint à sa fin et le suivant ne démarre pas.
class SleepTimerState {
  const SleepTimerState({this.endsAt, this.endOfTrack = false});

  final DateTime? endsAt;
  final bool endOfTrack;

  bool get active => endsAt != null || endOfTrack;

  Duration? get remaining => endsAt?.difference(DateTime.now());
}

final sleepTimerProvider =
    NotifierProvider<SleepTimerNotifier, SleepTimerState>(
  SleepTimerNotifier.new,
);

class SleepTimerNotifier extends Notifier<SleepTimerState> {
  Timer? _timer;
  Timer? _tick;

  @override
  SleepTimerState build() {
    ref.onDispose(_cancelAll);
    return const SleepTimerState();
  }

  void start(Duration duration) {
    _cancelAll();
    ref.read(audioHandlerProvider).sleepCancel();
    state = SleepTimerState(endsAt: DateTime.now().add(duration));
    // La descente commence avant l'échéance, et finit avec elle.
    final lead = duration > kSleepFade ? kSleepFade : duration;
    _timer = Timer(duration - lead, () => _fire(lead));
    // Rafraîchit l'affichage du temps restant.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      state = SleepTimerState(endsAt: state.endsAt);
    });
  }

  /// S'arrête à la fin du titre en cours (pause au changement de piste).
  void startEndOfTrack() {
    _cancelAll();
    ref.read(audioHandlerProvider).sleepCancel();
    state = const SleepTimerState(endOfTrack: true);
    // Le lecteur lui-même descend sur la fin du titre, puis se met en pause
    // avant que le suivant ne s'entende.
    final handler = ref.read(audioHandlerProvider);
    handler.onSleepStop = _stopped;
    handler.sleepStopAfterTrack(true);
  }

  void cancel() {
    _cancelAll();
    state = const SleepTimerState();
    ref.read(audioHandlerProvider).sleepCancel();
  }

  void _stopped() {
    _cancelAll();
    state = const SleepTimerState();
  }

  void _fire(Duration lead) {
    final handler = ref.read(audioHandlerProvider);
    handler.onSleepStop = _stopped;
    _tick?.cancel();
    _tick = null;
    unawaited(handler.sleepFadeOutAndPause(lead));
  }

  void _cancelAll() {
    _timer?.cancel();
    _tick?.cancel();
    _timer = null;
    _tick = null;
  }
}
