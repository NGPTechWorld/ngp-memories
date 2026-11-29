import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:test/test.dart';

import '../support/memory_sink.dart';
import '../support/scripted_client.dart';

void main() {
  late Directory temp;
  late MemoriesServer server;

  Uint8List randomBytes(int length, int seed) {
    final random = Random(seed);
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  MediaItem itemOf(String id, Uint8List bytes, {int day = 20}) => MediaItem(
    localId: id,
    sha256: sha256OfBytes(bytes),
    size: bytes.length,
    type: MediaType.photo,
    takenAt: DateTime.utc(2026, 11, day),
    originalFilename: '$id.jpg',
    albums: const ['Wedding'],
  );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('restore');
    server = await MemoriesServer.start(
      libraryRoot: Directory('${temp.path}/library'),
      configDir: Directory('${temp.path}/config'),
      laptopName: 'Laptop',
      address: InternetAddress.loopbackIPv4,
    );
  });
  tearDown(() async {
    await server.close();
    await temp.delete(recursive: true);
  });

  Future<MemoriesClient> pairPhone(String name, String platform) async {
    final (phone, _) = await MemoriesClient.pair(
      server.pairingPayload(host: '127.0.0.1'),
      deviceName: name,
      platform: platform,
    );
    addTearDown(phone.close);
    return phone;
  }

  Future<List<MediaItem>> backUp(Map<String, Uint8List> files) async {
    final phoneA = await pairPhone('Phone A', 'android');
    final items = [
      for (final entry in files.entries) itemOf(entry.key, entry.value),
    ];
    await phoneA.putInventory(items);
    for (final item in items) {
      await phoneA.uploadChunk(
        sha256: item.sha256,
        offset: 0,
        totalLength: item.size,
        bytes: files[item.localId]!,
      );
    }
    return items;
  }

  RestoreEngine engineFor(
    MemoriesClient client,
    RestoreSink sink,
    Directory tempDir, {
    List<Duration>? slept,
  }) => RestoreEngine(
    client: client,
    sink: sink,
    tempDir: tempDir,
    retryDelays: const [Duration(seconds: 1), Duration(seconds: 2)],
    sleep: (d) async => slept?.add(d),
  );

  test(
    'restores every verified item with its albums onto a second phone',
    () async {
      final files = {'a': randomBytes(3000, 1), 'b': randomBytes(20, 2)};
      await backUp(files);

      final phoneB = await pairPhone('Phone B', 'ios');
      final library = await phoneB.library();
      final sink = MemorySink();
      final engine = RestoreEngine(
        client: phoneB,
        sink: sink,
        tempDir: Directory('${temp.path}/phone-b-temp'),
        sleep: (_) async {},
      );
      final result = await engine.run(
        library.items.map((entry) => entry.item).toList(),
      );

      expect(result.outcome, RestoreOutcome.completed);
      expect(result.restored, hasLength(2));
      expect(sink.saved[sha256OfBytes(files['a']!)], files['a']);
      expect(sink.albumsBySha[sha256OfBytes(files['b']!)], ['Wedding']);
      expect(Directory('${temp.path}/phone-b-temp').listSync(), isEmpty);
    },
  );

  test('skips what the phone already has', () async {
    final items = await backUp({'a': randomBytes(100, 3)});
    final phoneB = await pairPhone('Phone B', 'ios');
    final sink = MemorySink()..alreadyHere.add(items.single.sha256);
    final result = await engineFor(
      phoneB,
      sink,
      Directory('${temp.path}/t'),
    ).run(items);
    expect(result.restored, isEmpty);
    expect(sink.saved, isEmpty);
  });

  test('resumes a partial download from the temp file length', () async {
    final files = {'a': randomBytes(5000, 4)};
    final items = await backUp(files);
    final tempDir = Directory('${temp.path}/t')..createSync();
    // Pretend an earlier run stopped after 2000 bytes.
    File(
      '${tempDir.path}/${items.single.sha256}.part',
    ).writeAsBytesSync(files['a']!.sublist(0, 2000));
    final phoneB = await pairPhone('Phone B', 'ios');
    final sink = MemorySink();
    final progress = <int>[];
    final engine = engineFor(phoneB, sink, tempDir);
    engine.progress.listen((p) => progress.add(p.currentReceivedBytes));
    final result = await engine.run(items);
    expect(result.outcome, RestoreOutcome.completed);
    expect(sink.saved.values.single, files['a']);
    expect(
      progress.where((bytes) => bytes > 0).first,
      greaterThanOrEqualTo(2000),
    );
  });

  test('a temp file longer than the item is discarded and restarted', () async {
    final files = {'a': randomBytes(1000, 5)};
    final items = await backUp(files);
    final tempDir = Directory('${temp.path}/t')..createSync();
    File(
      '${tempDir.path}/${items.single.sha256}.part',
    ).writeAsBytesSync(randomBytes(4000, 6));
    final phoneB = await pairPhone('Phone B', 'ios');
    final sink = MemorySink();
    final result = await engineFor(phoneB, sink, tempDir).run(items);
    expect(result.outcome, RestoreOutcome.completed);
    expect(sink.saved.values.single, files['a']);
  });

  test('a blob the laptop does not have fails only that item', () async {
    final files = {'a': randomBytes(500, 7)};
    final items = await backUp(files);
    final ghost = itemOf('ghost', randomBytes(300, 8), day: 1);
    final phoneB = await pairPhone('Phone B', 'ios');
    final sink = MemorySink();
    final tempDir = Directory('${temp.path}/t');
    final result = await engineFor(
      phoneB,
      sink,
      tempDir,
    ).run([...items, ghost]);
    expect(result.outcome, RestoreOutcome.completed);
    expect(result.failedSha256, {ghost.sha256});
    expect(result.restored.single.sha256, items.single.sha256);
    expect(tempDir.listSync(), isEmpty);
  });

  test('a library file shorter than its item fails only that item', () async {
    final files = {'a': randomBytes(3000, 12), 'b': randomBytes(500, 13)};
    final items = await backUp(files);
    final stored = Directory('${temp.path}/library')
        .listSync(recursive: true)
        .whereType<File>()
        .singleWhere((file) => file.lengthSync() == 3000);
    stored.writeAsBytesSync(files['a']!.sublist(0, 1000));
    final phoneB = await pairPhone('Phone B', 'ios');
    final sink = MemorySink();
    final tempDir = Directory('${temp.path}/t');
    // Pretend an earlier run already fetched 2000 bytes, past the truncated file.
    tempDir.createSync();
    File(
      '${tempDir.path}/${items.first.sha256}.part',
    ).writeAsBytesSync(files['a']!.sublist(0, 2000));
    final result = await engineFor(phoneB, sink, tempDir).run(items);
    expect(result.outcome, RestoreOutcome.completed);
    expect(result.failedSha256, {items.first.sha256});
    expect(result.restored.single.sha256, items.last.sha256);
    expect(sink.saved.keys, [items.last.sha256]);
  });

  test(
    'a sink failure fails only that item and removes its temp file',
    () async {
      final files = {'a': randomBytes(500, 9), 'b': randomBytes(600, 10)};
      final items = await backUp(files);
      final phoneB = await pairPhone('Phone B', 'ios');
      final sink = MemorySink()..failOn.add(items.first.sha256);
      final tempDir = Directory('${temp.path}/t');
      final result = await engineFor(phoneB, sink, tempDir).run(items);
      expect(result.outcome, RestoreOutcome.completed);
      expect(result.failedSha256, {items.first.sha256});
      expect(sink.saved.keys, [items.last.sha256]);
      expect(tempDir.listSync(), isEmpty);
    },
  );

  group('scripted client', () {
    late Directory tempDir;
    late Uint8List data;
    late MediaItem item;

    setUp(() {
      tempDir = Directory('${temp.path}/s');
      data = randomBytes(10, 11);
      item = itemOf('x', data);
    });

    test('gives up after retryDelays when nothing ever arrives', () async {
      final client = ScriptedClient(
        (_, _) async => throw const LaptopUnreachableException('down'),
      );
      final slept = <Duration>[];
      final result = await engineFor(
        client,
        MemorySink(),
        tempDir,
        slept: slept,
      ).run([item]);
      expect(result.outcome, RestoreOutcome.laptopUnreachable);
      expect(slept, hasLength(2));
      expect(client.calls, 3);
    });

    test('real progress resets the retry counter', () async {
      // One byte per call, then a cut: far more cuts than retryDelays.
      final client = ScriptedClient((_, from) async {
        final controller = StreamController<List<int>>();
        controller.add([data[from]]);
        controller.addError(const LaptopUnreachableException('cut'));
        unawaited(controller.close());
        return controller.stream;
      });
      final sink = MemorySink();
      final result = await engineFor(client, sink, tempDir).run([item]);
      expect(result.outcome, RestoreOutcome.completed);
      expect(sink.saved[item.sha256], data);
      expect(client.calls, 10);
    });

    test(
      'a corrupt download is retried from zero then marked failed',
      () async {
        final client = ScriptedClient(
          (_, _) async => Stream.value(Uint8List(10)),
        );
        final result = await engineFor(
          client,
          MemorySink(),
          tempDir,
        ).run([item]);
        expect(result.outcome, RestoreOutcome.completed);
        expect(result.failedSha256, {item.sha256});
        expect(client.calls, 3);
        expect(tempDir.listSync(), isEmpty);
      },
    );

    test('unauthorized and certificate mismatch stop the run', () async {
      final unauthorized = ScriptedClient(
        (_, _) async => throw const UnauthorizedException(),
      );
      expect(
        (await engineFor(
          unauthorized,
          MemorySink(),
          tempDir,
        ).run([item])).outcome,
        RestoreOutcome.unauthorized,
      );
      final pinned = ScriptedClient(
        (_, _) async => throw const CertificateMismatchException(),
      );
      expect(
        (await engineFor(pinned, MemorySink(), tempDir).run([item])).outcome,
        RestoreOutcome.certificateMismatch,
      );
    });

    test('cancel stops the run and the next run starts fresh', () async {
      late RestoreEngine engine;
      var cancelOnDownload = true;
      final client = ScriptedClient((_, from) async {
        if (cancelOnDownload) engine.cancel();
        return Stream.value(data.sublist(from));
      });
      final sink = MemorySink();
      engine = engineFor(client, sink, tempDir);
      expect((await engine.run([item])).outcome, RestoreOutcome.cancelled);
      expect(sink.saved, isEmpty);

      // The cancelled flag is reset by the next run, which resumes the temp file.
      cancelOnDownload = false;
      expect((await engine.run([item])).outcome, RestoreOutcome.completed);
      expect(sink.saved[item.sha256], data);
    });

    test('a second run() while running throws StateError', () async {
      final gate = Completer<Stream<List<int>>>();
      final client = ScriptedClient((_, _) => gate.future);
      final engine = engineFor(client, MemorySink(), tempDir);
      final first = engine.run([item]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(() => engine.run([item]), throwsStateError);
      gate.complete(Stream.value(data));
      expect((await first).outcome, RestoreOutcome.completed);
    });

    test('the final progress event arrives before run() returns', () async {
      final client = ScriptedClient((_, _) async => Stream.value(data));
      final engine = engineFor(client, MemorySink(), tempDir);
      final events = <RestoreProgress>[];
      engine.progress.listen(events.add);
      await engine.run([item]);
      expect(events.last.filesDone, 1);
      expect(events.last.filesTotal, 1);
    });

    test('dispose closes the progress stream', () async {
      final engine = engineFor(
        ScriptedClient((_, _) async => Stream.value(data)),
        MemorySink(),
        tempDir,
      );
      final done = engine.progress.isEmpty;
      await engine.dispose();
      expect(await done, isTrue);
    });
  });

  group('stopping outcomes', () {
    late Directory tempDir;
    late Uint8List data;
    late MediaItem first;
    late MediaItem second;

    setUp(() {
      tempDir = Directory('${temp.path}/stop');
      data = randomBytes(10, 30);
      first = itemOf('x', data, day: 1);
      second = itemOf('y', randomBytes(10, 31), day: 2);
    });

    test('cancel takes effect during the back-off sleep', () async {
      final client = ScriptedClient(
        (_, _) async => throw const LaptopUnreachableException('down'),
      );
      final engine = RestoreEngine(
        client: client,
        sink: MemorySink(),
        tempDir: tempDir,
        retryDelays: const [Duration(seconds: 10)],
      );
      final stopwatch = Stopwatch()..start();
      Timer(const Duration(milliseconds: 50), engine.cancel);
      final result = await engine.run([first]);
      expect(result.outcome, RestoreOutcome.cancelled);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 1)));
    });

    test('a full phone disk in the sink stops the run', () async {
      final client = ScriptedClient((_, _) async => Stream.value(data));
      final sink = MemorySink()..diskFullOn.add(first.sha256);
      final result = await engineFor(
        client,
        sink,
        tempDir,
      ).run([first, second]);
      expect(result.outcome, RestoreOutcome.phoneStorageFull);
      expect(client.calls, 1, reason: 'the second item is not attempted');
    });

    test('an unexpected API error is a protocolError', () async {
      for (final error in const [
        MemoriesApiException(500, 'internal_error', 'boom'),
        MemoriesApiException(400, 'bad_sha256', 'Malformed hash.'),
      ]) {
        final client = ScriptedClient((_, _) async => throw error);
        final result = await engineFor(
          client,
          MemorySink(),
          tempDir,
        ).run([first, second]);
        expect(result.outcome, RestoreOutcome.protocolError);
        expect(client.calls, 1);
      }
    });

    test(
      'not_found, bad_range and range_not_satisfiable fail only that item',
      () async {
        for (final code in [
          'not_found',
          'bad_range',
          'range_not_satisfiable',
        ]) {
          final client = ScriptedClient(
            (_, _) async => throw MemoriesApiException(404, code, ''),
          );
          final result = await engineFor(
            client,
            MemorySink(),
            tempDir,
          ).run([first, second]);
          expect(result.outcome, RestoreOutcome.completed);
          expect(result.failedSha256, {first.sha256, second.sha256});
        }
      },
    );
  });

  test('items sharing a hash are restored once with merged albums', () async {
    final data = randomBytes(10, 40);
    MediaItem copy(String id, List<String> albums) => MediaItem(
      localId: id,
      sha256: sha256OfBytes(data),
      size: data.length,
      type: MediaType.photo,
      takenAt: DateTime.utc(2026, 11, 20),
      originalFilename: '$id.jpg',
      albums: albums,
    );
    final client = ScriptedClient((_, _) async => Stream.value(data));
    final sink = MemorySink();
    final result = await engineFor(client, sink, Directory('${temp.path}/d'))
        .run([
          copy('one', ['Wedding', 'Family']),
          copy('two', ['Family', 'Trip']),
        ]);
    expect(result.outcome, RestoreOutcome.completed);
    expect(result.restored, hasLength(1));
    expect(client.calls, 1);
    expect(sink.albumsBySha[sha256OfBytes(data)], [
      'Wedding',
      'Family',
      'Trip',
    ]);
  });
}
