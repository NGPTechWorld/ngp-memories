import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

import '/core/utils/helper/permission_guide.dart';

/// What the phone is, as far as the settings guide cares. A fake in tests.
abstract class DeviceProfileService {
  /// Which settings guide fits this phone. Never throws: a phone it cannot read gets the
  /// generic Android 13+ guide.
  Future<PermissionGuideFamily> guideFamily();
}

class ImpDeviceProfileService implements DeviceProfileService {
  ImpDeviceProfileService({DeviceInfoPlugin? plugin})
    : _plugin = plugin ?? DeviceInfoPlugin();

  final DeviceInfoPlugin _plugin;
  PermissionGuideFamily? _cached;

  @override
  Future<PermissionGuideFamily> guideFamily() async {
    final cached = _cached;
    if (cached != null) return cached;
    try {
      if (Platform.isIOS) return _cached = PermissionGuideFamily.ios;
      final info = await _plugin.androidInfo;
      return _cached = guideFamilyFor(
        isIOS: false,
        manufacturer: info.manufacturer,
        brand: info.brand,
        sdkInt: info.version.sdkInt,
      );
    } on Object catch (error) {
      debugPrint('DeviceProfileService: $error');
      return PermissionGuideFamily.android;
    }
  }
}
