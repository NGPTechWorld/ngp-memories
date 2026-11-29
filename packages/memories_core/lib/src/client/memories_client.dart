import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../model/media_item.dart';
import '../protocol/constants.dart';
import '../protocol/dto.dart';
import '../protocol/qr_payload.dart';
import '../util/local_network.dart';
import 'exceptions.dart';

/// Talks to one paired laptop over HTTPS, trusting only the certificate whose SHA-256 came from
/// the QR code.
class MemoriesClient {
  MemoriesClient({
    required Uri baseUri,
    required String certSha256,
    String? deviceToken,
    Duration connectTimeout = const Duration(seconds: 5),
    Duration receiveTimeout = const Duration(seconds: 30),
    Future<List<InternetAddress>> Function(String host)? lookup,
  }) : _host = baseUri.host,
       _lookup = lookup ?? InternetAddress.lookup,
       _dio = Dio(
         BaseOptions(
           baseUrl: baseUri.toString(),
           connectTimeout: connectTimeout,
           receiveTimeout: receiveTimeout,
           headers: {
             if (deviceToken != null) 'authorization': 'Bearer $deviceToken',
           },
           validateStatus: (status) => status != null && status < 300,
         ),
       ) {
    bool pinned(X509Certificate? certificate) =>
        certificate != null &&
        sha256.convert(certificate.der).toString() == certSha256;
    _dio.httpClientAdapter = IOHttpClientAdapter(
      // No trusted roots: every certificate goes through badCertificateCallback during the
      // handshake, so nothing is sent to a certificate that is not the pinned one.
      createHttpClient: () =>
          HttpClient(context: SecurityContext(withTrustedRoots: false))
            ..badCertificateCallback = (cert, host, port) {
              final ok = pinned(cert);
              if (!ok) _pinRejections++;
              return ok;
            },
      validateCertificate: (cert, host, port) => pinned(cert),
    );
  }

  final Dio _dio;
  final String _host;
  final Future<List<InternetAddress>> Function(String host) _lookup;

  /// Checked once, before the first request: every address the host resolves to must be on the
  /// local network (the app only ever talks to your own computer on your own network).
  Future<void>? _localCheck;

  /// Only ever grows. Each request compares it with its own snapshot, so concurrent requests
  /// cannot clear each other's evidence of a rejected certificate.
  int _pinRejections = 0;

  static Future<(MemoriesClient, PairResponse)> pair(
    QrPayload payload, {
    required String deviceName,
    required String platform,
  }) async {
    final anonymous = MemoriesClient(
      baseUri: payload.baseUri,
      certSha256: payload.certSha256,
    );
    try {
      final response = await anonymous._send(
        () => anonymous._dio.post<Map<String, Object?>>(
          '$kApiPrefix/pair',
          data: PairRequest(
            pairingToken: payload.pairingToken,
            deviceName: deviceName,
            platform: platform,
          ).toMap(),
        ),
      );
      final paired = anonymous._parse(response, PairResponse.fromMap);
      final client = MemoriesClient(
        baseUri: payload.baseUri,
        certSha256: payload.certSha256,
        deviceToken: paired.deviceToken,
      );
      return (client, paired);
    } finally {
      anonymous.close();
    }
  }

  Future<PingResponse> ping() async {
    final response = await _send(
      () => _dio.get<Map<String, Object?>>('$kApiPrefix/ping'),
    );
    return _parse(response, PingResponse.fromMap);
  }

  /// Sends the full current list. [permissionLimited]: see [InventoryRequest.permissionLimited];
  /// leaving it out keeps the old wire format.
  Future<InventoryResponse> putInventory(
    List<MediaItem> items, {
    bool? permissionLimited,
  }) async {
    final response = await _send(
      () => _dio.put<Map<String, Object?>>(
        '$kApiPrefix/inventory',
        data: InventoryRequest(
          items: items,
          permissionLimited: permissionLimited,
        ).toMap(),
      ),
    );
    return _parse(response, InventoryResponse.fromMap);
  }

  Future<BlobStatus> blobStatus(String sha256) async {
    final response = await _send(
      () => _dio.get<Map<String, Object?>>('$kApiPrefix/blobs/$sha256'),
    );
    return _parse(response, BlobStatus.fromMap);
  }

  Future<BlobStatus> uploadChunk({
    required String sha256,
    required int offset,
    required int totalLength,
    required List<int> bytes,
  }) async {
    final response = await _send(
      () => _dio.patch<Map<String, Object?>>(
        '$kApiPrefix/blobs/$sha256',
        data: Stream<List<int>>.value(bytes),
        options: Options(
          headers: {
            Headers.contentTypeHeader: 'application/octet-stream',
            Headers.contentLengthHeader: bytes.length,
            'upload-offset': offset,
            'upload-length': totalLength,
          },
        ),
      ),
    );
    return _parse(response, BlobStatus.fromMap);
  }

