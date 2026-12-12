import 'dart:convert';
import 'dart:io';

import 'package:field_ops_capstone/features/work_orders/data/http_work_orders_api.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses remote work orders with checklist and status variants', () {
    final workOrders = HttpWorkOrdersApi.parseWorkOrdersJson(
      jsonEncode({
        'workOrders': [
          {
            'id': 'WO-1',
            'title': 'Inspect equipment',
            'site': 'North site',
            'status': 'in_progress',
            'checklist': [
              {'id': 'inspect', 'label': 'Inspect visually'},
            ],
          },
        ],
      }),
    );

    expect(workOrders, [
      const WorkOrder(
        id: 'WO-1',
        title: 'Inspect equipment',
        site: 'North site',
        status: WorkOrderStatus.inProgress,
        checklist: [ChecklistItem(id: 'inspect', label: 'Inspect visually')],
      ),
    ]);
  });

  test('rejects malformed and duplicate remote identifiers', () {
    expect(() => HttpWorkOrdersApi.parseWorkOrdersJson('[]'), returnsNormally);
    expect(
      () => HttpWorkOrdersApi.parseWorkOrdersJson(
        jsonEncode([
          {
            'id': 'WO-1',
            'title': 'First',
            'site': 'Site',
            'status': 'assigned',
            'checklist': [],
          },
          {
            'id': 'WO-1',
            'title': 'Duplicate',
            'site': 'Site',
            'status': 'assigned',
            'checklist': [],
          },
        ]),
      ),
      throwsFormatException,
    );
  });

  test('sends bearer token to the configured list endpoint', () async {
    late HttpHeaders requestHeaders;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requestHeaders = request.headers;
      request.response
        ..headers.contentType = ContentType.json
        ..write('[]');
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final api = HttpWorkOrdersApi(
      workOrdersEndpoint: Uri(
        scheme: 'http',
        host: server.address.address,
        port: server.port,
        path: '/v1/work-orders',
      ),
      accessTokenProvider: () async => 'opaque-token',
    );
    addTearDown(api.close);

    expect(await api.fetchWorkOrders(), isEmpty);
    expect(
      requestHeaders.value(HttpHeaders.authorizationHeader),
      'Bearer opaque-token',
    );
  });
}
