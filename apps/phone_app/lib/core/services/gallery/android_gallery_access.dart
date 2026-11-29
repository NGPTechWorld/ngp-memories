import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '/core/services/gallery/gallery_service.dart';

/// Reads photo access on Android without an Activity.
///
/// photo_manager's `getPermissionState` needs the app's Activity: in a background run (no
/// Activity) it throws a NullPointerException and the whole backup fails. permission_handler
/// checks with the application context, which exists in the background too.
class AndroidGalleryAccess {
  const AndroidGalleryAccess();

  /// Android 13 (API 33) split storage into photos and videos.
  static const int _splitMediaSdk = 33;

  Future<GalleryAccess> read() async {
    final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
    final statuses = sdk >= _splitMediaSdk
        ? [await Permission.photos.status, await Permission.videos.status]
        : [await Permission.storage.status];
    return combineGalleryAccess(statuses);
  }
}

/// The same rule as photo_manager for photos + videos: every kind granted is full, none granted
/// is denied, anything in between (selected photos only, one kind missing) is limited.
GalleryAccess combineGalleryAccess(List<PermissionStatus> statuses) {
  final kinds = statuses.map(_kindOf).toSet();
  if (kinds.length == 1) return kinds.single;
  return GalleryAccess.limited;
}

GalleryAccess _kindOf(PermissionStatus status) => switch (status) {
  PermissionStatus.granted => GalleryAccess.full,
  PermissionStatus.limited => GalleryAccess.limited,
  _ => GalleryAccess.denied,
};
