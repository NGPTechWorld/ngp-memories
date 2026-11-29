import 'dart:convert';
import 'dart:io';

import 'package:memories_core/memories_core.dart';
import 'package:shelf/shelf.dart';

/// True for "no space left" on Linux/macOS (28) and Windows (39, 112).
bool isDiskFull(FileSystemException error) => isDiskFullError(error);

Response jsonError(int status, String code, String message) => Response(
  status,
  body: jsonEncode(ApiError(code: code, message: message).toMap()),
  headers: {'content-type': 'application/json'},
);

/// Turns anything a route did not handle into the `{code, message}` error contract: a full disk is
/// `507 disk_full`, everything else `500 internal_error` without leaking the exception text.
Middleware errorMiddleware() =>
    (inner) => (request) async {
      try {
        return await inner(request);
      } on HijackException {
        rethrow;
      } on FileSystemException catch (error) {
        if (isDiskFull(error)) {
          return jsonError(507, 'disk_full', 'The laptop disk is full.');
        }
        return _internal();
      } on Object {
        return _internal();
      }
    };

Response _internal() =>
    jsonError(500, 'internal_error', 'Something went wrong on the laptop.');
