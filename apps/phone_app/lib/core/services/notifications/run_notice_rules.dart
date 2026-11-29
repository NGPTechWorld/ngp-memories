/// How a backup or restore run ended, for its notification.
enum RunEnd {
  completed,

  /// The user confirmed «إيقاف» (on home, on the restore page, or from the notification's stop
  /// action, which opens the app first).
  stoppedByUser,

  /// Ended early on its own: laptop out of reach, connection lost, Android ended it, a failure.
  stopped,
}

enum RunNotice { none, finished, stopped }

/// Which notification a finished run posts.
///
/// - A run the user stopped says nothing: stopping always goes through the app, so they know.
/// - A run that stopped on its own always says so, with how far it got.
/// - A finished run is announced from the background, and from the app only when the app is not
///   in front. A run that had nothing new to send stays quiet (automatic runs check hourly).
RunNotice noticeFor({
  required RunEnd end,
  required bool inApp,
  required bool appInForeground,
  required int saved,
}) => switch (end) {
  RunEnd.stoppedByUser => RunNotice.none,
  RunEnd.stopped => RunNotice.stopped,
  RunEnd.completed when saved == 0 => RunNotice.none,
  RunEnd.completed when inApp && appInForeground => RunNotice.none,
  RunEnd.completed => RunNotice.finished,
};

/// Progress notifications are rebuilt at most once per [interval]; Android drops updates that
/// come faster, and each one costs a binder call.
class ProgressThrottle {
  ProgressThrottle({
    this.interval = const Duration(seconds: 2),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration interval;
  final DateTime Function() _clock;
  DateTime? _last;

  /// True when an update may be posted now. [force] for the last file, which always shows.
  bool take({bool force = false}) {
    final now = _clock();
    final last = _last;
    if (!force && last != null && now.difference(last) < interval) {
      return false;
    }
    _last = now;
    return true;
  }
}
