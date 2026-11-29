/// `removed`: the laptop user removed the device; drop it and its progress from the screen.
enum ServerEventType { paired, inventory, chunk, verified, corrupt, removed }

/// What the laptop UI listens to so it can show progress without polling.
class ServerEvent {
  const ServerEvent({
    required this.type,
    required this.deviceId,
    this.sha256,
    this.receivedBytes,
    this.size,
  });

  final ServerEventType type;
  final String deviceId;
  final String? sha256;
  final int? receivedBytes;
  final int? size;
}
