import 'dart:io';

// NGP Memories only ever talks to your own computer on your own network. These checks make that
// a rule of the code, not just a promise: a phone never connects to, and a laptop never answers,
// an address outside the local network.

/// True for addresses that cannot be reached from the internet: loopback, private IPv4
/// (10/8, 172.16/12, 192.168/16), link-local (169.254/16, fe80::/10), carrier-grade NAT
/// (100.64/10, used by some phone hotspots) and IPv6 unique-local (fc00::/7).
bool isLocalNetworkAddress(InternetAddress address) {
  final bytes = address.rawAddress;
  if (address.type == InternetAddressType.IPv4) return _isLocalIPv4(bytes);
  if (address.type != InternetAddressType.IPv6 || bytes.length != 16) {
    return false;
  }
  // ::1
  if (bytes.sublist(0, 15).every((b) => b == 0) && bytes[15] == 1) return true;
  // ::ffff:a.b.c.d follows the IPv4 rule.
  if (bytes.sublist(0, 10).every((b) => b == 0) &&
      bytes[10] == 0xff &&
      bytes[11] == 0xff) {
    return _isLocalIPv4(bytes.sublist(12));
  }
  // fe80::/10
  if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) return true;
  // fc00::/7
  return (bytes[0] & 0xfe) == 0xfc;
}

bool _isLocalIPv4(List<int> b) {
  if (b.length != 4) return false;
  return b[0] == 127 ||
      b[0] == 10 ||
      (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
      (b[0] == 192 && b[1] == 168) ||
      (b[0] == 169 && b[1] == 254) ||
      (b[0] == 100 && b[1] >= 64 && b[1] <= 127);
}

/// A host as written in a URL or a pairing code, checked without a DNS lookup: a local IP
/// literal, `localhost`, or a multicast-DNS name ending in `.local`. Anything else is refused.
bool isLocalNetworkHost(String host) {
  final bare = host.startsWith('[') && host.endsWith(']')
      ? host.substring(1, host.length - 1)
      : host;
  if (bare.isEmpty) return false;
  final literal = InternetAddress.tryParse(bare);
  if (literal != null) return isLocalNetworkAddress(literal);
  final name = bare.toLowerCase();
  return name == 'localhost' || name.endsWith('.local');
}
