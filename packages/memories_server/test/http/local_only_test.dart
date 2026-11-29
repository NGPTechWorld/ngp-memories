import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// The laptop answers only devices on the local network.
void main() {
  late Directory root;
  late LibraryIndex index;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('local_only');
    index = await LibraryIndex.open(LibraryLayout(root));
  });

  tearDown(() async {
    await index.idle();
    await root.delete(recursive: true);
  });

  MemoriesApi apiFrom(InternetAddress? remote) => MemoriesApi(
    layout: LibraryLayout(root),
    index: index,
    pairing: PairingService(index),
    laptopName: 'Laptop',
    remoteAddressOf: (_) => remote,
  );

  Future<Response> ping(MemoriesApi api) async => api.handler(
    Request('GET', Uri.parse('http://localhost$kApiPrefix/ping')),
  );

  test('a request from the internet gets 403 and no detail', () async {
    final response = await ping(apiFrom(InternetAddress('8.8.8.8')));
    expect(response.statusCode, 403);
    expect(await response.readAsString(), isEmpty);
  });

  test('a request from the internet is refused even for pairing', () async {
    final api = apiFrom(InternetAddress('2001:db8::1'));
    final response = await api.handler(
      Request(
        'POST',
        Uri.parse('http://localhost$kApiPrefix/pair'),
        body: '{}',
      ),
    );
    expect(response.statusCode, 403);
  });

  test('a phone on the local network reaches the API', () async {
    final response = await ping(apiFrom(InternetAddress('192.168.1.5')));
    // Not paired, so 401 — but it got past the network check.
    expect(response.statusCode, 401);
  });
}
