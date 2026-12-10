import 'dart:convert';
import 'dart:io';

import 'package:field_ops_capstone/features/attachments/attachment.dart';
import 'package:field_ops_capstone/features/attachments/http_resumable_attachment_transport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'speaks the resumable upload contract with scoped auth and byte ranges',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var serverOffset = 0;
      final seenRanges = <String?>[];
      final seenTokens = <String?>[];
      final seenKeys = <String?>[];
      server.listen((request) async {
        seenTokens.add(request.headers.value(HttpHeaders.authorizationHeader));
        seenKeys.add(request.headers.value('Idempotency-Key'));
        final body = await utf8.decoder.bind(request).join();
        if (request.method == 'POST' && request.uri.path == '/v1/uploads') {
          final metadata = jsonDecode(body) as Map<String, dynamic>;
          expect(metadata['attachmentId'], 'attachment-1');
          expect(metadata['sizeBytes'], 6);
          _respond(request, HttpStatus.created, {
            'uploadId': 'upload-session-1',
            'offset': serverOffset,
          });
        } else if (request.method == 'GET' &&
            request.uri.path == '/v1/uploads/upload-session-1/status') {
          _respond(request, HttpStatus.ok, {'offset': serverOffset});
        } else if (request.method == 'PUT' &&
            request.uri.path == '/v1/uploads/upload-session-1') {
          final range = request.headers.value(HttpHeaders.contentRangeHeader);
          seenRanges.add(range);
          final match = RegExp(
            r'^bytes (\d+)-(\d+)/(\d+)$',
          ).firstMatch(range ?? '');
          expect(match, isNotNull);
          final start = int.parse(match!.group(1)!);
          final end = int.parse(match.group(2)!);
          serverOffset = end + 1;
          _respond(request, HttpStatus.ok, {'nextOffset': serverOffset});
          expect(start, isNot(lessThan(0)));
        } else if (request.method == 'POST' &&
            request.uri.path == '/v1/uploads/upload-session-1/complete') {
          _respond(request, HttpStatus.ok, {
            'remoteAttachmentId': 'remote-attachment-1',
          });
        } else {
          _respond(request, HttpStatus.notFound, {'error': 'not_found'});
        }
      });
      addTearDown(() => server.close(force: true));

      final transport = HttpResumableAttachmentTransport(
        uploadsEndpoint: Uri(
          scheme: 'http',
          host: server.address.address,
          port: server.port,
          path: '/v1/uploads',
        ),
        accessTokenProvider: () async => 'synthetic-upload-token',
      );
      addTearDown(transport.close);
      final attachment = WorkOrderAttachment(
        id: 'attachment-1',
        workOrderId: 'WO-1042',
        localPath: 'synthetic-local-path',
        contentType: 'image/jpeg',
        sizeBytes: 6,
        uploadState: AttachmentUploadState.local,
        uploadedBytes: 0,
        createdAt: DateTime.utc(2026),
      );

      final session = await transport.begin(attachment);
      expect(session.sessionId, 'upload-session-1');
      expect(session.uploadedBytes, 0);
      expect(await transport.getUploadedBytes(session.sessionId), 0);
      expect(
        await transport.uploadChunk(
          sessionId: session.sessionId,
          startOffset: 0,
          totalBytes: 6,
          bytes: [1, 2, 3, 4],
        ),
        4,
      );
      expect(
        await transport.uploadChunk(
          sessionId: session.sessionId,
          startOffset: 4,
          totalBytes: 6,
          bytes: [5, 6],
        ),
        6,
      );
      expect(
        await transport.complete(session.sessionId),
        'remote-attachment-1',
      );

      expect(seenRanges, ['bytes 0-3/6', 'bytes 4-5/6']);
      expect(seenTokens, everyElement('Bearer synthetic-upload-token'));
      expect(seenKeys.first, 'attachment-1');
      expect(seenKeys.skip(1), everyElement(isNull));
    },
  );

  test('rejects insecure non-loopback upload endpoints', () {
    expect(
      () => HttpResumableAttachmentTransport(
        uploadsEndpoint: Uri.parse('http://uploads.example.invalid/v1/uploads'),
        accessTokenProvider: () async => 'unused',
      ),
      throwsArgumentError,
    );
  });
}

Future<void> _respond(
  HttpRequest request,
  int statusCode,
  Map<String, Object?> body,
) async {
  request.response
    ..statusCode = statusCode
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
  await request.response.close();
}
