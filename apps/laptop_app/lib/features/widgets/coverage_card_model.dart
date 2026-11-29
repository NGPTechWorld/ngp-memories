import 'package:get/get.dart';
import 'package:memories_core/memories_core.dart';

import 'package:laptop_app/core/utils/formatters.dart';
import 'package:laptop_app/core/utils/string_manager.dart';
import 'package:laptop_app/data/entity/device_summary.dart';
import 'package:laptop_app/data/entity/transfer_progress.dart';
import 'package:laptop_app/features/widgets/status_chip.dart';

/// What one device's coverage card says, decided from the coverage and live progress (brand
/// guide "الشاشة الرئيسية", spec §2). Pure, so the rules are unit-tested without widgets.
class CoverageCardModel {
  CoverageCardModel._({
    required this.headline,
    required this.isVerifiedHeadline,
    required this.deviceLine,
    required this.remainingPhotos,
    required this.remainingVideos,
    required this.chip,
    required this.batchLine,
    required this.corruptLine,
    required this.currentFraction,
    required this.permissionNote,
    required this.progressTimeLine,
    required this.inventoryLine,
  });

  factory CoverageCardModel.from({
    required DeviceSummary device,
    required TransferProgress? progress,
    required DateTime nowUtc,
    required int batchTotal,
  }) {
    final coverage = device.coverage;
    final active = progress?.isActiveAt(nowUtc) ?? false;
    final corrupt = progress?.corrupt ?? 0;
    final verified = progress?.verified ?? 0;

    final String headline;
    final bool isVerifiedHeadline;
    final nothingShared = device.hasInventory && device.itemCount == 0;
    if (!device.hasInventory) {
      headline = StringManager.coverageWaitingInventory.tr;
      isVerifiedHeadline = false;
    } else if (nothingShared) {
      // An empty list computes as AllSafe; there is nothing to be safe about.
      headline = StringManager.coverageNothingShared.tr;
      isVerifiedHeadline = false;
    } else {
      switch (coverage) {
        case AllSafe():
          // "All your photos" only when the phone said it shares all of them (spec §2).
          headline = device.permissionLimited == false
              ? StringManager.coverageAllSafe.tr
              : StringManager.coverageAllShared.tr;
          isVerifiedHeadline = true;
        case CoveredThrough(:final day):
          headline = StringManager.coverageThrough.trParams({
            'day': Formatters.coverageDay(day, nowUtc.toLocal()),
          });
          isVerifiedHeadline = true;
        case NoVerifiedBackup():
          headline = StringManager.coverageNone.tr;
          isVerifiedHeadline = false;
      }
    }

    final StatusKind? chip;
    if (active && corrupt > 0) {
      chip = StatusKind.error;
    } else if (active) {
      chip = StatusKind.copying;
    } else if (!device.hasInventory || nothingShared) {
      chip = null;
    } else if (coverage is AllSafe) {
      chip = StatusKind.verified;
    } else {
      chip = StatusKind.pending;
    }

    return CoverageCardModel._(
      headline: headline,
      isVerifiedHeadline: isVerifiedHeadline,
      deviceLine: StringManager.coverageFrom.trParams({
        'device': device.deviceName,
      }),
      remainingPhotos: coverage.remainingPhotos,
      remainingVideos: coverage.remainingVideos,
      chip: chip,
      batchLine: verified > 0 || active
          ? StringManager.progressBatch.trParams({
              'verified': Formatters.count(verified),
              'total': Formatters.count(batchTotal),
            })
          : null,
      corruptLine: corrupt > 0
          ? StringManager.progressCorrupt.trParams({
              'count': Formatters.count(corrupt),
            })
          : null,
      currentFraction: active ? progress?.currentFraction : null,
      permissionNote: device.permissionLimited == true
          ? StringManager.coveragePermissionLimited.tr
          : null,
      progressTimeLine: progress?.lastEventAt == null
          ? null
          : StringManager.progressLastEvent.trParams({
              'time': Formatters.moment(progress!.lastEventAt!, nowUtc),
            }),
      inventoryLine: device.lastInventoryAt == null
          ? null
          : StringManager.lastInventory.trParams({
              'time': Formatters.moment(device.lastInventoryAt!, nowUtc),
            }),
    );
  }

  /// The biggest text: the last day that can be restored in full.
  final String headline;

  /// Only a verified answer gets the check mark.
  final bool isVerifiedHeadline;
  final String deviceLine;
  final int remainingPhotos;
  final int remainingVideos;
  final StatusKind? chip;

  /// «تمّ التحقّق من ٨ من أصل ٢٥ بهالدفعة»; null when nothing moved this session.
  final String? batchLine;
  final String? corruptLine;

  /// The file in flight, 0..1.
  final double? currentFraction;

  /// Shown when the phone only shares some photos: the answer covers only those.
  final String? permissionNote;

  /// When the last chunk or verify arrived, on the 12-hour clock; null before any.
  final String? progressTimeLine;

  /// When the phone last sent its photo list; null when it never did.
  final String? inventoryLine;
}
