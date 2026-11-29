import 'dart:convert';
import 'dart:io';

import 'package:basic_utils/basic_utils.dart';
import 'package:memories_core/memories_core.dart';
import 'package:path/path.dart' as p;

/// The laptop's self-signed TLS identity. Phones pin [sha256] from the QR code.
class CertificateBundle {
  CertificateBundle({
    required this.certificatePem,
    required this.privateKeyPem,
    this.regenerated = false,
  });

  final String certificatePem;
  final String privateKeyPem;

  /// True when a broken pair on disk was replaced by a new one, so paired phones must pair again.
  final bool regenerated;

  /// Lowercase hex SHA-256 of the DER-encoded certificate.
  String get sha256 => sha256OfBytes(_derOf(certificatePem));

  SecurityContext toSecurityContext() => SecurityContext()
    ..useCertificateChainBytes(utf8.encode(certificatePem))
    ..usePrivateKeyBytes(utf8.encode(privateKeyPem));

  /// Loads the pair from [dir], or creates one.
  ///
  /// Only a pair whose *content* is broken (half there, not UTF-8, not PEM, key not matching the
  /// certificate) is replaced, with [regenerated] set: phones pinned the old fingerprint and must
  /// pair again. The broken files are kept as `*.broken-<UTC timestamp>`, never overwritten.
  ///
  /// A file that exists but cannot be *read* (locked by an antivirus or backup tool, no
  /// permission) throws [CertificateUnreadableException] and changes nothing: regenerating then
  /// would break every phone's pin for a passing problem. [readFile] is a test seam.
  static Future<CertificateBundle> loadOrCreate(
    Directory dir, {
    required String commonName,
    Future<List<int>> Function(File file)? readFile,
    DateTime Function()? now,
  }) async {
    final read = readFile ?? (File file) => file.readAsBytes();
    final certFile = File(p.join(dir.path, 'certificate.pem'));
    final keyFile = File(p.join(dir.path, 'private_key.pem'));
    final certExists = await certFile.exists();
    final keyExists = await keyFile.exists();
    if (certExists && keyExists) {
      final certBytes = await _readOrThrow(certFile, read);
      final keyBytes = await _readOrThrow(keyFile, read);
      final loaded = _parse(certBytes, keyBytes);
      if (loaded != null) return loaded;
    }
    if (certExists || keyExists) {
      final stamp = (now ?? DateTime.now)()
          .toUtc()
          .toIso8601String()
          .replaceAll(RegExp('[^0-9TZ]'), '');
      for (final file in [certFile, keyFile]) {
        if (await file.exists()) {
          await file.rename('${file.path}.broken-$stamp');
        }
      }
    }
    return _create(
      dir,
      certFile,
      keyFile,
      commonName: commonName,
      regenerated: certExists || keyExists,
    );
  }

  static Future<List<int>> _readOrThrow(
    File file,
    Future<List<int>> Function(File file) read,
  ) async {
    try {
      return await read(file);
    } on FileSystemException catch (error) {
      throw CertificateUnreadableException(file, error);
    }
  }

  /// Null when the bytes are not a usable pair. Everything here works on bytes already in memory,
  /// so any failure is a content problem, never I/O.
  static CertificateBundle? _parse(List<int> certBytes, List<int> keyBytes) {
    try {
      final bundle = CertificateBundle(
        certificatePem: utf8.decode(certBytes),
        privateKeyPem: utf8.decode(keyBytes),
      );
      // BoringSSL refuses a key that does not belong to the certificate here.
      bundle.toSecurityContext();
      X509Utils.x509CertificateFromPem(bundle.certificatePem);
      bundle.sha256;
      return bundle;
    } on FormatException {
      return null;
    } on TlsException {
      return null;
    } on ArgumentError {
      return null;
    } on Object {
      // basic_utils throws assorted errors (StateError, TypeError, RangeError) on malformed
      // ASN.1. The input is in memory, so this is still "content is broken".
      return null;
    }
  }

  static Future<CertificateBundle> _create(
    Directory dir,
    File certFile,
    File keyFile, {
    required String commonName,
    required bool regenerated,
  }) async {
    final pair = CryptoUtils.generateRSAKeyPair();
    final privateKey = pair.privateKey as RSAPrivateKey;
    final publicKey = pair.publicKey as RSAPublicKey;
    final csr = X509Utils.generateRsaCsrPem(
      {'CN': commonName},
      privateKey,
      publicKey,
    );
    final certificatePem = X509Utils.generateSelfSignedCertificate(
      privateKey,
      csr,
      3650,
    );
    final privateKeyPem = CryptoUtils.encodeRSAPrivateKeyToPemPkcs1(privateKey);
    await dir.create(recursive: true);
    // Both temp files are complete on disk before either replaces the old pair. A crash between
    // the two renames leaves a mismatched pair, which the next load detects and replaces.
    final keyTemp = File('${keyFile.path}.tmp');
    final certTemp = File('${certFile.path}.tmp');
    await keyTemp.writeAsString(privateKeyPem, flush: true);
    await _restrictToOwner(keyTemp);
    await certTemp.writeAsString(certificatePem, flush: true);
    await keyTemp.rename(keyFile.path);
    await certTemp.rename(certFile.path);
    return CertificateBundle(
      certificatePem: certificatePem,
      privateKeyPem: privateKeyPem,
      regenerated: regenerated,
    );
  }

  /// Best effort: `chmod 600` where available; on Windows the config dir ACLs apply.
  static Future<void> _restrictToOwner(File file) async {
    if (Platform.isWindows) return;
    try {
      await Process.run('chmod', ['600', file.path]);
    } on ProcessException {
      // chmod unavailable; leave default permissions.
    }
  }

  static List<int> _derOf(String pem) {
    final body = pem
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('-----'))
        .join();
    return base64.decode(body);
  }
}

/// The certificate or key exists but could not be read (locked, no permission). Nothing was
/// changed; try again once the other program lets go of the file.
class CertificateUnreadableException implements Exception {
  const CertificateUnreadableException(this.file, this.cause);

  final File file;
  final FileSystemException cause;

  @override
  String toString() =>
      'CertificateUnreadableException: cannot read ${file.path} ($cause)';
}
