import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:test/test.dart';

import '../support/memory_sink.dart';
import '../support/recording_client.dart';
import 'cut_proxy.dart';

void main() {
  test(
    'cut a video mid-upload, resume from the offset, verify, then restore on phone B',
    () async {
      final temp = await Directory.systemTemp.createTemp('e2e');
      addTearDown(() => temp.delete(recursive: true));
      final server = await MemoriesServer.start(
        libraryRoot: Directory('${temp.path}/library'),
        configDir: Directory('${temp.path}/config'),
        laptopName: 'Laptop',
        address: InternetAddress.loopbackIPv4,
      );
      addTearDown(server.close);
      final proxy = await CutProxy.start(targetPort: server.port);
      addTearDown(proxy.close);

      // Phone A: three photos on Mon/Tue/Thu and a 10 MiB video on Friday.
      final random = Random(42);
      Uint8List bytes(int n) =>
          Uint8List.fromList(List<int>.generate(n, (_) => random.nextInt(256)));
      final files = <String, Uint8List>{
        'mon': bytes(300 * 1024),
        'tue': bytes(300 * 1024),
        'thu': bytes(300 * 1024),
        'fri-video': bytes(10 * 1024 * 1024),
      };
      final days = {
        'mon': DateTime.utc(2026, 11, 23, 9),
        'tue': DateTime.utc(2026, 11, 24, 9),
        'thu': DateTime.utc(2026, 11, 26, 9),
        'fri-video': DateTime.utc(2026, 11, 27, 9),
      };
      final dir = Directory('${temp.path}/phone-a')..createSync();
      final paths = <String, File>{};
      final items = <MediaItem>[];
      for (final entry in files.entries) {
        final file = File('${dir.path}/${entry.key}')
          ..writeAsBytesSync(entry.value);
        paths[entry.key] = file;
        items.add(
          MediaItem(
            localId: entry.key,
            sha256: await sha256OfFile(file),
            size: entry.value.length,
            type: entry.key.contains('video')
                ? MediaType.video
                : MediaType.photo,
            takenAt: days[entry.key]!,
            originalFilename:
                '${entry.key}.${entry.key.contains('video') ? 'mp4' : 'jpg'}',
            albums: const ['Wedding'],
          ),
        );
      }

      // Pair through the proxy, as if over Wi-Fi.
      final qr = server.pairingPayload(host: '127.0.0.1');
      final viaProxy = QrPayload(
        host: '127.0.0.1',
        port: proxy.port,
        certSha256: qr.certSha256,
        pairingToken: qr.pairingToken,
        laptopName: qr.laptopName,
      );
      final (phoneA, _) = await MemoriesClient.pair(
        viaProxy,
        deviceName: 'Phone A',
        platform: 'android',
      );
      addTearDown(phoneA.close);
      final states = (await phoneA.putInventory(items)).states;
      final deviceId = server.index.devices.single.deviceId;
      expect(
        server.coverageFor(deviceId),
        isNot(isA<AllSafe>()),
        reason: 'nothing is verified before the upload runs',
      );

      // Cut the connection about 6.3 MiB into the video (after the three photos), i.e. inside
      // its second chunk.
      proxy.cutAfterUploadBytes(3 * 300 * 1024 + 6 * 1024 * 1024 + 300 * 1024);
      final recorder = RecordingClient(phoneA);
      final engine = UploadEngine(
        client: recorder,
        source: FileMediaSource(paths),
        retryDelays: const [
          Duration(milliseconds: 50),
          Duration(milliseconds: 100),
          Duration(milliseconds: 200),
        ],
      );
      var sawWaiting = false;
      int? cutMarker;
      engine.progress.listen((p) {
        if (p.phase == UploadPhase.waitingForLaptop && !sawWaiting) {
          sawWaiting = true;
          cutMarker = recorder.events.length;
        }
      });

      final result = await engine.run(items: items, states: states);

      expect(proxy.hasCut, isTrue, reason: 'the connection must really be cut');
      expect(sawWaiting, isTrue);
      expect(result.outcome, UploadOutcome.completed);
      final video = items.last;
      final afterCut = recorder.events.skip(cutMarker!).toList();
      final videoChunksAfterCut = afterCut
          .whereType<ChunkSent>()
          .where((e) => e.sha256 == video.sha256)
          .toList();
      expect(videoChunksAfterCut, isNotEmpty);
      final firstAfterCut = videoChunksAfterCut.first;
      final firstIndex = afterCut.indexOf(firstAfterCut);
      final statusBefore = afterCut
          .take(firstIndex)
          .whereType<StatusAnswered>()
          .where((e) => e.sha256 == video.sha256)
          .last;
      final offsets =
          'resumed at ${firstAfterCut.offset}, '
          'server held ${statusBefore.status.receivedBytes}';
      expect(
        firstAfterCut.offset,
        greaterThan(4 * 1024 * 1024),
        reason: 'the cut was inside the second chunk ($offsets)',
      );
      expect(
        firstAfterCut.offset,
        statusBefore.status.receivedBytes,
        reason:
            'the first chunk after the cut starts at the laptop offset ($offsets)',
      );
      expect(
        videoChunksAfterCut.where((e) => e.offset == 0),
        isEmpty,
        reason: 'never restarted from zero',
      );

      final stored = File('${temp.path}/library/Phone A/2026/11/fri-video.mp4');
      expect(await sha256OfFile(stored), video.sha256);
      expect(server.coverageFor(deviceId), isA<AllSafe>());

      // Phone B restores the album.
      final (phoneB, _) = await MemoriesClient.pair(
        server.pairingPayload(host: '127.0.0.1'),
        deviceName: 'Phone B',
        platform: 'ios',
      );
      addTearDown(phoneB.close);
      final library = await phoneB.library();
      final sink = MemorySink();
      final restore = await RestoreEngine(
        client: phoneB,
        sink: sink,
        tempDir: Directory('${temp.path}/phone-b'),
      ).run(library.items.map((entry) => entry.item).toList());

      expect(restore.outcome, RestoreOutcome.completed);
      expect(sink.saved.keys.toSet(), items.map((item) => item.sha256).toSet());
      for (final item in items) {
        expect(sink.saved[item.sha256], files[item.localId]);
        expect(sink.albumsBySha[item.sha256], ['Wedding']);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
