/// The running server as the home screen shows it.
class ServerStatus {
  const ServerStatus({
    required this.port,
    required this.requestedPort,
    required this.libraryPath,
    required this.laptopName,
    required this.certificateSha256,
    required this.isAdvertising,
    this.certificateRegeneratedAt,
  });

  final int port;

  /// The port from settings. Differs from [port] when it was taken and the server fell back.
  final int requestedPort;
  final String libraryPath;
  final String laptopName;
  final String certificateSha256;

  /// False when mDNS could not start; phones can still reach the laptop by the QR's address.
  final bool isAdvertising;

  /// When the stored certificate was found broken and replaced (UTC). Kept until the user
  /// dismisses the notice, across restarts: every phone must pair again.
  final DateTime? certificateRegeneratedAt;

  bool get portFellBack => port != requestedPort;

  bool get showCertificateNotice => certificateRegeneratedAt != null;

  ServerStatus withoutCertificateNotice() => ServerStatus(
    port: port,
    requestedPort: requestedPort,
    libraryPath: libraryPath,
    laptopName: laptopName,
    certificateSha256: certificateSha256,
    isAdvertising: isAdvertising,
  );
}
