import '../model/media_item.dart';
import '../model/media_type.dart';

/// The answer to "up to which day could I restore my photos today?".
sealed class Coverage {
  const Coverage({
    required this.remainingPhotos,
    required this.remainingVideos,
  });

  final int remainingPhotos;
  final int remainingVideos;

  int get remainingTotal => remainingPhotos + remainingVideos;
}

final class AllSafe extends Coverage {
  const AllSafe() : super(remainingPhotos: 0, remainingVideos: 0);
}

/// Every item taken on or before [day] (a local calendar day) is verified.
final class CoveredThrough extends Coverage {
  const CoveredThrough({
    required this.day,
    required super.remainingPhotos,
    required super.remainingVideos,
  });

  final DateTime day;
}

final class NoVerifiedBackup extends Coverage {
  const NoVerifiedBackup({
    required super.remainingPhotos,
    required super.remainingVideos,
  });
}

class CoverageCalculator {
  const CoverageCalculator({this.toLocal});

  /// Converts a UTC instant to local time. Defaults to [DateTime.toLocal].
  final DateTime Function(DateTime utc)? toLocal;

  Coverage compute({
    required List<MediaItem> items,
    required Set<String> verifiedSha256,
  }) {
    final unverified = items
        .where((item) => !verifiedSha256.contains(item.sha256))
        .toList();
    if (unverified.isEmpty) return const AllSafe();

    final remainingPhotos = unverified
        .where((item) => item.type == MediaType.photo)
        .length;
    final remainingVideos = unverified.length - remainingPhotos;
    final hasAnyVerified = unverified.length < items.length;

    final earliestUnverified = unverified
        .map((item) => _localDay(item.takenAt))
        .reduce(_min);
    final earliestItem = items
        .map((item) => _localDay(item.takenAt))
        .reduce(_min);
    final covered = DateTime(
      earliestUnverified.year,
      earliestUnverified.month,
      earliestUnverified.day - 1,
    );

    if (!hasAnyVerified || covered.isBefore(earliestItem)) {
      return NoVerifiedBackup(
        remainingPhotos: remainingPhotos,
        remainingVideos: remainingVideos,
      );
    }
    return CoveredThrough(
      day: covered,
      remainingPhotos: remainingPhotos,
      remainingVideos: remainingVideos,
    );
  }

  DateTime _localDay(DateTime utc) {
    final local = (toLocal ?? (DateTime value) => value.toLocal())(utc);
    return DateTime(local.year, local.month, local.day);
  }

  static DateTime _min(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
}
