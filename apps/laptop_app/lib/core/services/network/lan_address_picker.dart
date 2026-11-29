import 'dart:io';

import 'package:laptop_app/data/entity/lan_address.dart';

/// A network adapter with its IPv4 addresses (a seam over [NetworkInterface] for tests).
class InterfaceInfo {
  const InterfaceInfo({required this.name, required this.ipv4});

  final String name;
  final List<String> ipv4;
}

/// Picks the addresses a phone on the same Wi-Fi can reach, best first: physical Wi-Fi or
/// Ethernet adapters with private addresses. Loopback, link-local and virtual adapters (WSL,
/// Hyper-V, VirtualBox, VMware, Docker, VPN tunnels, macOS bridges) are dropped.
class LanAddressPicker {
  const LanAddressPicker();

  static final _virtualName = RegExp(
    r'vethernet|hyper-v|virtualbox|vmware|vmnet|vbox|docker|wsl|loopback|'
    r'^lo\d*$|^utun|^awdl|^llw|^bridge|^veth|^br-|tailscale|zerotier|'
    r'wireguard|^tun|^tap|vpn|npcap|bluetooth',
    caseSensitive: false,
  );

  /// The phone is on Wi-Fi, so a Wi-Fi adapter is the safest guess (on a Mac `en0` is usually
  /// Wi-Fi); Ethernet on the same router comes next.
  static final _wifiName = RegExp(
    r'wi-?fi|wlan|wireless|^wl|^en0$',
    caseSensitive: false,
  );
  static final _ethernetName = RegExp(
    r'ethernet|^en\d+$|^eth\d+$',
    caseSensitive: false,
  );

  static bool isPrivate(String address) {
    final parts = address.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null)) return false;
    final a = parts[0]!, b = parts[1]!;
    return a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168);
  }

  static bool _isLoopbackOrLinkLocal(String address) =>
      address.startsWith('127.') || address.startsWith('169.254.');

  List<LanAddress> pick(List<InterfaceInfo> interfaces) {
    final ranked = <(int, int, LanAddress)>[];
    var order = 0;
    for (final interface in interfaces) {
      if (_virtualName.hasMatch(interface.name)) continue;
      for (final address in interface.ipv4) {
        if (_isLoopbackOrLinkLocal(address)) continue;
        final score =
            (isPrivate(address) ? 4 : 0) +
            (_wifiName.hasMatch(interface.name)
                ? 2
                : _ethernetName.hasMatch(interface.name)
                ? 1
                : 0);
        ranked.add((
          score,
          order++,
          LanAddress(interfaceName: interface.name, address: address),
        ));
      }
    }
    ranked.sort((x, y) => x.$1 != y.$1 ? y.$1 - x.$1 : x.$2 - y.$2);
    return [for (final entry in ranked) entry.$3];
  }

  /// Reads the machine's adapters.
  static Future<List<InterfaceInfo>> systemInterfaces() async {
    final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
    return [
      for (final interface in list)
        InterfaceInfo(
          name: interface.name,
          ipv4: [for (final a in interface.addresses) a.address],
        ),
    ];
  }
}
