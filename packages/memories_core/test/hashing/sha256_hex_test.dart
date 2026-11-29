import 'dart:convert';
import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:test/test.dart';

void main() {
  const abcHash =
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

  test('hashes bytes as lowercase hex', () {
    expect(sha256OfBytes(utf8.encode('abc')), abcHash);
  });

  test('hashes a file by streaming it', () async {
    final dir = await Directory.systemTemp.createTemp('sha');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/abc.txt')..writeAsStringSync('abc');
    expect(await sha256OfFile(file), abcHash);
  });
}
