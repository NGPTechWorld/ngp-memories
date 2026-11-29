import 'package:flutter_test/flutter_test.dart';
import 'package:laptop_app/core/services/network/lan_address_picker.dart';

void main() {
  const picker = LanAddressPicker();
  List<String> pick(Map<String, List<String>> interfaces) => picker
      .pick([
        for (final entry in interfaces.entries)
          InterfaceInfo(name: entry.key, ipv4: entry.value),
      ])
      .map((a) => a.address)
      .toList();

  test('prefers Wi-Fi and Ethernet with private addresses', () {
    expect(
      pick({
        'vEthernet (WSL)': ['172.24.0.1'],
        'Ethernet': ['10.0.0.5'],
        'Wi-Fi': ['192.168.1.20'],
      }),
      ['192.168.1.20', '10.0.0.5'],
    );
  });

  test('skips loopback, link-local and virtual adapters', () {
    expect(
      pick({
        'Loopback Pseudo-Interface 1': ['127.0.0.1'],
        'Ethernet 3': ['169.254.10.2'],
        'VirtualBox Host-Only Network': ['192.168.56.1'],
        'VMware Network Adapter VMnet8': ['192.168.80.1'],
        'docker0': ['172.17.0.1'],
        'vEthernet (Default Switch)': ['172.20.0.1'],
        'utun3': ['10.8.0.2'],
        'bridge100': ['192.168.64.1'],
        'en0': ['192.168.1.30'],
      }),
      ['192.168.1.30'],
    );
  });

  test('ranks private ranges above public ones, all three private ranges', () {
    expect(
      pick({
        'Ethernet': ['8.8.8.8', '172.16.5.4'],
        'Wi-Fi': ['10.1.2.3'],
        'Ethernet 2': ['192.168.0.9'],
      }),
      ['10.1.2.3', '172.16.5.4', '192.168.0.9', '8.8.8.8'],
    );
  });

  test('172.32.x is not private', () {
    expect(LanAddressPicker.isPrivate('172.32.0.1'), isFalse);
    expect(LanAddressPicker.isPrivate('172.31.255.1'), isTrue);
  });

  test('an unknown adapter name with a private address is still offered', () {
    expect(
      pick({
        'Realtek USB GbE': ['192.168.8.100'],
      }),
      ['192.168.8.100'],
    );
  });

  test('nothing usable gives an empty list', () {
    expect(
      pick({
        'lo0': ['127.0.0.1'],
      }),
      isEmpty,
    );
  });
}
