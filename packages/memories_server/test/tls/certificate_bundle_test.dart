import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:memories_server/memories_server.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('cert'));
  tearDown(() => dir.delete(recursive: true));

  test('creates once, then loads the same certificate', () async {
    final first = await CertificateBundle.loadOrCreate(
      dir,
      commonName: 'NGP Memories',
    );
    final second = await CertificateBundle.loadOrCreate(
      dir,
      commonName: 'NGP Memories',
    );
    expect(first.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(second.sha256, first.sha256);
  });

  test(
    'a TLS server can use it and the client sees the same fingerprint',
    () async {
      final bundle = await CertificateBundle.loadOrCreate(
        dir,
        commonName: 'NGP Memories',
      );
      final server = await SecureServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
        bundle.toSecurityContext(),
      );
      server.listen((socket) => socket.close());
      String? seen;
      final socket = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        server.port,
        onBadCertificate: (certificate) {
          seen = sha256OfBytes(certificate.der);
          return true;
        },
      );
      await socket.close();
      await server.close();
      expect(seen, bundle.sha256);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  group('broken files on load', () {
    Future<CertificateBundle> load() =>
        CertificateBundle.loadOrCreate(dir, commonName: 'NGP Memories');
    File cert() => File('${dir.path}/certificate.pem');
    File key() => File('${dir.path}/private_key.pem');

    test('first creation and a normal reload are not regenerations', () async {
      expect((await load()).regenerated, isFalse);
      expect((await load()).regenerated, isFalse);
      expect(
        dir.listSync().where((e) => e.path.endsWith('.tmp')),
        isEmpty,
        reason: 'temp files are renamed into place',
      );
    });

    test('a garbage certificate is regenerated and flagged', () async {
      final first = await load();
      await cert().writeAsString('not a certificate');
      final second = await load();
      expect(second.regenerated, isTrue);
      expect(second.sha256, isNot(first.sha256));
      final third = await load();
      expect(third.regenerated, isFalse);
      expect(third.sha256, second.sha256);
    });

    test('a garbage key is regenerated and flagged', () async {
      await load();
      await key().writeAsString('-----BEGIN RSA PRIVATE KEY-----\nAAAA\n');
      expect((await load()).regenerated, isTrue);
    });

    test('a missing key with a certificate left is regenerated', () async {
      await load();
      await key().delete();
      expect((await load()).regenerated, isTrue);
    });

    test('a key that does not match the certificate is regenerated', () async {
      await load();
      final other = await Directory.systemTemp.createTemp('cert_other');
      addTearDown(() => other.delete(recursive: true));
      await CertificateBundle.loadOrCreate(other, commonName: 'Other');
      await File('${other.path}/private_key.pem').copy(key().path);
      expect((await load()).regenerated, isTrue);
    });

    test('a broken pair is kept aside as *.broken-<timestamp>', () async {
      await load();
      final goodKey = await key().readAsString();
      await cert().writeAsString('not a certificate');
      await load();
      final kept = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('.broken-'))
          .toList();
      expect(kept, hasLength(2));
      final keptCert = kept.singleWhere(
        (f) => p.basename(f.path).startsWith('certificate.pem.broken-'),
      );
      final keptKey = kept.singleWhere(
        (f) => p.basename(f.path).startsWith('private_key.pem.broken-'),
      );
      expect(await keptCert.readAsString(), 'not a certificate');
      expect(await keptKey.readAsString(), goodKey);
    });

    test(
      'a read error (OS error) is rethrown, nothing is regenerated',
      () async {
        final first = await load();
        final certBefore = await cert().readAsString();
        await expectLater(
          CertificateBundle.loadOrCreate(
            dir,
            commonName: 'NGP Memories',
            readFile: (file) async => throw FileSystemException(
              'Cannot open file',
              file.path,
              const OSError('The process cannot access the file', 32),
            ),
          ),
          throwsA(
            isA<CertificateUnreadableException>().having(
              (e) => p.basename(e.file.path),
              'file',
              'certificate.pem',
            ),
          ),
        );
        expect(await cert().readAsString(), certBefore);
        expect(
          dir.listSync().where((e) => e.path.contains('.broken-')),
          isEmpty,
        );
        expect((await load()).sha256, first.sha256);
      },
    );

    test(
      'a file locked by another handle is unreadable, not broken',
      () async {
        final first = await load();
        final handle = await key().open(mode: FileMode.append);
        await handle.lock(FileLock.exclusive);
        try {
          await expectLater(
            load(),
            throwsA(isA<CertificateUnreadableException>()),
          );
        } finally {
          await handle.unlock();
          await handle.close();
        }
        expect((await load()).sha256, first.sha256);
      },
      // Byte-range locks are mandatory on Windows only.
      skip: Platform.isWindows ? false : 'advisory locks elsewhere',
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
