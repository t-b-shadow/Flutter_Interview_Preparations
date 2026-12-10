import 'dart:convert';
import 'dart:io';

import 'package:field_ops_capstone/features/work_orders/data/http_work_order_sync_transport.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order_draft.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'posts operation and idempotency key, then validates acceptance',
    () async {
      late _CapturedRequest captured;
      final server = await _startServer((request) async {
        captured = request;
        return _WireResponse(
          statusCode: HttpStatus.ok,
          body: jsonEncode({'operationId': 'note-op-1', 'outcome': 'accepted'}),
        );
      });
      addTearDown(server.close);

      final transport = _transport(server.endpoint);
      addTearDown(transport.close);

      final response = await transport.submit(
        _noteOperation('note-op-1'),
        idempotencyKey: 'note-op-1',
      );

      expect(response.outcome, WorkOrderSyncOutcome.accepted);
      expect(captured.method, 'POST');
      expect(captured.authorization, 'Bearer synthetic-test-token');
      expect(captured.idempotencyKey, 'note-op-1');
      expect(captured.json, {
        'operationId': 'note-op-1',
        'workOrderId': 'WO-1042',
        'operationType': 'save_note',
        'payload': {'note': 'Synthetic note'},
      });
    },
  );

  test(
    'serializes checklist operations using the documented wire shape',
    () async {
      late _CapturedRequest captured;
      final server = await _startServer((request) async {
        captured = request;
        return _WireResponse(
          statusCode: HttpStatus.tooManyRequests,
          body: jsonEncode({
            'operationId': 'check-op-1',
            'outcome': 'retryable',
            'reasonCode': 'rate_limited',
          }),
        );
      });
      addTearDown(server.close);

      final transport = _transport(server.endpoint);
      addTearDown(transport.close);
      final response = await transport.submit(
        _checklistOperation('check-op-1'),
        idempotencyKey: 'check-op-1',
      );

      expect(response.outcome, WorkOrderSyncOutcome.retryableFailure);
      expect(response.reasonCode, 'rate_limited');
      expect(captured.json, {
        'operationId': 'check-op-1',
        'workOrderId': 'WO-1042',
        'operationType': 'set_checklist_item',
        'payload': {'itemId': 'visual-inspection', 'isComplete': true},
      });
    },
  );

  test(
    'maps a checklist conflict with an authoritative server value',
    () async {
      final server = await _startServer((request) async {
        return _WireResponse(
          statusCode: HttpStatus.conflict,
          body: jsonEncode({
            'operationId': 'check-conflict',
            'outcome': 'needs_attention',
            'reasonCode': 'assignment_changed',
            'serverIsComplete': false,
          }),
        );
      });
      addTearDown(server.close);
      final transport = _transport(server.endpoint);
      addTearDown(transport.close);

      final response = await transport.submit(
        _checklistOperation('check-conflict'),
        idempotencyKey: 'check-conflict',
      );

      expect(response.outcome, WorkOrderSyncOutcome.needsAttention);
      expect(response.reasonCode, 'assignment_changed');
      expect(response.serverChecklistValue, isFalse);
    },
  );

  test('maps malformed server checklist values to unknown', () async {
    final server = await _startServer((request) async {
      return _WireResponse(
        statusCode: HttpStatus.conflict,
        body: jsonEncode({
          'operationId': 'bad-check-conflict',
          'outcome': 'needs_attention',
          'serverIsComplete': 'false',
        }),
      );
    });
    addTearDown(server.close);
    final transport = _transport(server.endpoint);
    addTearDown(transport.close);

    final response = await transport.submit(
      _checklistOperation('bad-check-conflict'),
      idempotencyKey: 'bad-check-conflict',
    );

    expect(response.outcome, WorkOrderSyncOutcome.outcomeUnknown);
    expect(response.reasonCode, 'invalid_server_response');
  });

  test(
    'retries a duplicate idempotency key as one logical server effect',
    () async {
      final responsesByKey = <String, String>{};
      var logicalEffects = 0;
      final server = await _startServer((request) async {
        final key = request.idempotencyKey!;
        final body = responsesByKey.putIfAbsent(key, () {
          logicalEffects++;
          return jsonEncode({'operationId': key, 'outcome': 'accepted'});
        });
        return _WireResponse(statusCode: HttpStatus.ok, body: body);
      });
      addTearDown(server.close);
      final transport = _transport(server.endpoint);
      addTearDown(transport.close);

      final first = await transport.submit(
        _noteOperation('deduplicated-operation'),
        idempotencyKey: 'deduplicated-operation',
      );
      final replay = await transport.submit(
        _noteOperation('deduplicated-operation'),
        idempotencyKey: 'deduplicated-operation',
      );

      expect(first.outcome, WorkOrderSyncOutcome.accepted);
      expect(replay.outcome, WorkOrderSyncOutcome.accepted);
      expect(server.requestCount, 2);
      expect(logicalEffects, 1);
    },
  );

  test('does not accept a mismatched operation id', () async {
    final server = await _startServer((request) async {
      return _WireResponse(
        statusCode: HttpStatus.ok,
        body: jsonEncode({
          'operationId': 'different-operation',
          'outcome': 'accepted',
        }),
      );
    });
    addTearDown(server.close);
    final transport = _transport(server.endpoint);
    addTearDown(transport.close);

    final response = await transport.submit(
      _noteOperation('expected-operation'),
      idempotencyKey: 'expected-operation',
    );

    expect(response.outcome, WorkOrderSyncOutcome.outcomeUnknown);
    expect(response.reasonCode, 'operation_id_mismatch');
  });

  test('does not accept an accepted body on a non-2xx response', () async {
    final server = await _startServer((request) async {
      return _WireResponse(
        statusCode: HttpStatus.internalServerError,
        body: jsonEncode({
          'operationId': 'server-error-op',
          'outcome': 'accepted',
        }),
      );
    });
    addTearDown(server.close);
    final transport = _transport(server.endpoint);
    addTearDown(transport.close);

    final response = await transport.submit(
      _noteOperation('server-error-op'),
      idempotencyKey: 'server-error-op',
    );

    expect(response.outcome, WorkOrderSyncOutcome.outcomeUnknown);
    expect(response.reasonCode, 'ambiguous_http_status');
  });

  test('does not forward credentials through an HTTP redirect', () async {
    final server = await _startServer((request) async {
      return _WireResponse(
        statusCode: HttpStatus.found,
        body: jsonEncode({'operationId': 'redirect-op', 'outcome': 'accepted'}),
        location: '/redirect-target',
      );
    });
    addTearDown(server.close);
    final transport = _transport(server.endpoint);
    addTearDown(transport.close);

    final response = await transport.submit(
      _noteOperation('redirect-op'),
      idempotencyKey: 'redirect-op',
    );

    expect(response.outcome, WorkOrderSyncOutcome.outcomeUnknown);
    expect(response.reasonCode, 'ambiguous_http_status');
    expect(server.requestCount, 1);
  });

  test(
    'maps safe permanent rejection codes and sanitizes invalid codes',
    () async {
      final server = await _startServer((request) async {
        return _WireResponse(
          statusCode: HttpStatus.conflict,
          body: jsonEncode({
            'operationId': 'rejected-op',
            'outcome': 'needs_attention',
            'reasonCode': 'Assignment changed: WO-1042',
          }),
        );
      });
      addTearDown(server.close);
      final transport = _transport(server.endpoint);
      addTearDown(transport.close);

      final response = await transport.submit(
        _noteOperation('rejected-op'),
        idempotencyKey: 'rejected-op',
      );

      expect(response.outcome, WorkOrderSyncOutcome.needsAttention);
      expect(response.reasonCode, 'server_rejected_operation');
    },
  );

  test('maps malformed and oversized response bodies to unknown', () async {
    final malformedServer = await _startServer((request) async {
      return const _WireResponse(statusCode: HttpStatus.ok, body: 'not-json');
    });
    addTearDown(malformedServer.close);
    final malformedTransport = _transport(malformedServer.endpoint);
    addTearDown(malformedTransport.close);
    final malformedResponse = await malformedTransport.submit(
      _noteOperation('malformed-op'),
      idempotencyKey: 'malformed-op',
    );
    expect(malformedResponse.outcome, WorkOrderSyncOutcome.outcomeUnknown);
    expect(malformedResponse.reasonCode, 'invalid_server_response');

    final oversizedServer = await _startServer((request) async {
      return _WireResponse(statusCode: HttpStatus.ok, body: 'x' * (65 * 1024));
    });
    addTearDown(oversizedServer.close);
    final oversizedTransport = _transport(oversizedServer.endpoint);
    addTearDown(oversizedTransport.close);
    final oversizedResponse = await oversizedTransport.submit(
      _noteOperation('oversized-op'),
      idempotencyKey: 'oversized-op',
    );
    expect(oversizedResponse.outcome, WorkOrderSyncOutcome.outcomeUnknown);
    expect(oversizedResponse.reasonCode, 'transport_outcome_unknown');
  });

  test('missing credentials is retryable and sends no request', () async {
    final server = await _startServer((request) async {
      return const _WireResponse(statusCode: HttpStatus.ok, body: '{}');
    });
    addTearDown(server.close);
    final transport = HttpWorkOrderSyncTransport(
      operationsEndpoint: server.endpoint,
      accessTokenProvider: () async => null,
    );
    addTearDown(transport.close);

    final response = await transport.submit(
      _noteOperation('no-token'),
      idempotencyKey: 'no-token',
    );

    expect(response.outcome, WorkOrderSyncOutcome.retryableFailure);
    expect(response.reasonCode, 'authentication_required');
    expect(server.requestCount, 0);
  });

  test('rejects non-HTTPS endpoints outside loopback', () {
    expect(
      () => HttpWorkOrderSyncTransport(
        operationsEndpoint: Uri.parse('http://api.example.invalid/operations'),
        accessTokenProvider: () async => 'unused',
      ),
      throwsArgumentError,
    );
  });
}

