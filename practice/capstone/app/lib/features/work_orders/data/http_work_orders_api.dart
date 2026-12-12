import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/work_order.dart';

class HttpWorkOrdersApi {
  HttpWorkOrdersApi({
    required this.workOrdersEndpoint,
    required this.accessTokenProvider,
    HttpClient? client,
    this.requestTimeout = const Duration(seconds: 20),
  }) : _client = client ?? HttpClient(),
       _ownsClient = client == null {
    if (!workOrdersEndpoint.isAbsolute ||
        workOrdersEndpoint.host.isEmpty ||
        workOrdersEndpoint.userInfo.isNotEmpty ||
        workOrdersEndpoint.hasQuery ||
        workOrdersEndpoint.hasFragment ||
        (workOrdersEndpoint.scheme != 'https' &&
            !_isLoopback(workOrdersEndpoint.host))) {
      throw ArgumentError.value(
        workOrdersEndpoint,
        'workOrdersEndpoint',
        'Use an absolute HTTPS endpoint (HTTP is allowed only on loopback).',
      );
    }
    if (requestTimeout <= Duration.zero) {
      throw ArgumentError.value(requestTimeout, 'requestTimeout');
    }
  }

  final Uri workOrdersEndpoint;
  final Future<String?> Function() accessTokenProvider;
  final HttpClient _client;
  final bool _ownsClient;
  final Duration requestTimeout;

  Future<List<WorkOrder>> fetchWorkOrders() async {
    final token = await accessTokenProvider().timeout(requestTimeout);
    if (token == null || token.trim().isEmpty) {
      throw const HttpWorkOrdersException('authentication_required');
    }
    try {
      final request = await _client
          .getUrl(workOrdersEndpoint)
          .timeout(requestTimeout);
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final response = await request.close().timeout(requestTimeout);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(requestTimeout)) {
        if (bytes.length + chunk.length > 1024 * 1024) {
          throw const HttpWorkOrdersException('response_too_large');
        }
        bytes.add(chunk);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpWorkOrdersException(
          'work_orders_http_${response.statusCode}',
        );
      }
      return parseWorkOrdersJson(utf8.decode(bytes.takeBytes()));
    } on HttpWorkOrdersException {
      rethrow;
    } catch (_) {
      throw const HttpWorkOrdersException('work_orders_transport_failed');
    }
  }

  void close({bool force = false}) {
    if (_ownsClient) _client.close(force: force);
  }

  static List<WorkOrder> parseWorkOrdersJson(String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw const FormatException('Invalid work-order response JSON.');
    }
    final Object? rawOrders = decoded is List
        ? decoded
        : decoded is Map<String, dynamic>
        ? decoded['workOrders']
        : null;
    if (rawOrders is! List) {
      throw const FormatException('Expected a work-order list.');
    }
    final orders = <WorkOrder>[];
    final ids = <String>{};
    for (final rawOrder in rawOrders) {
      if (rawOrder is! Map<String, dynamic>) {
        throw const FormatException('Invalid work-order item.');
      }
      final id = rawOrder['id'];
      final title = rawOrder['title'];
      final site = rawOrder['site'];
      final status = _parseStatus(rawOrder['status']);
      final rawChecklist = rawOrder['checklist'];
      if (id is! String ||
          id.trim().isEmpty ||
          title is! String ||
          title.trim().isEmpty ||
          site is! String ||
          site.trim().isEmpty ||
          rawChecklist is! List ||
          !ids.add(id)) {
        throw const FormatException('Invalid or duplicate work-order data.');
      }
      final checklist = <ChecklistItem>[];
      final checklistIds = <String>{};
      for (final rawItem in rawChecklist) {
        if (rawItem is! Map<String, dynamic>) {
          throw const FormatException('Invalid checklist item.');
        }
        final itemId = rawItem['id'];
        final label = rawItem['label'];
        if (itemId is! String ||
            itemId.trim().isEmpty ||
            label is! String ||
            label.trim().isEmpty ||
            !checklistIds.add(itemId)) {
          throw const FormatException('Invalid or duplicate checklist data.');
        }
        checklist.add(ChecklistItem(id: itemId, label: label));
      }
      orders.add(
        WorkOrder(
          id: id,
          title: title,
          site: site,
          status: status,
          checklist: List.unmodifiable(checklist),
        ),
      );
    }
    return List.unmodifiable(orders);
  }

  static WorkOrderStatus _parseStatus(Object? value) => switch (value) {
    'assigned' => WorkOrderStatus.assigned,
    'inProgress' || 'in_progress' => WorkOrderStatus.inProgress,
    'submitted' => WorkOrderStatus.submitted,
    _ => throw const FormatException('Unsupported work-order status.'),
  };

  static bool _isLoopback(String host) {
    if (host.toLowerCase() == 'localhost') return true;
    return InternetAddress.tryParse(host)?.isLoopback ?? false;
  }
}

class HttpWorkOrdersException implements Exception {
  const HttpWorkOrdersException(this.reasonCode);

  final String reasonCode;

  @override
  String toString() => 'HttpWorkOrdersException($reasonCode)';
}
