import '../model/blob_state.dart';
import '../model/media_item.dart';

class PairRequest {
  const PairRequest({
    required this.pairingToken,
    required this.deviceName,
    required this.platform,
  });

  factory PairRequest.fromMap(Map<String, Object?> map) => PairRequest(
    pairingToken: map['pairing_token']! as String,
    deviceName: map['device_name']! as String,
    platform: map['platform']! as String,
  );

  final String pairingToken;
  final String deviceName;
  final String platform;

  Map<String, Object?> toMap() => {
    'pairing_token': pairingToken,
    'device_name': deviceName,
    'platform': platform,
  };
}

class PairResponse {
  const PairResponse({
    required this.deviceId,
    required this.deviceToken,
    required this.laptopName,
  });

  factory PairResponse.fromMap(Map<String, Object?> map) => PairResponse(
    deviceId: map['device_id']! as String,
    deviceToken: map['device_token']! as String,
    laptopName: map['laptop_name']! as String,
  );

  final String deviceId;
  final String deviceToken;
  final String laptopName;

  Map<String, Object?> toMap() => {
    'device_id': deviceId,
    'device_token': deviceToken,
    'laptop_name': laptopName,
  };
}

class PingResponse {
  const PingResponse({required this.laptopName, required this.libraryReady});

  factory PingResponse.fromMap(Map<String, Object?> map) => PingResponse(
    laptopName: map['laptop_name']! as String,
    libraryReady: map['library_ready']! as bool,
  );

  final String laptopName;
  final bool libraryReady;

  Map<String, Object?> toMap() => {
    'laptop_name': laptopName,
    'library_ready': libraryReady,
  };
}

class BlobStatus {
  const BlobStatus({
    required this.state,
    required this.receivedBytes,
    required this.size,
  });

  factory BlobStatus.fromMap(Map<String, Object?> map) => BlobStatus(
    state: BlobState.fromName(map['state']! as String),
    receivedBytes: map['received_bytes']! as int,
    size: map['size']! as int,
  );

  final BlobState state;
  final int receivedBytes;
  final int size;

  Map<String, Object?> toMap() => {
    'state': state.name,
    'received_bytes': receivedBytes,
    'size': size,
  };
}

/// `PUT /v1/inventory` body: the phone's full current list.
class InventoryRequest {
  const InventoryRequest({required this.items, this.permissionLimited});

  factory InventoryRequest.fromMap(Map<String, Object?> map) =>
      InventoryRequest(
        items: (map['items']! as List<Object?>)
            .map((raw) => MediaItem.fromMap(raw! as Map<String, Object?>))
            .toList(),
        permissionLimited: map['permission_limited'] as bool?,
      );

  final List<MediaItem> items;

  /// True when the phone only granted access to some photos, so [items] may not be everything on
  /// it; false when access is full; null when the phone did not say (older app versions). The
  /// laptop only says "all safe" when this is false.
  final bool? permissionLimited;

  Map<String, Object?> toMap() => {
    'items': items.map((item) => item.toMap()).toList(),
    if (permissionLimited != null) 'permission_limited': permissionLimited,
  };
}

class InventoryResponse {
  const InventoryResponse({required this.states});

  factory InventoryResponse.fromMap(Map<String, Object?> map) =>
      InventoryResponse(
        states: (map['states']! as Map<String, Object?>).map(
          (sha, state) => MapEntry(sha, BlobState.fromName(state! as String)),
        ),
      );

  final Map<String, BlobState> states;

  Map<String, Object?> toMap() => {
    'states': states.map((sha, state) => MapEntry(sha, state.name)),
  };
}

class DeviceInfo {
  const DeviceInfo({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
  });

  factory DeviceInfo.fromMap(Map<String, Object?> map) => DeviceInfo(
    deviceId: map['device_id']! as String,
    deviceName: map['device_name']! as String,
    platform: map['platform']! as String,
  );

  final String deviceId;
  final String deviceName;
  final String platform;

  Map<String, Object?> toMap() => {
    'device_id': deviceId,
    'device_name': deviceName,
    'platform': platform,
  };
}

/// One entry of `GET /v1/library`. Entries of a device come oldest-seen first: the last entry
/// for a `localId` is the version the phone listed most recently (decision 0002).
class LibraryItem {
  const LibraryItem({
    required this.deviceId,
    required this.item,
    this.lastSeenAt,
  });

  factory LibraryItem.fromMap(Map<String, Object?> map) => LibraryItem(
    deviceId: map['device_id']! as String,
    item: MediaItem.fromMap(map),
    lastSeenAt: map['last_seen_at'] == null
        ? null
        : DateTime.parse(map['last_seen_at']! as String).toUtc(),
  );

  final String deviceId;
  final MediaItem item;

  /// When an inventory last listed this `localId + sha256` (UTC). Null means unknown: an older
  /// server, or a library recorded before the field existed.
  final DateTime? lastSeenAt;

  Map<String, Object?> toMap() => {
    ...item.toMap(),
    'device_id': deviceId,
    if (lastSeenAt != null) 'last_seen_at': lastSeenAt!.toIso8601String(),
  };
}

class LibraryResponse {
  const LibraryResponse({required this.devices, required this.items});

  factory LibraryResponse.fromMap(Map<String, Object?> map) => LibraryResponse(
    devices: (map['devices']! as List<Object?>)
        .map((device) => DeviceInfo.fromMap(device! as Map<String, Object?>))
        .toList(),
    items: (map['items']! as List<Object?>)
        .map((item) => LibraryItem.fromMap(item! as Map<String, Object?>))
        .toList(),
  );

  final List<DeviceInfo> devices;
  final List<LibraryItem> items;

  Map<String, Object?> toMap() => {
    'devices': devices.map((device) => device.toMap()).toList(),
    'items': items.map((item) => item.toMap()).toList(),
  };
}

class ApiError {
  const ApiError({required this.code, required this.message});

  factory ApiError.fromMap(Map<String, Object?> map) => ApiError(
    code: map['code']! as String,
    message: map['message']! as String,
  );

  final String code;
  final String message;

  Map<String, Object?> toMap() => {'code': code, 'message': message};
}
