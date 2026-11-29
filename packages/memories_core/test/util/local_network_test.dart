import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:test/test.dart';

void main() {
  bool local(String address) => isLocalNetworkAddress(InternetAddress(address));

  test('loopback is local', () {
    expect(local('127.0.0.1'), isTrue);
    expect(local('127.255.255.254'), isTrue);
    expect(local('::1'), isTrue);
  });

  test('private IPv4 ranges are local, their neighbours are not', () {
    expect(local('10.0.0.1'), isTrue);
    expect(local('10.255.255.255'), isTrue);
    expect(local('11.0.0.1'), isFalse);
    expect(local('9.255.255.255'), isFalse);

    expect(local('172.16.0.0'), isTrue);
    expect(local('172.31.255.255'), isTrue);
    expect(local('172.15.255.255'), isFalse);
    expect(local('172.32.0.0'), isFalse);

    expect(local('192.168.0.1'), isTrue);
    expect(local('192.168.255.255'), isTrue);
    expect(local('192.167.255.255'), isFalse);
    expect(local('192.169.0.0'), isFalse);
  });

  test('link-local and carrier-grade NAT (some hotspots) are local', () {
    expect(local('169.254.1.1'), isTrue);
    expect(local('169.255.0.1'), isFalse);
    expect(local('100.64.0.1'), isTrue);
    expect(local('100.127.255.255'), isTrue);
    expect(local('100.63.255.255'), isFalse);
    expect(local('100.128.0.0'), isFalse);
  });

  test('public IPv4 is not local', () {
    expect(local('8.8.8.8'), isFalse);
    expect(local('1.1.1.1'), isFalse);
    expect(local('0.0.0.0'), isFalse);
    expect(local('255.255.255.255'), isFalse);
  });

  test('IPv6 link-local and unique-local are local, global is not', () {
    expect(local('fe80::1'), isTrue);
    expect(local('febf::1'), isTrue);
    expect(local('fec0::1'), isFalse);
    expect(local('fc00::1'), isTrue);
    expect(local('fd12:3456::1'), isTrue);
    expect(local('2001:db8::1'), isFalse);
    expect(local('2a00:1450:4001::1'), isFalse);
  });

  test('an IPv4-mapped IPv6 address follows the IPv4 rule', () {
    expect(local('::ffff:192.168.1.5'), isTrue);
    expect(local('::ffff:8.8.8.8'), isFalse);
  });

  group('isLocalNetworkHost (no lookup)', () {
    test('local IP literals, localhost and .local names pass', () {
      expect(isLocalNetworkHost('192.168.1.20'), isTrue);
      expect(isLocalNetworkHost('[fe80::1]'), isTrue);
      expect(isLocalNetworkHost('localhost'), isTrue);
      expect(isLocalNetworkHost('MO-LAPTOP.local'), isTrue);
    });

    test('public IPs and internet names are refused', () {
      expect(isLocalNetworkHost('8.8.8.8'), isFalse);
      expect(isLocalNetworkHost('example.com'), isFalse);
      expect(isLocalNetworkHost('evil.local.example.com'), isFalse);
      expect(isLocalNetworkHost(''), isFalse);
    });
  });
}
