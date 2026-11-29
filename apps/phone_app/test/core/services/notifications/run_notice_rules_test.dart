import 'package:flutter_test/flutter_test.dart';
import 'package:phone_app/core/services/notifications/run_notice_rules.dart';

void main() {
  group('ProgressThrottle', () {
    test('posts at most once every two seconds', () {
      var now = DateTime.utc(2026, 11, 29, 12);
      final throttle = ProgressThrottle(clock: () => now);

      expect(throttle.take(), isTrue);
      now = now.add(const Duration(milliseconds: 1500));
      expect(throttle.take(), isFalse);
      now = now.add(const Duration(milliseconds: 600));
      expect(throttle.take(), isTrue);
    });

    test('the last file always gets through', () {
      final now = DateTime.utc(2026, 11, 29, 12);
      final throttle = ProgressThrottle(clock: () => now);

      expect(throttle.take(), isTrue);
      expect(throttle.take(force: true), isTrue);
    });
  });

  group('noticeFor', () {
    RunNotice decide(
      RunEnd end, {
      required bool inApp,
      required bool foreground,
      int saved = 3,
    }) => noticeFor(
      end: end,
      inApp: inApp,
      appInForeground: foreground,
      saved: saved,
    );

    test('a finished background run is always announced', () {
      expect(
        decide(RunEnd.completed, inApp: false, foreground: true),
        RunNotice.finished,
      );
      expect(
        decide(RunEnd.completed, inApp: false, foreground: false),
        RunNotice.finished,
      );
    });

    test('a finished in-app run is announced only when the app is away', () {
      expect(
        decide(RunEnd.completed, inApp: true, foreground: true),
        RunNotice.none,
      );
      expect(
        decide(RunEnd.completed, inApp: true, foreground: false),
        RunNotice.finished,
      );
    });

    test('a run that sent nothing new says nothing', () {
      expect(
        decide(RunEnd.completed, inApp: false, foreground: false, saved: 0),
        RunNotice.none,
      );
    });

    test('a run that stopped on its own is announced', () {
      for (final inApp in [true, false]) {
        for (final foreground in [true, false]) {
          expect(
            decide(RunEnd.stopped, inApp: inApp, foreground: foreground),
            RunNotice.stopped,
          );
        }
      }
    });

    test('a run the user stopped from the app says nothing', () {
      for (final inApp in [true, false]) {
        expect(
          decide(RunEnd.stoppedByUser, inApp: inApp, foreground: true),
          RunNotice.none,
        );
      }
    });
  });
}