  Future<LibraryResponse> library() async {
    final response = await _send(
      () => _dio.get<Map<String, Object?>>('$kApiPrefix/library'),
    );
    return _parse(response, LibraryResponse.fromMap);
  }

  Future<Stream<List<int>>> downloadContent(
    String sha256, {
    int fromByte = 0,
  }) async {
    final response = await _send(
      () => _dio.get<ResponseBody>(
        '$kApiPrefix/blobs/$sha256/content',
        options: Options(
          responseType: ResponseType.stream,
          headers: {if (fromByte > 0) 'range': 'bytes=$fromByte-'},
        ),
      ),
    );
    if (fromByte > 0) {
      final contentRange = response.headers.value('content-range');
      if (response.statusCode != 206 ||
          contentRange == null ||
          !contentRange.startsWith('bytes $fromByte-')) {
        // Close the body so the connection is not left streaming a full file.
        await response.data!.stream.listen((_) {}).cancel();
        throw MemoriesApiException(
          response.statusCode ?? 0,
          'bad_range',
          'Expected a partial response starting at byte $fromByte.',
        );
      }
    }
    return response.data!.stream.handleError(
      (Object error) =>
          throw LaptopUnreachableException('Download interrupted: $error'),
    );
  }

  void close() => _dio.close(force: true);

  Future<void> _ensureLocal() async {
    final literal = InternetAddress.tryParse(_host);
    final List<InternetAddress> addresses;
    if (literal != null) {
      addresses = [literal];
    } else {
      try {
        addresses = await _lookup(_host);
      } on SocketException catch (error) {
        throw LaptopUnreachableException(error.message);
      }
    }
    if (addresses.isEmpty || !addresses.every(isLocalNetworkAddress)) {
      throw const NotLocalNetworkException();
    }
  }

  Future<Response<T>> _send<T>(Future<Response<T>> Function() request) async {
    final check = _localCheck ??= _ensureLocal();
    try {
      await check;
    } on Object {
      // A failed lookup may succeed later (Wi-Fi back); a non-local answer is checked again too.
      _localCheck = null;
      rethrow;
    }
    final rejectionsBefore = _pinRejections;
    try {
      return await request();
    } on DioException catch (error) {
      throw await _translate(error, _pinRejections != rejectionsBefore);
    }
  }

  /// A 2xx body that does not have the expected shape is the laptop's bug, not a crash here.
  T _parse<T>(
    Response<Map<String, Object?>> response,
    T Function(Map<String, Object?>) fromMap,
  ) {
    try {
      return fromMap(response.data!);
    } on Object catch (error) {
      if (error is! TypeError && error is! FormatException) rethrow;
      throw MemoriesApiException(
        response.statusCode ?? 0,
        'bad_response',
        'The laptop sent an unexpected answer.',
      );
    }
  }

  Future<MemoriesException> _translate(
    DioException error,
    bool pinRejected,
  ) async {
    if (error.type == DioExceptionType.badCertificate ||
        (error.error is HandshakeException && pinRejected)) {
      return const CertificateMismatchException();
    }
    final response = error.response;
    if (response == null) {
      return LaptopUnreachableException(error.message ?? error.type.name);
    }
    final body = await _errorBody(response.data);
    final rawCode = body['code'];
    final code = rawCode is String ? rawCode : 'unknown';
    final rawMessage = body['message'];
    final received = body['received_bytes'];
    return switch (response.statusCode) {
      401 => const UnauthorizedException(),
      403 when code == 'pairing_token_invalid' =>
        const PairingRejectedException(),
      409 when code == 'offset_mismatch' && received is int =>
        OffsetMismatchException(received),
      _ => MemoriesApiException(
        response.statusCode ?? 0,
        code,
        rawMessage is String ? rawMessage : '',
      ),
    };
  }

  /// The `{code, message}` map of an error response, also for streamed downloads.
  static Future<Map<String, Object?>> _errorBody(Object? data) async {
    if (data is Map<String, Object?>) return data;
    if (data is! ResponseBody) return const {};
    try {
      final bytes = <int>[];
      await for (final chunk in data.stream) {
        bytes.addAll(chunk);
        if (bytes.length > 64 * 1024) return const {};
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      return decoded is Map<String, Object?> ? decoded : const {};
    } on Object {
      return const {};
    }
  }
}
