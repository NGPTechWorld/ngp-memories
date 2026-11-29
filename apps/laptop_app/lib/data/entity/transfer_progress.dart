import 'package:memories_server/memories_server.dart';

/// Live transfer counters for one device since the app started, built from `server.events`.
class TransferProgress {
  const TransferProgress({
    required this.deviceId,
    this.chunks = 0,
    this.verified = 0,
    this.corrupt = 0,
    this.currentSha256,
    this.currentReceivedBytes = 0,
    this.currentSize = 0,
    this.lastEventAt,
  });

  /// How long after the last chunk or verify the device still counts as copying.
  static const Duration activeWindow = Duration(seconds: 30);

  final String deviceId;
  final int chunks;
  final int verified;
  final int corrupt;

  /// The file being received now; null between files.
  final String? currentSha256;
  final int currentReceivedBytes;
  final int currentSize;

  /// UTC.
  final DateTime? lastEventAt;

  bool isActiveAt(DateTime now) =>
      lastEventAt != null && now.difference(lastEventAt!) < activeWindow;

  /// 0..1 for the file in flight, or null when no file is in flight.
  double? get currentFraction => currentSha256 == null || currentSize <= 0
      ? null
      : (currentReceivedBytes / currentSize).clamp(0, 1).toDouble();

  /// Folds one server event in. Events for other devices and pairing / inventory events leave
  /// the counters alone (inventory only refreshes the timestamp so the card wakes up).
  TransferProgress apply(ServerEvent event, DateTime now) {
    if (event.deviceId != deviceId) return this;
    return switch (event.type) {
      ServerEventType.chunk => _copy(
        chunks: chunks + 1,
        currentSha256: event.sha256,
        currentReceivedBytes: event.receivedBytes ?? 0,
        currentSize: event.size ?? 0,
        lastEventAt: now,
      ),
      ServerEventType.verified => _copy(
        verified: verified + 1,
        clearCurrent: true,
        lastEventAt: now,
      ),
      ServerEventType.corrupt => _copy(
        corrupt: corrupt + 1,
        clearCurrent: true,
        lastEventAt: now,
      ),
      ServerEventType.paired ||
      ServerEventType.inventory ||
      ServerEventType.removed => this,
    };
  }

  TransferProgress _copy({
    int? chunks,
    int? verified,
    int? corrupt,
    String? currentSha256,
    int? currentReceivedBytes,
    int? currentSize,
    bool clearCurrent = false,
    DateTime? lastEventAt,
  }) => TransferProgress(
    deviceId: deviceId,
    chunks: chunks ?? this.chunks,
    verified: verified ?? this.verified,
    corrupt: corrupt ?? this.corrupt,
    currentSha256: clearCurrent ? null : currentSha256 ?? this.currentSha256,
    currentReceivedBytes: clearCurrent
        ? 0
        : currentReceivedBytes ?? this.currentReceivedBytes,
    currentSize: clearCurrent ? 0 : currentSize ?? this.currentSize,
    lastEventAt: lastEventAt ?? this.lastEventAt,
  );
}
