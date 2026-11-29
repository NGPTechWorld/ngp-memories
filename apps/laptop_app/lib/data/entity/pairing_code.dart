/// A QR pairing code: the encoded payload and when its single-use token stops working.
class PairingCode {
  const PairingCode({
    required this.payload,
    required this.host,
    required this.expiresAt,
  });

  /// `QrPayload.encode()`: what the QR shows.
  final String payload;
  final String host;

  /// UTC.
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) => !now.isBefore(expiresAt);

  Duration remainingAt(DateTime now) =>
      isExpiredAt(now) ? Duration.zero : expiresAt.difference(now);
}
