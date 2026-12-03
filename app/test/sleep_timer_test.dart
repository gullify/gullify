// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gullify/audio/audio_handler.dart';
import 'package:gullify/audio/fade.dart';
import 'package:gullify/state/player.dart';
import 'package:gullify/state/sleep_timer.dart';

class _Handler extends Fake implements GullifyAudioHandler {
  @override
  void Function()? onSleepStop;
  final events = <String>[];

  @override
  Future<void> sleepFadeOutAndPause(Duration over) async =>
      events.add('baisse ${over.inSeconds}s');

  @override
  void sleepStopAfterTrack(bool on) => events.add('fin du titre $on');

  @override
  Future<void> sleepCancel() async => events.add('annule');
}

void main() {
  ProviderContainer make(_Handler h) => ProviderContainer(
        overrides: [audioHandlerProvider.overrideWithValue(h)],
      );

  test('la musique baisse sur les dernières secondes, pas d\'un coup', () {
    fakeAsync((async) {
      final h = _Handler();
      final c = make(h);
      c.read(sleepTimerProvider.notifier).start(const Duration(minutes: 10));
      h.events.clear();
      async.elapse(const Duration(minutes: 10) - kSleepFade * 2);
      expect(h.events, isEmpty);
      async.elapse(kSleepFade + const Duration(seconds: 1));
      expect(h.events, ['baisse ${kSleepFade.inSeconds}s']);
      c.dispose();
    });
  });

  test('une échéance plus courte que la descente baisse sur ce qui reste', () {
    fakeAsync((async) {
      final h = _Handler();
      final c = make(h);
      c.read(sleepTimerProvider.notifier).start(const Duration(seconds: 8));
      h.events.clear();
      async.elapse(const Duration(milliseconds: 10));
      expect(h.events, ['baisse 8s']);
      c.dispose();
    });
  });

  test('« Fin du titre » arme le lecteur ; l\'arrêt éteint la minuterie', () {
    final h = _Handler();
    final c = make(h);
    final n = c.read(sleepTimerProvider.notifier);
    n.startEndOfTrack();
    expect(c.read(sleepTimerProvider).endOfTrack, isTrue);
    expect(h.events.last, 'fin du titre true');
    h.onSleepStop!();
    expect(c.read(sleepTimerProvider).active, isFalse);
    c.dispose();
  });

  test('annuler rend la main au lecteur', () {
    final h = _Handler();
    final c = make(h);
    final n = c.read(sleepTimerProvider.notifier);
    n.startEndOfTrack();
    n.cancel();
    expect(h.events.last, 'annule');
    expect(c.read(sleepTimerProvider).active, isFalse);
    c.dispose();
  });
}
