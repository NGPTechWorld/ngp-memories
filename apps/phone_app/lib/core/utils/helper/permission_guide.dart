import '/core/utils/string_manager.dart';

/// Phones whose settings name the photo permission differently.
enum PermissionGuideFamily {
  ios,
  xiaomi,
  samsung,
  huawei,
  oppo,

  /// Any other Android 13+ phone (stock-like settings).
  android,

  /// Android 12 and older: one "Files and media" / "Storage" permission.
  androidLegacy,
}

/// Android 13 (API 33) split storage into "Photos and videos".
const int _splitMediaSdk = 33;

const _xiaomiNames = {'xiaomi', 'redmi', 'poco'};
const _huaweiNames = {'huawei', 'honor'};
const _oppoNames = {'oppo', 'realme', 'oneplus'};

/// Picks the guide for this phone from what the OS reports. On Android 12 and older every brand
/// shows the same "Files and media" permission, so the brand only matters from Android 13 on.
PermissionGuideFamily guideFamilyFor({
  required bool isIOS,
  String manufacturer = '',
  String brand = '',
  int sdkInt = 0,
}) {
  if (isIOS) return PermissionGuideFamily.ios;
  if (sdkInt < _splitMediaSdk) return PermissionGuideFamily.androidLegacy;
  final names = {manufacturer.trim().toLowerCase(), brand.trim().toLowerCase()};
  bool any(Set<String> brands) => names.any(brands.contains);
  if (any(_xiaomiNames)) return PermissionGuideFamily.xiaomi;
  if (names.contains('samsung')) return PermissionGuideFamily.samsung;
  if (any(_huaweiNames)) return PermissionGuideFamily.huawei;
  if (any(_oppoNames)) return PermissionGuideFamily.oppo;
  return PermissionGuideFamily.android;
}

/// The numbered steps (translation keys) that lead to "allow all photos and videos".
List<String> permissionGuideSteps(PermissionGuideFamily family) =>
    switch (family) {
      PermissionGuideFamily.ios => const [
        StringManager.guideOpenSettings,
        StringManager.guideIosFindApp,
        StringManager.guideIosPhotos,
      ],
      PermissionGuideFamily.xiaomi || PermissionGuideFamily.oppo => const [
        StringManager.guideOpenSettings,
        StringManager.guideAppsManage,
        StringManager.guideFindApp,
        StringManager.guideAppPermissions,
        StringManager.guideMediaAllowAll,
      ],
      PermissionGuideFamily.huawei => const [
        StringManager.guideOpenSettings,
        StringManager.guideAppsTwice,
        StringManager.guideFindApp,
        StringManager.guidePermissions,
        StringManager.guideHuaweiMedia,
      ],
      PermissionGuideFamily.samsung || PermissionGuideFamily.android => const [
        StringManager.guideOpenSettings,
        StringManager.guideApps,
        StringManager.guideFindApp,
        StringManager.guidePermissions,
        StringManager.guideMediaAllowAll,
      ],
      PermissionGuideFamily.androidLegacy => const [
        StringManager.guideOpenSettings,
        StringManager.guideApps,
        StringManager.guideFindApp,
        StringManager.guidePermissions,
        StringManager.guideLegacyMedia,
      ],
    };
