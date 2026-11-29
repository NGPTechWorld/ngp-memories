import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:phone_app/core/services/gallery/android_gallery_access.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';

void main() {
  // Same rule as photo_manager's getPermissionState for RequestType.common (images + videos).
  test('photos and videos both granted is full access', () {
    expect(
      combineGalleryAccess([
        PermissionStatus.granted,
        PermissionStatus.granted,
      ]),
      GalleryAccess.full,
    );
  });

  test('both denied is denied', () {
    expect(
      combineGalleryAccess([PermissionStatus.denied, PermissionStatus.denied]),
      GalleryAccess.denied,
    );
    expect(
      combineGalleryAccess([
        PermissionStatus.permanentlyDenied,
        PermissionStatus.restricted,
      ]),
      GalleryAccess.denied,
    );
  });

  test('selected photos only is limited', () {
    expect(
      combineGalleryAccess([
        PermissionStatus.limited,
        PermissionStatus.limited,
      ]),
      GalleryAccess.limited,
    );
  });

  test('one kind granted and the other not is limited, never full', () {
    expect(
      combineGalleryAccess([PermissionStatus.granted, PermissionStatus.denied]),
      GalleryAccess.limited,
    );
    expect(
      combineGalleryAccess([
        PermissionStatus.granted,
        PermissionStatus.limited,
      ]),
      GalleryAccess.limited,
    );
  });

  test('a single storage permission (Android 12 and older)', () {
    expect(
      combineGalleryAccess([PermissionStatus.granted]),
      GalleryAccess.full,
    );
    expect(
      combineGalleryAccess([PermissionStatus.denied]),
      GalleryAccess.denied,
    );
  });
}
