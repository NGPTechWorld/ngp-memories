import '/core/utils/string_manager.dart';

/// Why a repository call did not succeed, in terms the screens act on (spec §8).
enum FailureKind {
  invalidQr,
  pairingRejected,

  /// The certificate is not the pinned one: never talk to it, ask to pair again.
  notYourLaptop,

  /// The laptop does not know this phone's token (401), or the phone has no pairing.
  notPaired,
  laptopNotFound,

  /// The laptop address is not on the local network: the app never talks to it.
  notLocalNetwork,
  laptopDiskFull,
  phoneStorageFull,
  galleryDenied,
  alreadyRunning,
  cancelled,

  /// The OS stopped the run (foreground-service time budget, worker stopped). It resumes next time.
  interrupted,

  /// The laptop answered in a way the phone never expects; worth a retry.
  protocolError,
  unexpected,
}

class AppFailure {
  const AppFailure(this.kind, [this.detail]);

  final FailureKind kind;

  /// For logs only; never shown.
  final String? detail;

  /// The screen must send the user back to pairing.
  bool get needsPairing =>
      kind == FailureKind.notYourLaptop || kind == FailureKind.notPaired;

  String get messageKey => switch (kind) {
    FailureKind.invalidQr => StringManager.errorInvalidQr,
    FailureKind.pairingRejected => StringManager.errorPairingRejected,
    FailureKind.notYourLaptop => StringManager.errorNotYourLaptop,
    FailureKind.notPaired => StringManager.errorNotPaired,
    FailureKind.laptopNotFound => StringManager.laptopNotFound,
    FailureKind.notLocalNetwork => StringManager.errorNotLocalNetwork,
    FailureKind.laptopDiskFull => StringManager.errorLaptopDiskFull,
    FailureKind.phoneStorageFull => StringManager.errorPhoneStorageFull,
    FailureKind.galleryDenied => StringManager.errorGalleryDenied,
    FailureKind.alreadyRunning => StringManager.errorAlreadyRunning,
    FailureKind.cancelled => StringManager.backupStopped,
    FailureKind.interrupted => StringManager.runInterrupted,
    FailureKind.protocolError ||
    FailureKind.unexpected => StringManager.errorGeneric,
  };

  @override
  String toString() => 'AppFailure($kind${detail == null ? '' : ': $detail'})';
}
