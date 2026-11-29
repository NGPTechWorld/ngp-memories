import 'package:get/get.dart';

import '/core/services/gallery/gallery_service.dart';
import '/core/utils/helper/date_helper.dart';
import '/core/utils/helper/format_helper.dart';
import '/core/utils/string_manager.dart';
import '/data/entity/backup_status_entity.dart';
import '/data/enums/attempt_result.dart';
import '/data/repos/backup_repository.dart';
import '/features/widgets/status_chip.dart';

/// Everything the coverage card shows, already worded (brand guide «الشاشة الرئيسية», spec §2).
class CoverageCardModel {
  const CoverageCardModel({
    required this.headline,
    required this.headlineTone,
    required this.showCheck,
    required this.remainingPhotos,
    required this.remainingVideos,
    required this.statusText,
    required this.statusTone,
    this.laptopLine,
    this.statusLabel,
    this.notes = const [],
    this.showAllowAccess = false,
  });

  final String headline;
  final CardTone headlineTone;

  /// The check mark is reserved for verified coverage of the whole library, checked since the
  /// last change, with every file readable.
  final bool showCheck;
  final String? laptopLine;

  /// Null when nothing is left (or nothing is known yet).
  final int? remainingPhotos;
  final int? remainingVideos;
  final String? statusLabel;
  final String statusText;
  final CardTone statusTone;

  /// Why the coverage is not complete: limited or denied access, unchecked changes, unreadable
  /// files; and whether it follows the user's album choice.
  final List<String> notes;

  /// The app does not see every photo: offer Settings.
  final bool showAllowAccess;
}

/// [coverage] is ignored unless it belongs to the current pairing ([deviceId], [certSha256]).
/// [changedSinceSnapshot] counts assets created or modified after the snapshot's scan.
CoverageCardModel buildCoverageCard({
  required CoverageSnapshotEntity? coverage,
  required GalleryAccess access,
  required int changedSinceSnapshot,
  required String? deviceId,
  required String? certSha256,
  required String? laptopName,
  required BackupProgress? progress,
  required LastAttemptEntity? lastAttempt,
  required String languageCode,
  required DateTime now,
}) {
  final snapshot =
      coverage != null &&
          deviceId != null &&
          certSha256 != null &&
          coverage.belongsTo(deviceId, certSha256)
      ? coverage
      : null;
  final limited =
      access != GalleryAccess.full || (snapshot?.limitedAccess ?? false);
  final unreadable = snapshot?.unreadable ?? 0;
  final changed = snapshot == null ? 0 : changedSinceSnapshot;
  // A snapshot that cannot speak for the whole library right now.
  final incomplete = limited || unreadable > 0 || changed > 0;

  String day(DateTime value) => formatDay(
    value,
    languageCode,
    now: now,
    today: StringManager.dayToday.tr,
    yesterday: StringManager.dayYesterday.tr,
  );

  final String headline;
  final CardTone tone;
  var check = false;
  switch (snapshot?.kind) {
    case CoverageKind.allSafe when !incomplete:
      headline = StringManager.coverageAllSafe.tr;
      tone = CardTone.verified;
      check = true;
    case CoverageKind.allSafe:
      headline = limited && unreadable == 0 && changed == 0
          ? StringManager.coverageLimitedVisibleSafe.tr
          : StringManager.coverageCheckedSafe.tr;
      tone = CardTone.pending;
    case CoverageKind.coveredThrough:
      headline = StringManager.coverageThrough.trParams({
        'day': day(snapshot!.day!),
      });
      // An older photo may be invisible, unreadable or new since: no check mark.
      tone = incomplete ? CardTone.pending : CardTone.verified;
      check = !incomplete;
    case CoverageKind.noVerified || null:
      headline = StringManager.coverageNone.tr;
      tone = CardTone.pending;
  }

  final photos = snapshot == null || snapshot.remainingPhotos == 0
      ? null
      : snapshot.remainingPhotos;
  final videos = snapshot == null || snapshot.remainingVideos == 0
      ? null
      : snapshot.remainingVideos;

  final notes = <String>[
    if (access == GalleryAccess.denied)
      StringManager.errorGalleryDenied.tr
    else if (limited)
      StringManager.limitedAccessNote.tr,
    // The counts cover the chosen albums only; the user decided that, so it is a note, not a gap.
    if (snapshot?.albumFilterActive ?? false) StringManager.albumFilterNote.tr,
    if (changed > 0)
      StringManager.changedNotChecked.trParams({
        'count': formatCount(changed, languageCode),
      }),
    if (unreadable > 0)
      StringManager.unreadableNote.trParams({
        'count': formatCount(unreadable, languageCode),
      }),
  ];

  final (label, text, statusTone) = _status(
    progress,
    lastAttempt,
    (utc) => formatMoment(
      utc,
      languageCode,
      now: now,
      today: StringManager.dayToday.tr,
      yesterday: StringManager.dayYesterday.tr,
    ),
    languageCode,
  );

  return CoverageCardModel(
    headline: headline,
    headlineTone: tone,
    showCheck: check,
    laptopLine: laptopName == null
        ? null
        : StringManager.onLaptop.trParams({'name': laptopName}),
    remainingPhotos: photos,
    remainingVideos: videos,
    statusLabel: label,
    statusText: text,
    statusTone: statusTone,
    notes: notes,
    showAllowAccess: access != GalleryAccess.full,
  );
}

(String?, String, CardTone) _status(
  BackupProgress? progress,
  LastAttemptEntity? last,
  String Function(DateTime) when,
  String languageCode,
) {
  if (progress != null) {
    return switch (progress.stage) {
      BackupStage.scanning => (
        null,
        StringManager.statusScanning.tr,
        CardTone.copying,
      ),
      BackupStage.connecting => (
        null,
        StringManager.statusConnecting.tr,
        CardTone.copying,
      ),
      BackupStage.waitingForLaptop => (
        StringManager.statusCopying.tr,
        StringManager.statusWaiting.tr,
        CardTone.pending,
      ),
      BackupStage.uploading => (
        StringManager.statusCopying.tr,
        progress.resumedAfterCut
            ? StringManager.statusResumed.tr
            : StringManager.statusVerifiedOf.trParams({
                'done': formatCount(progress.filesDone, languageCode),
                'total': formatCount(progress.filesTotal, languageCode),
              }),
        CardTone.copying,
      ),
    };
  }
  if (last == null) {
    return (null, StringManager.lastAttemptNever.tr, CardTone.pending);
  }
  final at = {'when': when(last.at)};
  return switch (last.result) {
    AttemptResult.completed => (
      null,
      StringManager.lastBackupAt.trParams(at),
      CardTone.verified,
    ),
    AttemptResult.laptopNotFound => (
      null,
      StringManager.lastAttemptNotFound.trParams(at),
      CardTone.pending,
    ),
    AttemptResult.laptopDiskFull => (
      null,
      StringManager.lastAttemptDiskFull.trParams(at),
      CardTone.failed,
    ),
    AttemptResult.needsPairing => (
      null,
      StringManager.lastAttemptNeedsPairing.trParams(at),
      CardTone.failed,
    ),
    AttemptResult.interrupted => (
      null,
      StringManager.lastAttemptInterrupted.trParams(at),
      CardTone.pending,
    ),
    AttemptResult.cancelled => (
      null,
      StringManager.lastAttemptFailed.trParams(at),
      CardTone.pending,
    ),
    AttemptResult.galleryDenied || AttemptResult.failed => (
      null,
      StringManager.lastAttemptFailed.trParams(at),
      CardTone.failed,
    ),
  };
}
