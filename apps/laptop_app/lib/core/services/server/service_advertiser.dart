import 'package:bonsoir/bonsoir.dart';

/// mDNS service type the phone browses for (spec §5).
const String kMemoriesServiceType = '_ngpmemories._tcp';

/// Announces the laptop on the local network.
abstract class ServiceAdvertiser {
  /// [attributes] go in the TXT record: the phone matches `name` and `cert_sha256`.
  Future<void> start({
    required String name,
    required int port,
    required Map<String, String> attributes,
  });

  Future<void> stop();
}

class BonsoirAdvertiser implements ServiceAdvertiser {
  BonsoirBroadcast? _broadcast;

  @override
  Future<void> start({
    required String name,
    required int port,
    required Map<String, String> attributes,
  }) async {
    await stop();
    final broadcast = BonsoirBroadcast(
      service: BonsoirService(
        name: name,
        type: kMemoriesServiceType,
        port: port,
        attributes: attributes,
      ),
    );
    _broadcast = broadcast;
    await broadcast.initialize();
    await broadcast.start();
  }

  @override
  Future<void> stop() async {
    final broadcast = _broadcast;
    _broadcast = null;
    if (broadcast != null) await broadcast.stop();
  }
}
