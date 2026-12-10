import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'attachment.dart';
import 'resumable_attachment_upload.dart';

/// HTTP adapter for the synthetic resumable-upload contract described in the
/// capstone guide. It requires both an endpoint and an account-bound token
/// provider; it contains no default URL, credentials, or content logging.
class HttpResumableAttachmentTransport implements ResumableAttachmentTransport {
  HttpResumableAttachmentTransport({
    required this.uploadsEndpoint,
    required this.accessTokenProvider,
    HttpClient? client,
    this.requestTimeout = const Duration(seconds: 30),
  }) : _client = client ?? HttpClient(),
       _ownsClient = client == null {
    if (!uploadsEndpoint.isAbsolute ||
        uploadsEndpoint.host.isEmpty ||
        uploadsEndpoint.userInfo.isNotEmpty ||
        uploadsEndpoint.hasQuery ||
        uploadsEndpoint.hasFragment ||
        (uploadsEndpoint.scheme != 'https' &&
            !_isLoopback(uploadsEndpoint.host))) {
      throw ArgumentError.value(
        uploadsEndpoint,
        'uploadsEndpoint',
        'Use an absolute HTTPS endpoint (HTTP is allowed only on loopback).',
      );
    }
    if (requestTimeout <= Duration.zero) {
      throw ArgumentError.value(requestTimeout, 'requestTimeout');
    }
  }

  final Uri uploadsEndpoint;
  final Future<String?> Function() accessTokenProvider;
  final Duration requestTimeout;
  final HttpClient _client;
  final bool _ownsClient;

  static const int _maximumResponseBytes = 64 * 1024;

  @override
  Future<AttachmentUploadSession> begin(WorkOrderAttachment attachment) async {
    final response = await _send(
      method: 'POST',
      uri: uploadsEndpoint,
      idempotencyKey: attachment.id,
      body: jsonEncode({
        'attachmentId': attachment.id,
        'workOrderId': attachment.workOrderId,
        'contentType': attachment.contentType,
        'sizeBytes': attachment.sizeBytes,
      }),
      contentType: 'application/json; charset=utf-8',
    );
    final uploadId = response['uploadId'];
    final offset = response['offset'];
    if (uploadId is! String || uploadId.isEmpty || offset is! int) {
      throw const AttachmentTransportException('invalid_upload_session');
    }
    return AttachmentUploadSession(sessionId: uploadId, uploadedBytes: offset);
  }

  @override
  Future<int> getUploadedBytes(String sessionId) async {
    final response = await _send(
      method: 'GET',
      uri: _sessionUri(sessionId, 'status'),
    );
    final offset = response['offset'];
    if (offset is! int) {
      throw const AttachmentTransportException('invalid_upload_offset');
    }
    return offset;
  }

  @override
  Future<int> uploadChunk({
    required String sessionId,
    required int startOffset,
    required int totalBytes,
    required List<int> bytes,
  }) async {
    if (bytes.isEmpty || startOffset < 0 || totalBytes <= startOffset) {
      throw ArgumentError('The upload chunk range is invalid.');
    }
    final endOffset = startOffset + bytes.length - 1;
    if (endOffset >= totalBytes) {
      throw ArgumentError('The upload chunk exceeds the attachment size.');
    }
    final response = await _send(
      method: 'PUT',
      uri: _sessionUri(sessionId),
      body: bytes,
      contentType: 'application/octet-stream',
      extraHeaders: {
        HttpHeaders.contentRangeHeader:
            'bytes $startOffset-$endOffset/$totalBytes',
      },
    );
    final nextOffset = response['nextOffset'];
    if (nextOffset is! int) {
      throw const AttachmentTransportException('invalid_upload_offset');
    }
    return nextOffset;
  }

  @override
  Future<String> complete(String sessionId) async {
    final response = await _send(
      method: 'POST',
      uri: _sessionUri(sessionId, 'complete'),
    );
    final attachmentId = response['remoteAttachmentId'];
    if (attachmentId is! String || attachmentId.isEmpty) {
      throw const AttachmentTransportException('invalid_remote_attachment_id');
    }
    return attachmentId;
  }

  void close({bool force = false}) {
    if (_ownsClient) _client.close(force: force);
  }

  Future<Map<String, dynamic>> _send({
    required String method,
    required Uri uri,
    String? idempotencyKey,
    Object? body,
    String? contentType,
    Map<String, String> extraHeaders = const {},
  }) async {
    final String? accessToken;
    try {
      accessToken = await accessTokenProvider().timeout(requestTimeout);
    } catch (_) {
      throw const AttachmentTransportException('credentials_unavailable');
    }
    if (accessToken == null || accessToken.trim().isEmpty) {
      throw const AttachmentTransportException('authentication_required');
    }

    try {
      final request = await _client
          .openUrl(method, uri)
          .timeout(requestTimeout);
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      if (contentType != null) {
        request.headers.contentType = ContentType.parse(contentType);
      }
      if (idempotencyKey != null) {
        request.headers.set('Idempotency-Key', idempotencyKey);
      }
      for (final entry in extraHeaders.entries) {
        request.headers.set(entry.key, entry.value);
      }
      if (body is String) {
        request.write(body);
      } else if (body is List<int>) {
        request.add(body);
      }

      final response = await request.close().timeout(requestTimeout);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(requestTimeout)) {
        if (bytes.length + chunk.length > _maximumResponseBytes) {
          throw const AttachmentTransportException('response_too_large');
        }
        bytes.add(chunk);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AttachmentTransportException(
          'upload_http_${response.statusCode}',
        );
      }
      final decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (decoded is! Map<String, dynamic>) {
        throw const AttachmentTransportException('invalid_upload_response');
      }
      return decoded;
    } on AttachmentTransportException {
      rethrow;
    } catch (_) {
      throw const AttachmentTransportException('upload_transport_unknown');
    }
  }

  Uri _sessionUri(String sessionId, [String? suffix]) {
    if (sessionId.trim().isEmpty) {
      throw ArgumentError.value(sessionId, 'sessionId');
    }
    final segments = [...uploadsEndpoint.pathSegments, sessionId];
    if (suffix != null) segments.add(suffix);
    return uploadsEndpoint.replace(pathSegments: segments);
  }

  static bool _isLoopback(String host) {
    if (host.toLowerCase() == 'localhost') return true;
    return InternetAddress.tryParse(host)?.isLoopback ?? false;
  }
}

class AttachmentTransportException implements Exception {
  const AttachmentTransportException(this.reasonCode);

  final String reasonCode;

  @override
  String toString() => 'AttachmentTransportException($reasonCode)';
}
