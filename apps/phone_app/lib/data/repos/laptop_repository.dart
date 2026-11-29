import 'package:memories_core/memories_core.dart';

import '/core/services/discovery/laptop_discovery.dart';
import '/data/entity/pairing_entity.dart';
import '/data/models/app_failure.dart';
import '/data/models/app_response.dart';
import '/data/repos/pairing_repository.dart';

/// An open, pinned connection to the paired laptop. The caller closes [client].
class LaptopConnection {
  const LaptopConnection({
    required this.client,
    required this.host,
    required this.port,
    required this.ping,
    required this.pairing,
  });

  final MemoriesClient client;

  /// The pairing this connection was made with (the laptop's address may have been updated).
  final PairingEntity pairing;
  final String host;
  final int port;
  final PingResponse ping;
}

typedef ClientFactory =
    MemoriesClient Function(Uri baseUri, String certSha256, String deviceToken);

abstract class LaptopRepository {
  /// Finds the paired laptop: the last known address first, then mDNS. Fails with
  /// [FailureKind.laptopNotFound], [FailureKind.notYourLaptop] or [FailureKind.notPaired].
  Future<AppResponse<LaptopConnection>> connect();
}

class ImpLaptopRepository implements LaptopRepository {
  ImpLaptopRepository({
    required this._pairing,
    required this._discovery,
    ClientFactory? clientFactory,
  }) : _clientFactory = clientFactory ?? _defaultClient;

  final PairingRepository _pairing;
  final LaptopDiscovery _discovery;
  final ClientFactory _clientFactory;

  static MemoriesClient _defaultClient(Uri uri, String cert, String token) =>
      MemoriesClient(baseUri: uri, certSha256: cert, deviceToken: token);

  @override
  Future<AppResponse<LaptopConnection>> connect() async {
    final pairing = _pairing.current;
    if (pairing == null) {
      return const AppResponse.fail(AppFailure(FailureKind.notPaired));
    }
    try {
      final last = await _tryAt(pairing, pairing.host, pairing.port);
      switch (last) {
        case _Connected(:final connection):
          return AppResponse.ok(connection);
        case _Refused(:final failure)
            when failure.kind == FailureKind.notPaired:
          // The right laptop (pinned certificate) no longer knows this phone.
          return AppResponse.fail(failure);
        case _Refused() || _Unreachable():
          break;
      }
      // Unreachable, or another certificate at the old address: the laptop may have moved.
      final sawWrongCertificate = last is _Refused;

      final found = await _discovery.find((laptop) => matches(laptop, pairing));
      if (found != null &&
          (found.host != pairing.host || found.port != pairing.port)) {
        final moved = await _tryAt(pairing, found.host, found.port);
        final byCertificate = found.certSha256 == pairing.certSha256;
        switch (moved) {
          case _Connected(:final connection):
            await _pairing.updateAddress(found.host, found.port);
            return AppResponse.ok(connection);
          // A laptop found only by its name may simply be another machine with the same name:
          // that is "not found", never a reason to re-pair.
          case _Refused(:final failure) when byCertificate:
            return AppResponse.fail(failure);
          case _Refused() || _Unreachable():
            break;
        }
      }
      return AppResponse.fail(
        AppFailure(
          sawWrongCertificate
              ? FailureKind.notYourLaptop
              : FailureKind.laptopNotFound,
        ),
      );
    } on Object catch (error) {
      return AppResponse.fail(AppFailure(FailureKind.unexpected, '$error'));
    }
  }

  /// The pinned certificate decides. The name is only used when the advertisement carries no
  /// certificate hash at all.
  static bool matches(DiscoveredLaptop laptop, PairingEntity pairing) {
    final cert = laptop.certSha256;
    if (cert != null && cert.isNotEmpty) return cert == pairing.certSha256;
    return laptop.name == pairing.laptopName;
  }

  Future<_Attempt> _tryAt(PairingEntity pairing, String host, int port) async {
    final client = _clientFactory(
      Uri(scheme: 'https', host: host, port: port),
      pairing.certSha256,
      pairing.deviceToken,
    );
    try {
      final ping = await client.ping();
      return _Connected(
        LaptopConnection(
          client: client,
          host: host,
          port: port,
          ping: ping,
          pairing: pairing.withAddress(host, port),
        ),
      );
    } on MemoriesException catch (error) {
      client.close();
      final failure = failureFor(error);
      return switch (failure.kind) {
        FailureKind.notYourLaptop || FailureKind.notPaired => _Refused(failure),
        _ => const _Unreachable(),
      };
    }
  }
}

sealed class _Attempt {
  const _Attempt();
}

final class _Connected extends _Attempt {
  const _Connected(this.connection);

  final LaptopConnection connection;
}

/// The address answered but the phone must not use it: wrong certificate or unknown token.
final class _Refused extends _Attempt {
  const _Refused(this.failure);

  final AppFailure failure;
}

final class _Unreachable extends _Attempt {
  const _Unreachable();
}
