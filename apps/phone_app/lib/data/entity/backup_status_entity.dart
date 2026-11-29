import 'package:memories_core/memories_core.dart';

import '/data/enums/attempt_result.dart';
import '/data/enums/run_kind.dart';

class LastAttemptEntity {
  const LastAttemptEntity({required this.at, required this.result});

  factory LastAttemptEntity.fromMap(Map<String, Object?> map) =>
      LastAttemptEntity(
        at: DateTime.parse(map['at']! as String).toUtc(),
        result: AttemptResult.fromName(map['result']),
      );

  /// UTC.
  final DateTime at;
  final AttemptResult result;

  Map<String, Object?> toMap() => {
    'at': at.toUtc().toIso8601String(),
    'result': result.name,
  };
}

enum CoverageKind { allSafe, coveredThrough, noVerified }

/// The last coverage the phone computed, kept so the home screen can answer before it reaches
/// the laptop again.
class CoverageSnapshotEntity {
  const CoverageSnapshotEntity({
    required this.kind,
    required this.remainingPhotos,
    required this.remainingVideos,
    required this.limitedAccess,
    required this.computedAt,
    this.day,
    this.deviceId,
    this.certSha256,
    this.unreadablePhotos = 0,
    this.unreadableVideos = 0,
    this.albumFilterActive = false,
  });

  factory CoverageSnapshotEntity.fromCoverage(
    Coverage coverage, {
    required bool limitedAccess,
    required DateTime computedAt,
    required String deviceId,
    required String certSha256,
    int unreadablePhotos = 0,
    int unreadableVideos = 0,
    bool albumFilterActive = false,
  }) => CoverageSnapshotEntity(
    albumFilterActive: albumFilterActive,
    deviceId: deviceId,
    certSha256: certSha256,
    unreadablePhotos: unreadablePhotos,
    unreadableVideos: unreadableVideos,
    kind: switch (coverage) {
      AllSafe() => CoverageKind.allSafe,
      CoveredThrough() => CoverageKind.coveredThrough,
      NoVerifiedBackup() => CoverageKind.noVerified,
    },
    day: coverage is CoveredThrough ? coverage.day : null,
    remainingPhotos: coverage.remainingPhotos,
    remainingVideos: coverage.remainingVideos,
    limitedAccess: limitedAccess,
    computedAt: computedAt.toUtc(),
  );

  factory CoverageSnapshotEntity.fromMap(Map<String, Object?> map) {
    final day = map['day'] as String?;
    return CoverageSnapshotEntity(
      kind: CoverageKind.values.firstWhere(
        (kind) => kind.name == map['kind'],
        orElse: () => CoverageKind.noVerified,
      ),
      day: day == null ? null : _parseDay(day),
      remainingPhotos: map['remaining_photos'] as int? ?? 0,
      remainingVideos: map['remaining_videos'] as int? ?? 0,
      limitedAccess: map['limited_access'] as bool? ?? false,
      deviceId: map['device_id'] as String?,
      certSha256: map['cert_sha256'] as String?,
      unreadablePhotos: map['unreadable_photos'] as int? ?? 0,
      unreadableVideos: map['unreadable_videos'] as int? ?? 0,
      albumFilterActive: map['album_filter_active'] as bool? ?? false,
      computedAt: DateTime.parse(map['computed_at']! as String).toUtc(),
    );
  }

  final CoverageKind kind;

  /// A local calendar day (year, month, day only), set for [CoverageKind.coveredThrough].
  final DateTime? day;
  final int remainingPhotos;
  final int remainingVideos;

  /// The gallery only showed part of the library: never "all safe".
  final bool limitedAccess;

  /// When the scan behind this snapshot started: anything created or modified later is unchecked.
  final DateTime computedAt;

  /// Which pairing it belongs to. A snapshot for another device or laptop is not shown.
  final String? deviceId;
  final String? certSha256;

  /// Assets the gallery listed but the app could not read: never counted as safe.
  final int unreadablePhotos;
  final int unreadableVideos;

  int get unreadable => unreadablePhotos + unreadableVideos;

  /// The scan followed the user's album choice: the counts cover the chosen albums only.
  final bool albumFilterActive;

  bool belongsTo(String deviceId, String certSha256) =>
      this.deviceId == deviceId && this.certSha256 == certSha256;

  Map<String, Object?> toMap() => {
    'kind': kind.name,
    if (day != null)
      'day':
          '${day!.year.toString().padLeft(4, '0')}-'
          '${day!.month.toString().padLeft(2, '0')}-'
          '${day!.day.toString().padLeft(2, '0')}',
    'remaining_photos': remainingPhotos,
    'remaining_videos': remainingVideos,
    'limited_access': limitedAccess,
    'device_id': deviceId,
    'cert_sha256': certSha256,
    'unreadable_photos': unreadablePhotos,
    'unreadable_videos': unreadableVideos,
    'album_filter_active': albumFilterActive,
    'computed_at': computedAt.toUtc().toIso8601String(),
  };

  /// A calendar day, not an instant: parsed as local midnight of that date.
  static DateTime _parseDay(String text) {
    final parts = text.split('-').map(int.parse).toList();
    return DateTime(parts[0], parts[1], parts[2]);
  }
}

/// A run that holds the lock right now (another isolate: a background task, or a screen).
class HeldRunEntity {
  const HeldRunEntity({
    required this.kind,
    this.filesDone = 0,
    this.filesTotal = 0,
  });

  /// Null for a lock written before kinds were saved.
  final RunKind? kind;
  final int filesDone;
  final int filesTotal;
}

/// A backup that was cut off (the app was closed or killed) and has not been continued yet.
class InterruptedRunEntity {
  const InterruptedRunEntity({
    required this.kind,
    required this.at,
    this.filesDone = 0,
    this.filesTotal = 0,
  });

  factory InterruptedRunEntity.fromMap(Map<String, Object?> map) =>
      InterruptedRunEntity(
        kind: RunKind.fromName(map['kind']) ?? RunKind.manualBackup,
        at: DateTime.parse(map['at']! as String).toUtc(),
        filesDone: map['files_done'] as int? ?? 0,
        filesTotal: map['files_total'] as int? ?? 0,
      );

  final RunKind kind;

  /// UTC: the last heartbeat of the run that was cut off.
  final DateTime at;
  final int filesDone;
  final int filesTotal;

  Map<String, Object?> toMap() => {
    'kind': kind.name,
    'at': at.toUtc().toIso8601String(),
    'files_done': filesDone,
    'files_total': filesTotal,
  };
}

class BackupStatusEntity {
  const BackupStatusEntity({
    this.lastAttempt,
    this.lastSuccessAt,
    this.coverage,
    this.interruptedRun,
  });

  final LastAttemptEntity? lastAttempt;

  /// Shown on home with «كمّل» / «بعدين» until a backup starts or the user dismisses it.
  final InterruptedRunEntity? interruptedRun;

  /// UTC time of the last attempt that completed.
  final DateTime? lastSuccessAt;
  final CoverageSnapshotEntity? coverage;
}
