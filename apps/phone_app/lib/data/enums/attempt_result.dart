/// How the last backup attempt ended (`lastAttemptResult`, spec §6).
enum AttemptResult {
  completed,
  laptopNotFound,
  needsPairing,
  laptopDiskFull,
  galleryDenied,
  cancelled,

  /// Stopped by the OS (time budget, worker stopped); the next run resumes.
  interrupted,
  failed;

  static AttemptResult fromName(Object? name) => AttemptResult.values
      .firstWhere((value) => value.name == name, orElse: () => failed);
}
