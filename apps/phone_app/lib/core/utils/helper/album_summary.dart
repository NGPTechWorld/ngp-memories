import 'package:get/get.dart';

import '/core/services/settings/album_filter.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/string_manager.dart';

/// The one-line album choice summary, shown in settings and on the home screen.
String albumFilterSummary(AlbumFilter filter, String languageCode) {
  String count() => formatCount(filter.albums.length, languageCode);
  return switch (filter.mode) {
    _ when !filter.isActive => StringManager.albumsSummaryAll.tr,
    AlbumFilterMode.only => StringManager.albumsSummaryOnly.trParams({
      'count': count(),
    }),
    AlbumFilterMode.except => StringManager.albumsSummaryExcept.trParams({
      'count': count(),
    }),
    AlbumFilterMode.all => StringManager.albumsSummaryAll.tr,
  };
}
