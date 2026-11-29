import 'dart:async';
import 'dart:io';

/// Forwards TCP to the server and can sever every connection once enough upload bytes passed —
/// a stand-in for walking out of Wi-Fi range mid-transfer.
class CutProxy {
  CutProxy._(this._listener, this._targetPort) {
    _listener.listen(_handle);
  }

  final ServerSocket _listener;
  final int _targetPort;
  final List<Socket> _open = [];
  int? _cutAt;
  int _uploaded = 0;
  bool _hasCut = false;

  static Future<CutProxy> start({required int targetPort}) async => CutProxy._(
    await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
    targetPort,
  );

  int get port => _listener.port;
  bool get hasCut => _hasCut;

  void cutAfterUploadBytes(int bytes) {
    _cutAt = bytes;
    _uploaded = 0;
  }

  Future<void> _handle(Socket client) async {
    final Socket server;
    try {
      server = await Socket.connect(InternetAddress.loopbackIPv4, _targetPort);
    } on SocketException {
      client.destroy();
      return;
    }
    _open
      ..add(client)
      ..add(server);
    client.listen(
      (data) {
        server.add(data);
        _uploaded += data.length;
        final cutAt = _cutAt;
        if (cutAt != null && _uploaded >= cutAt) {
          _cutAt = null;
          _hasCut = true;
          for (final socket in List.of(_open)) {
            socket.destroy();
          }
          _open.clear();
        }
      },
      onDone: server.destroy,
      onError: (_) => server.destroy(),
      cancelOnError: true,
    );
    server.listen(
      client.add,
      onDone: client.destroy,
      onError: (_) => client.destroy(),
      cancelOnError: true,
    );
  }

  Future<void> close() async {
    for (final socket in _open) {
      socket.destroy();
    }
    await _listener.close();
  }
}
