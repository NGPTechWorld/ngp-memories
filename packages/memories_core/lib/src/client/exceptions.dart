sealed class MemoriesException implements Exception {
  const MemoriesException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Wi-Fi gone, laptop asleep, timeout: worth retrying later.
final class LaptopUnreachableException extends MemoriesException {
  const LaptopUnreachableException(super.message);
}

/// The server's certificate is not the one from the QR code: never send data to it.
/// The address is outside the local network. The app only talks to a computer on the same
/// network, so nothing was sent.
final class NotLocalNetworkException extends MemoriesException {
  const NotLocalNetworkException()
    : super('The laptop address is outside the local network.');
}

final class CertificateMismatchException extends MemoriesException {
  const CertificateMismatchException()
    : super('The laptop certificate does not match.');
}

final class UnauthorizedException extends MemoriesException {
  const UnauthorizedException()
    : super('This phone is not paired with the laptop.');
}

final class PairingRejectedException extends MemoriesException {
  const PairingRejectedException()
    : super('The pairing code is wrong, used or expired.');
}

final class OffsetMismatchException extends MemoriesException {
  const OffsetMismatchException(this.receivedBytes)
    : super('Upload offset mismatch.');

  final int receivedBytes;
}

final class MemoriesApiException extends MemoriesException {
  const MemoriesApiException(this.statusCode, this.code, String message)
    : super(message);

  final int statusCode;
  final String code;
}
