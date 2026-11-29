/// An IPv4 address a phone on the same network could reach the laptop at.
class LanAddress {
  const LanAddress({required this.interfaceName, required this.address});

  final String interfaceName;
  final String address;

  @override
  bool operator ==(Object other) =>
      other is LanAddress &&
      other.interfaceName == interfaceName &&
      other.address == address;

  @override
  int get hashCode => Object.hash(interfaceName, address);

  @override
  String toString() => '$address ($interfaceName)';
}
