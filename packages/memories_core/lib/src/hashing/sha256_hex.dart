import 'dart:io';

import 'package:crypto/crypto.dart';

Future<String> sha256OfFile(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();

String sha256OfBytes(List<int> bytes) => sha256.convert(bytes).toString();
