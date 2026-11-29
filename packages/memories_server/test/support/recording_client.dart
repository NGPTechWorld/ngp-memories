import 'package:memories_core/memories_core.dart';

/// One call the engine made that matters for resume checks, in call order.
sealed class WireEvent {
  const WireEvent(this.sha256);
  final String sha256;
}

class ChunkSent extends WireEvent {
  const ChunkSent(super.sha256, this.offset);
  final int offset;
}

class StatusAnswered extends WireEvent {
  const StatusAnswered(super.sha256, this.status);
  final BlobStatus status;
}

/// Delegates everything to a real [MemoriesClient] and records upload offsets and blob status
/// answers, in order.
class RecordingClient implements MemoriesClient {
  RecordingClient(this._inner);

  final MemoriesClient _inner;
  final events = <WireEvent>[];

  @override
  Future<PingResponse> ping() => _inner.ping();

  @override
  Future<InventoryResponse> putInventory(
    List<MediaItem> items, {
    bool? permissionLimited,
  }) => _inner.putInventory(items, permissionLimited: permissionLimited);

  @override
  Future<BlobStatus> blobStatus(String sha256) async {
    final status = await _inner.blobStatus(sha256);
    events.add(StatusAnswered(sha256, status));
    return status;
  }

  @override
  Future<BlobStatus> uploadChunk({
    required String sha256,
    required int offset,
    required int totalLength,
    required List<int> bytes,
  }) {
    events.add(ChunkSent(sha256, offset));
    return _inner.uploadChunk(
      sha256: sha256,
      offset: offset,
      totalLength: totalLength,
      bytes: bytes,
    );
  }

  @override
  Future<LibraryResponse> library() => _inner.library();

  @override
  Future<Stream<List<int>>> downloadContent(
    String sha256, {
    int fromByte = 0,
  }) => _inner.downloadContent(sha256, fromByte: fromByte);

  @override
  void close() => _inner.close();
}
