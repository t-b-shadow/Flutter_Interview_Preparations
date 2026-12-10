import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/work_order_draft.dart';
import '../domain/work_order_sync.dart';

/// HTTP adapter for the FieldOps operation endpoint contract documented below.
///
/// This adapter deliberately requires an endpoint and token provider; it has no
/// default URL, credential, or logging of request/response content. Non-loopback
/// endpoints must use HTTPS. The capstone does not provide a real service.
class HttpWorkOrderSyncTransport implements WorkOrderSyncTransport {
  HttpWorkOrderSyncTransport({
    required this.operationsEndpoint,
    required this.accessTokenProvider,
    HttpClient? client,
    this.requestTimeout = const Duration(seconds: 20),
  }) : _client = client ?? HttpClient(),
       _ownsClient = client == null {
    if (!operationsEndpoint.isAbsolute ||
        operationsEndpoint.host.isEmpty ||
        operationsEndpoint.userInfo.isNotEmpty ||
        operationsEndpoint.hasFragment ||
        (operationsEndpoint.scheme != 'https' &&
            !_isLoopback(operationsEndpoint.host))) {
      throw ArgumentError.value(
        operationsEndpoint,
        'operationsEndpoint',
        'Use an absolute HTTPS endpoint (HTTP is allowed only on loopback).',
      );
    }
    if (requestTimeout <= Duration.zero) {
      throw ArgumentError.value(requestTimeout, 'requestTimeout');
    }
  }

  /// Expected POST response JSON:
  /// `{operationId, outcome, reasonCode?, serverIsComplete?}` where outcome is
  /// `accepted`, `retryable`, `unknown`, or `needs_attention`. A 2xx response with a
  /// matching operation ID is required before returning accepted. The server
  /// must deduplicate/reconcile repeated Idempotency-Key values.
  final Uri operationsEndpoint;
  final Future<String?> Function() accessTokenProvider;
  final Duration requestTimeout;
  final HttpClient _client;
  final bool _ownsClient;

  static const int _maxResponseBytes = 64 * 1024;
  static final RegExp _safeReasonCode = RegExp(r'^[a-zA-Z0-9_.-]{1,80}$');

  @override
  Future<WorkOrderSyncResponse> submit(
    PendingWorkOrderOperation operation, {
    required String idempotencyKey,
  }) async {
    if (idempotencyKey != operation.operationId || idempotencyKey.isEmpty) {
      return const WorkOrderSyncResponse.needsAttention(
        reasonCode: 'invalid_idempotency_key',
      );
    }

    final payload = _payloadFor(operation);
    if (payload == null) {
      return const WorkOrderSyncResponse.needsAttention(
        reasonCode: 'invalid_local_operation',
      );
    }

    String? accessToken;
    try {
      accessToken = await accessTokenProvider().timeout(requestTimeout);
    } catch (_) {
      return const WorkOrderSyncResponse.retryable(
        reasonCode: 'credentials_unavailable',
      );
    }
    if (accessToken == null || accessToken.trim().isEmpty) {
      return const WorkOrderSyncResponse.retryable(
        reasonCode: 'authentication_required',
      );
    }

    try {
      final request = await _client
          .postUrl(operationsEndpoint)
          .timeout(requestTimeout);
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8')
        ..set(HttpHeaders.authorizationHeader, 'Bearer $accessToken')
        ..set('Idempotency-Key', idempotencyKey);
      request.write(
        jsonEncode({
          'operationId': operation.operationId,
          'workOrderId': operation.workOrderId,
          'operationType': _operationTypeName(operation.operationType),
          'payload': payload,
        }),
      );

      final response = await request.close().timeout(requestTimeout);
      final responseBody = await _readResponseBody(
        response,
      ).timeout(requestTimeout);
      return _mapResponse(
        statusCode: response.statusCode,
        body: responseBody,
        expectedOperationId: operation.operationId,
      );
    } catch (_) {
      // Once request setup begins, an I/O failure cannot prove the server did
      // not commit the operation. Preserve identity and reconcile on retry.
      return const WorkOrderSyncResponse.unknown(
        reasonCode: 'transport_outcome_unknown',
      );
    }
  }

  void close({bool force = false}) {
    if (_ownsClient) _client.close(force: force);
  }

  static Map<String, Object?>? _payloadFor(
    PendingWorkOrderOperation operation,
  ) => switch (operation.operationType) {
    WorkOrderOperationType.saveNote =>
      operation.note == null ? null : {'note': operation.note},
    WorkOrderOperationType.setChecklistItem =>
      operation.checklistItemId == null || operation.isComplete == null
          ? null
          : {
              'itemId': operation.checklistItemId,
              'isComplete': operation.isComplete,
            },
  };

  static String _operationTypeName(WorkOrderOperationType type) =>
      switch (type) {
        WorkOrderOperationType.saveNote => 'save_note',
        WorkOrderOperationType.setChecklistItem => 'set_checklist_item',
      };

  static Future<String> _readResponseBody(HttpClientResponse response) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > _maxResponseBytes) {
        throw const FormatException('Sync response exceeded the size limit.');
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes());
  }

  static WorkOrderSyncResponse _mapResponse({
    required int statusCode,
    required String body,
    required String expectedOperationId,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return const WorkOrderSyncResponse.unknown(
        reasonCode: 'invalid_server_response',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      return const WorkOrderSyncResponse.unknown(
        reasonCode: 'invalid_server_response',
      );
    }
    if (decoded['operationId'] != expectedOperationId) {
      return const WorkOrderSyncResponse.unknown(
        reasonCode: 'operation_id_mismatch',
      );
    }

    final rawServerValue = decoded['serverIsComplete'];
    if (rawServerValue != null && rawServerValue is! bool) {
      return const WorkOrderSyncResponse.unknown(
        reasonCode: 'invalid_server_response',
      );
    }

    final reasonCode = _reasonCode(decoded['reasonCode']);
    return switch (decoded['outcome']) {
      'accepted' when statusCode >= 200 && statusCode < 300 =>
        const WorkOrderSyncResponse.accepted(),
      'accepted' => const WorkOrderSyncResponse.unknown(
        reasonCode: 'ambiguous_http_status',
      ),
      'retryable' => WorkOrderSyncResponse.retryable(
        reasonCode: reasonCode ?? 'retryable_server_failure',
      ),
      'unknown' => WorkOrderSyncResponse.unknown(
        reasonCode: reasonCode ?? 'server_outcome_unknown',
      ),
      'needs_attention' => WorkOrderSyncResponse.needsAttention(
        reasonCode: reasonCode ?? 'server_rejected_operation',
        serverChecklistValue: rawServerValue as bool?,
      ),
      _ => const WorkOrderSyncResponse.unknown(
        reasonCode: 'invalid_server_response',
      ),
    };
  }

  static String? _reasonCode(Object? value) {
    if (value is String && _safeReasonCode.hasMatch(value)) return value;
    return null;
  }

  static bool _isLoopback(String host) {
    if (host.toLowerCase() == 'localhost') return true;
    return InternetAddress.tryParse(host)?.isLoopback ?? false;
  }
}
