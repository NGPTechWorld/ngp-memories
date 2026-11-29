import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:test/test.dart';

/// Reads chunks from memory and can throw a network error on chosen calls.
class FlakySource implements MediaSource {
  FlakySource(this.bytesBySha);

  final Map<String, Uint8List> bytesBySha;
  final Set<int> failOnCalls = {};
  int calls = 0;

  @override
  Future<List<int>> readChunk(MediaItem item, int offset, int length) async {
    calls++;
    if (failOnCalls.contains(calls)) {
      throw const LaptopUnreachableException('simulated Wi-Fi drop');
    }
    return bytesBySha[item.sha256]!.sublist(offset, offset + length);
  }
}

/// Returns [shortBy] fewer bytes than asked for the listed shas (empty when [shortBy] is null).
class ShortSource implements MediaSource {
  ShortSource(this.inner, this.shortShas);

  final FlakySource inner;
  final Set<String> shortShas;
  int shortCalls = 0;

  @override
  Future<List<int>> readChunk(MediaItem item, int offset, int length) async {
    if (shortShas.contains(item.sha256)) {
      shortCalls++;
      return <int>[];
    }
    return inner.readChunk(item, offset, length);
  }
}

void main() {
  late Directory temp;
  late MemoriesServer server;
  late MemoriesClient client;

  Uint8List randomBytes(int length, int seed) {
    final random = Random(seed);
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  MediaItem itemFor(String id, Uint8List bytes, DateTime takenAt) => MediaItem(
    localId: id,
    sha256: sha256OfBytes(bytes),
    size: bytes.length,
    type: MediaType.photo,
    takenAt: takenAt,
    originalFilename: '$id.jpg',
  );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('engine');
    server = await MemoriesServer.start(
      libraryRoot: Directory('${temp.path}/library'),
      configDir: Directory('${temp.path}/config'),
      laptopName: 'Laptop',
      address: InternetAddress.loopbackIPv4,
    );
    (client, _) = await MemoriesClient.pair(
      server.pairingPayload(host: '127.0.0.1'),
      deviceName: 'Phone A',
      platform: 'android',
    );
  });
  tearDown(() async {
    client.close();
    await server.close();
    await temp.delete(recursive: true);
  });

  UploadEngine engineFor(MediaSource source) => UploadEngine(
    client: client,
    source: source,
    chunkSize: 1000,
    retryDelays: const [Duration.zero, Duration.zero],
    sleep: (_) async {},
  );

  test('uploads oldest first, skips verified, verifies everything', () async {
    final a = randomBytes(2500, 1);
    final b = randomBytes(10, 2);
    final older = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final newer = itemFor('b', b, DateTime.utc(2026, 11, 27));
    final states = (await client.putInventory([newer, older])).states;

    final engine = engineFor(FlakySource({older.sha256: a, newer.sha256: b}));
    final verifiedOrder = <String>[];
    engine.progress
        .where(
          (p) =>
              p.phase == UploadPhase.uploading &&
              p.currentSentBytes == p.currentTotalBytes,
        )
        .listen((p) => verifiedOrder.add(p.currentSha256!));

    final result = await engine.run(items: [newer, older], states: states);
    expect(result.outcome, UploadOutcome.completed);
    expect(result.verifiedSha256, {older.sha256, newer.sha256});
    expect(server.index.verifiedSha256, {older.sha256, newer.sha256});
    expect(verifiedOrder.first, older.sha256);
  });

  test(
    'a dropped chunk resumes from the server offset, not from zero',
    () async {
      final a = randomBytes(3500, 3);
      final item = itemFor('a', a, DateTime.utc(2026, 11, 20));
      final states = (await client.putInventory([item])).states;
      final source = FlakySource({item.sha256: a})..failOnCalls.add(3);

      final result = await engineFor(source).run(items: [item], states: states);
      expect(result.outcome, UploadOutcome.completed);
      // 4 chunks of 1000/1000/1000/500 plus exactly one retried read.
      expect(source.calls, 5);
      expect(server.index.verifiedSha256, {item.sha256});
    },
  );

  test('gives up as laptopUnreachable when retries run out', () async {
    final a = randomBytes(2000, 4);
    final item = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final states = (await client.putInventory([item])).states;
    final source = FlakySource({item.sha256: a})..failOnCalls.addAll({2, 3, 4});

    final phases = <UploadPhase>[];
    final engine = engineFor(source);
    engine.progress.listen((p) => phases.add(p.phase));
    final result = await engine.run(items: [item], states: states);
    expect(result.outcome, UploadOutcome.laptopUnreachable);
    expect(phases, contains(UploadPhase.waitingForLaptop));
    expect(phases.last, UploadPhase.finished);
  });

  test('a corrupt upload is retried, then reported as failed', () async {
    final real = randomBytes(1500, 5);
    final item = itemFor('a', real, DateTime.utc(2026, 11, 20));
    final states = (await client.putInventory([item])).states;
    // The source returns wrong bytes, so every upload hashes differently.
    final source = FlakySource({item.sha256: randomBytes(1500, 6)});
    final result = await engineFor(source).run(items: [item], states: states);
    expect(result.outcome, UploadOutcome.completed);
    expect(result.failedSha256, {item.sha256});
    expect(source.calls, 6); // 2 chunks × 3 attempts
  });

  test('cancel stops the run', () async {
    final a = randomBytes(5000, 7);
    final item = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final states = (await client.putInventory([item])).states;
    final engine = engineFor(FlakySource({item.sha256: a}));
    engine.progress
        .where((p) => p.currentSentBytes >= 1000)
        .first
        .then((_) => engine.cancel());
    final result = await engine.run(items: [item], states: states);
    expect(result.outcome, UploadOutcome.cancelled);
    expect(server.index.verifiedSha256, isEmpty);
  });

  test('FileMediaSource reads byte ranges from disk', () async {
    final file = File('${temp.path}/f.bin')..writeAsBytesSync([1, 2, 3, 4, 5]);
    final item = itemFor(
      'f',
      Uint8List.fromList([1, 2, 3, 4, 5]),
      DateTime.utc(2026),
    );
    final source = FileMediaSource({'f': file});
    expect(await source.readChunk(item, 1, 3), [2, 3, 4]);
  });

  test('a source that returns no bytes fails that item, not the run', () async {
    final a = randomBytes(2500, 10);
    final b = randomBytes(600, 11);
    final bad = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final good = itemFor('b', b, DateTime.utc(2026, 11, 21));
    final states = (await client.putInventory([bad, good])).states;
    final source = ShortSource(FlakySource({good.sha256: b}), {bad.sha256});
    final result = await engineFor(
      source,
    ).run(items: [bad, good], states: states);
    expect(result.outcome, UploadOutcome.completed);
    expect(result.failedSha256, {bad.sha256});
    expect(result.verifiedSha256, {good.sha256});
    expect(source.shortCalls, lessThanOrEqualTo(2));
  });

  test('the same engine can run again after a cancelled run', () async {
    final a = randomBytes(5000, 12);
    final item = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final states = (await client.putInventory([item])).states;
    final engine = engineFor(FlakySource({item.sha256: a}));
    engine.progress
        .where((p) => p.currentSentBytes >= 1000)
        .first
        .then((_) => engine.cancel());
    final first = await engine.run(items: [item], states: states);
    expect(first.outcome, UploadOutcome.cancelled);
    final second = await engine.run(items: [item], states: states);
    expect(second.outcome, UploadOutcome.completed);
    expect(second.verifiedSha256, {item.sha256});
  });

  test('a second run starts with a fresh failure counter', () async {
    final a = randomBytes(2000, 13);
    final item = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final states = (await client.putInventory([item])).states;
    final flaky = FlakySource({item.sha256: a})..failOnCalls.addAll({2, 3, 4});
    final engine = engineFor(flaky);
    final first = await engine.run(items: [item], states: states);
    expect(first.outcome, UploadOutcome.laptopUnreachable);
    final second = await engine.run(items: [item], states: states);
    expect(second.outcome, UploadOutcome.completed);
  });

  test('run() while a run is in progress throws StateError', () async {
    final a = randomBytes(2000, 14);
    final item = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final states = (await client.putInventory([item])).states;
    final engine = engineFor(FlakySource({item.sha256: a}));
    final running = engine.run(items: [item], states: states);
    expect(
      () => engine.run(items: [item], states: states),
      throwsA(isA<StateError>()),
    );
    await running;
  });

  test('an item missing from the inventory is a protocolError', () async {
    final a = randomBytes(500, 15);
    final item = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final result = await engineFor(
      FlakySource({item.sha256: a}),
    ).run(items: [item], states: const {});
    expect(result.outcome, UploadOutcome.protocolError);
  });

  test('FileMediaSource with a deleted file fails only that item', () async {
    final a = randomBytes(1500, 16);
    final b = randomBytes(700, 17);
    final gone = itemFor('gone', a, DateTime.utc(2026, 11, 20));
    final ok = itemFor('ok', b, DateTime.utc(2026, 11, 21));
    final states = (await client.putInventory([gone, ok])).states;
    final goneFile = File('${temp.path}/gone.bin'); // never created
    final okFile = File('${temp.path}/ok.bin')..writeAsBytesSync(b);
    final engine = engineFor(FileMediaSource({'gone': goneFile, 'ok': okFile}));
    final phases = <UploadPhase>[];
    engine.progress.listen((p) => phases.add(p.phase));
    final result = await engine.run(items: [gone, ok], states: states);
    expect(result.outcome, UploadOutcome.completed);
    expect(result.failedSha256, {gone.sha256});
    expect(result.verifiedSha256, {ok.sha256});
    expect(phases.last, UploadPhase.finished);
  });

  test('a missing localId in FileMediaSource fails only that item', () async {
    final a = randomBytes(300, 18);
    final item = itemFor('nope', a, DateTime.utc(2026, 11, 20));
    final states = (await client.putInventory([item])).states;
    final result = await engineFor(
      FileMediaSource({}),
    ).run(items: [item], states: states);
    expect(result.failedSha256, {item.sha256});
  });

  test('cancel takes effect during the back-off sleep', () async {
    final a = randomBytes(500, 19);
    final item = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final states = (await client.putInventory([item])).states;
    final source = FlakySource({item.sha256: a})
      ..failOnCalls.addAll(List.generate(10, (i) => i + 1));
    final engine = UploadEngine(
      client: client,
      source: source,
      retryDelays: const [Duration(seconds: 10)],
    );
    final stopwatch = Stopwatch()..start();
    Timer(const Duration(milliseconds: 50), engine.cancel);
    final result = await engine.run(items: [item], states: states);
    expect(result.outcome, UploadOutcome.cancelled);
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test('dispose during a run neither throws nor wedges the engine', () async {
    final a = randomBytes(5000, 20);
    final item = itemFor('a', a, DateTime.utc(2026, 11, 20));
    final states = (await client.putInventory([item])).states;
    final engine = engineFor(FlakySource({item.sha256: a}));
    engine.progress.first.then((_) => engine.dispose());
    final result = await engine.run(items: [item], states: states);
    expect(result.outcome, UploadOutcome.completed);
    final again = await engine.run(items: [item], states: states);
    expect(again.outcome, UploadOutcome.completed);
  });
}
