import 'package:memories_core/memories_core.dart';

/// One paired phone with what the laptop knows about it.
class DeviceSummary {
  const DeviceSummary({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.coverage,
    required this.itemCount,
    this.lastSeenAt,
    this.lastInventoryAt,
    this.permissionLimited,
  });

  final String deviceId;
  final String deviceName;
  final String platform;

  /// From the phone's last inventory: only covers what the phone listed.
  final Coverage coverage;

  /// Items in the phone's last inventory.
  final int itemCount;

  /// UTC; null when the device never made an authenticated request since it paired.
  final DateTime? lastSeenAt;

  /// UTC; null when the phone never sent its list.
  final DateTime? lastInventoryAt;

  /// True: the phone only shares some photos. False: full access. Null: the phone did not say
  /// (older phone app). Only false allows the brand's "all your photos" sentence.
  final bool? permissionLimited;

  /// The phone sent a list (possibly empty). Indexes written before `last_inventory_at` existed
  /// only have the items to go by.
  bool get hasInventory => lastInventoryAt != null || itemCount > 0;
}
