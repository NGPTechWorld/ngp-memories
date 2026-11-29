import 'package:flutter_test/flutter_test.dart';
import 'package:phone_app/core/services/gallery/gallery_service.dart';

void main() {
  final takenAt = DateTime.utc(2026, 3, 7, 9, 5, 2);

  test('keeps the gallery name when there is one', () {
    expect(
      galleryFilename(
        title: 'IMG_1234.JPG',
        kind: GalleryMediaKind.photo,
        takenAt: takenAt,
      ),
      'IMG_1234.JPG',
    );
  });

  // Some galleries (older Huawei phones) report no display name. The laptop refuses an
  // inventory with an empty name, so one such file used to fail the whole backup.
  for (final title in [null, '', '   ']) {
    test('names a photo with no name «$title» from its date and type', () {
      expect(
        galleryFilename(
          title: title,
          kind: GalleryMediaKind.photo,
          takenAt: takenAt,
          mimeType: 'image/png',
        ),
        'IMG_20260307_090502.png',
      );
    });
  }

  test('a video with no name and no known type gets .mp4', () {
    expect(
      galleryFilename(
        title: '',
        kind: GalleryMediaKind.video,
        takenAt: takenAt,
        mimeType: 'video/unknown',
      ),
      'VID_20260307_090502.mp4',
    );
  });

  test('a photo with no name and no type gets .jpg', () {
    expect(
      galleryFilename(
        title: '',
        kind: GalleryMediaKind.photo,
        takenAt: takenAt,
      ),
      'IMG_20260307_090502.jpg',
    );
  });
}
