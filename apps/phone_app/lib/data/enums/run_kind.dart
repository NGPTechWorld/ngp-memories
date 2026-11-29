/// Who holds the run lock. Saved in the lock so a reopened app can say what is running, or what
/// was cut off when the app was closed.
enum RunKind {
  /// Started from the home screen.
  manualBackup,

  /// The hourly WorkManager task.
  automaticBackup,

  /// The weekly WorkManager task.
  scheduledBackup,
  restore,

  /// The "what's on the laptop" screen reading the hash cache (a few seconds).
  listing;

  bool get isBackup =>
      this == manualBackup ||
      this == automaticBackup ||
      this == scheduledBackup;

  /// Only the UI isolate runs these. A UI isolate that finds one held by a run it did not start
  /// knows that run died with the previous UI (one UI engine at a time).
  bool get runsInUi =>
      this == manualBackup || this == restore || this == listing;

  static RunKind? fromName(Object? name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    return null;
  }
}