HttpWorkOrderSyncTransport _transport(Uri endpoint) =>
    HttpWorkOrderSyncTransport(
      operationsEndpoint: endpoint,
      accessTokenProvider: () async => 'synthetic-test-token',
    );

PendingWorkOrderOperation _noteOperation(String id) =>
    PendingWorkOrderOperation(
      operationId: id,
      workOrderId: 'WO-1042',
      operationType: WorkOrderOperationType.saveNote,
      attemptCount: 0,
      createdAt: DateTime.utc(2026),
      note: 'Synthetic note',
    );

PendingWorkOrderOperation _checklistOperation(String id) =>
    PendingWorkOrderOperation(
      operationId: id,
      workOrderId: 'WO-1042',
      operationType: WorkOrderOperationType.setChecklistItem,
      attemptCount: 0,
      createdAt: DateTime.utc(2026),
      checklistItemId: 'visual-inspection',
      isComplete: true,
    );

Future<_LocalTestServer> _startServer(
  Future<_WireResponse> Function(_CapturedRequest request) respond,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final endpoint = Uri(
    scheme: 'http',
    host: server.address.address,
    port: server.port,
    path: '/v1/work-order-operations',
  );
  final requestCounter = _RequestCounter();

  server.listen((request) async {
    requestCounter.value++;
    final body = await utf8.decoder.bind(request).join();
    final captured = _CapturedRequest(
      method: request.method,
      authorization: request.headers.value(HttpHeaders.authorizationHeader),
      idempotencyKey: request.headers.value('Idempotency-Key'),
      json: jsonDecode(body) as Map<String, dynamic>,
    );
    final wireResponse = await respond(captured);
    request.response
      ..statusCode = wireResponse.statusCode
      ..headers.contentType = ContentType.json;
    if (wireResponse.location case final location?) {
      request.response.headers.set(HttpHeaders.locationHeader, location);
    }
    request.response.write(wireResponse.body);
    await request.response.close();
  });

  return _LocalTestServer(
    server: server,
    endpoint: endpoint,
    requestCounter: requestCounter,
  );
}

class _LocalTestServer {
  const _LocalTestServer({
    required this.server,
    required this.endpoint,
    required this._requestCounter,
  });

  final HttpServer server;
  final Uri endpoint;
  final _RequestCounter _requestCounter;

  int get requestCount => _requestCounter.value;

  Future<void> close() => server.close(force: true);
}

class _RequestCounter {
  int value = 0;
}

class _CapturedRequest {
  const _CapturedRequest({
    required this.method,
    required this.authorization,
    required this.idempotencyKey,
    required this.json,
  });

  final String method;
  final String? authorization;
  final String? idempotencyKey;
  final Map<String, dynamic> json;
}

class _WireResponse {
  const _WireResponse({
    required this.statusCode,
    required this.body,
    this.location,
  });

  final int statusCode;
  final String body;
  final String? location;
}
