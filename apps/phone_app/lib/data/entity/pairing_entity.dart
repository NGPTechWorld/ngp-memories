/// The one laptop this phone is paired with (spec §5): who it is, how to reach it, and the
/// certificate it must present.
class PairingEntity {
  const PairingEntity({
    required this.deviceId,
    required this.deviceToken,
    required this.laptopName,
    required this.certSha256,
    required this.host,
    required this.port,
  });

  final String deviceId;
  final String deviceToken;
  final String laptopName;
  final String certSha256;

  /// Last address the laptop answered on.
  final String host;
  final int port;

  Uri get baseUri => Uri(scheme: 'https', host: host, port: port);

  PairingEntity withAddress(String host, int port) => PairingEntity(
    deviceId: deviceId,
    deviceToken: deviceToken,
    laptopName: laptopName,
    certSha256: certSha256,
    host: host,
    port: port,
  );
}
