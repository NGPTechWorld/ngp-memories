import 'package:laptop_app/core/utils/string_manager.dart';

/// Why a repository call failed. The laptop app has no HTTP client of its own (the server is
/// embedded), so this replaces the template's `NetworkFailureModel`.
enum FailureCode {
  /// `LibraryIndex.open` found an unreadable index file; [AppFailure.detail] is its path.
  indexCorrupt,

  /// The TLS certificate exists but could not be read (locked or no permission). Nothing was
  /// regenerated: phones stay paired once it can be read again.
  certificateUnreadable,

  /// The library folder could not be created or written.
  libraryUnavailable,

  /// The server could not listen on any port.
  serverStartFailed,

  /// The server is not running (a call that needs it came too early).
  serverNotRunning,

  /// Settings could not be read or written.
  settingsUnavailable,

  /// The OS could not open the folder.
  openFolderFailed,

  /// The OS could not open or reveal a library file (gone, or no app for it).
  openFileFailed,
  unknown,
}

class AppFailure {
  const AppFailure(this.code, {this.detail, this._messageKey});

  final FailureCode code;

  /// Extra data for the screen (for [FailureCode.indexCorrupt]: the file path).
  final String? detail;
  final String? _messageKey;

  String get messageKey => _messageKey ?? _defaultKey(code);

  static String _defaultKey(FailureCode code) => switch (code) {
    FailureCode.indexCorrupt => StringManager.errorIndexCorrupt,
    FailureCode.certificateUnreadable =>
      StringManager.errorCertificateUnreadable,
    FailureCode.libraryUnavailable => StringManager.errorLibraryUnavailable,
    FailureCode.serverStartFailed => StringManager.errorServerStart,
    FailureCode.serverNotRunning => StringManager.errorServerNotRunning,
    FailureCode.settingsUnavailable => StringManager.errorSettings,
    FailureCode.openFolderFailed => StringManager.errorOpenFolder,
    FailureCode.openFileFailed => StringManager.errorOpenFile,
    FailureCode.unknown => StringManager.errorGeneric,
  };

  @override
  String toString() => 'AppFailure($code, $detail)';
}
