import 'dart:async';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/foundation.dart';

/// A laptop that answered the mDNS browse, with the TXT attributes it advertises.
class DiscoveredLaptop {
  const DiscoveredLaptop({
    required this.name,
    required this.host,
    required this.port,
    this.certSha256,
  });

  final String name;
  final String host;
  final int port;
  final String? certSha256;
}

abstract class LaptopDiscovery {
  static const String serviceType = '_ngpmemories._tcp';

  /// Browses the local network until a laptop for which [matches] is true resolves, or
  /// [timeout] passes. Never throws: no network, no permission or no match all return null.
  Future<DiscoveredLaptop?> find(
    bool Function(DiscoveredLaptop laptop) matches, {
    Duration timeout = const Duration(seconds: 6),
  });
}

class BonsoirLaptopDiscovery implements LaptopDiscovery {
  @override
  Future<DiscoveredLaptop?> find(
    bool Function(DiscoveredLaptop laptop) matches, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final discovery = BonsoirDiscovery(type: LaptopDiscovery.serviceType);
    final found = Completer<DiscoveredLaptop?>();
    StreamSubscription<BonsoirDiscoveryEvent>? subscription;
    try {
      await discovery.initialize();
      subscription = discovery.eventStream?.listen((event) {
        switch (event) {
          case BonsoirDiscoveryServiceFoundEvent(:final service):
            service.resolve(discovery.serviceResolver);
          case BonsoirDiscoveryServiceResolvedEvent(:final service) ||
              BonsoirDiscoveryServiceUpdatedEvent(:final service):
            final laptop = _toLaptop(service);
            if (laptop != null && matches(laptop) && !found.isCompleted) {
              found.complete(laptop);
            }
          default:
            break;
        }
      });
      await discovery.start();
      return await found.future.timeout(timeout, onTimeout: () => null);
    } on Object catch (error) {
      debugPrint('LaptopDiscovery: browse failed: $error');
      return null;
    } finally {
      await subscription?.cancel();
      try {
        await discovery.stop();
      } on Object {
        // Already stopped or never started.
      }
    }
  }

  static DiscoveredLaptop? _toLaptop(BonsoirService? service) {
    if (service == null) return null;
    final host = service.hostAddress ?? service.hostname;
    if (host == null || service.port <= 0) return null;
    return DiscoveredLaptop(
      name: service.attributes['name'] ?? service.name,
      host: host,
      port: service.port,
      certSha256: service.attributes['cert_sha256'],
    );
  }
}
