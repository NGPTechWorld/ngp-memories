import 'package:flutter_test/flutter_test.dart';
import 'package:phone_app/core/utils/helper/permission_guide.dart';
import 'package:phone_app/core/utils/string_manager.dart';

void main() {
  PermissionGuideFamily android(
    String maker, {
    String brand = '',
    int sdk = 35,
  }) => guideFamilyFor(
    isIOS: false,
    manufacturer: maker,
    brand: brand,
    sdkInt: sdk,
  );

  test('brands pick their own settings names on Android 13+', () {
    expect(android('Xiaomi'), PermissionGuideFamily.xiaomi);
    expect(android('Xiaomi', brand: 'POCO'), PermissionGuideFamily.xiaomi);
    expect(android('', brand: 'Redmi'), PermissionGuideFamily.xiaomi);
    expect(android('samsung'), PermissionGuideFamily.samsung);
    expect(android('HUAWEI'), PermissionGuideFamily.huawei);
    expect(android('HONOR'), PermissionGuideFamily.huawei);
    expect(android('OPPO'), PermissionGuideFamily.oppo);
    expect(android('realme'), PermissionGuideFamily.oppo);
    expect(android('OnePlus'), PermissionGuideFamily.oppo);
    expect(android('Google'), PermissionGuideFamily.android);
    expect(android('motorola'), PermissionGuideFamily.android);
  });

  test('Android 12 and older always gets the Files and media guide', () {
    expect(android('Xiaomi', sdk: 32), PermissionGuideFamily.androidLegacy);
    expect(android('samsung', sdk: 29), PermissionGuideFamily.androidLegacy);
  });

  test('iOS ignores the brand', () {
    expect(
      guideFamilyFor(isIOS: true, manufacturer: 'Apple'),
      PermissionGuideFamily.ios,
    );
  });

  test('every guide starts in Settings and ends on allowing all', () {
    for (final family in PermissionGuideFamily.values) {
      final steps = permissionGuideSteps(family);
      expect(steps.first, StringManager.guideOpenSettings, reason: '$family');
      expect(steps.length, greaterThanOrEqualTo(3), reason: '$family');
    }
    expect(
      permissionGuideSteps(PermissionGuideFamily.xiaomi).last,
      StringManager.guideMediaAllowAll,
    );
    expect(
      permissionGuideSteps(PermissionGuideFamily.samsung),
      contains(StringManager.guidePermissions),
    );
    expect(
      permissionGuideSteps(PermissionGuideFamily.huawei).last,
      StringManager.guideHuaweiMedia,
    );
    expect(
      permissionGuideSteps(PermissionGuideFamily.androidLegacy).last,
      StringManager.guideLegacyMedia,
    );
    expect(
      permissionGuideSteps(PermissionGuideFamily.ios).last,
      StringManager.guideIosPhotos,
    );
  });
}
