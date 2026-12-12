import 'dart:io';

import 'package:field_ops_capstone/features/work_orders/data/http_work_orders_api.dart';
import 'package:field_ops_capstone/features/work_orders/data/sqlite_work_orders_repository.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order.dart';
import 'package:field_ops_capstone/features/work_orders/domain/work_order_draft.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'remote merge updates and adds rows while retaining local state',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'fieldops_merge_',
      );
      addTearDown(() => directory.delete(recursive: true));
      var operationId = 0;
      final repository = await SqliteWorkOrdersRepository.open(
        accountScopeId: 'remote-account',
        databasePath: '${directory.path}${Platform.pathSeparator}cache.db',
        databaseFactory: databaseFactoryFfi,
        operationIdFactory: () => 'operation-${++operationId}',
      );
      addTearDown(repository.close);

      await repository.mergeRemoteWorkOrders([
        const WorkOrder(
          id: 'WO-LOCAL',
          title: 'Original title',
          site: 'Original site',
          status: WorkOrderStatus.assigned,
          checklist: [ChecklistItem(id: 'local-item', label: 'Original item')],
        ),
      ]);
      await repository.saveNoteDraft(
        workOrderId: 'WO-LOCAL',
        note: 'Keep this draft',
      );
      await repository.setChecklistItemCompletion(
        workOrderId: 'WO-LOCAL',
        itemId: 'local-item',
        isComplete: true,
      );

      final remote = HttpWorkOrdersApi.parseWorkOrdersJson('''
      [
        {
          "id": "WO-LOCAL",
          "title": "Updated title",
          "site": "Updated site",
          "status": "inProgress",
          "checklist": [{"id": "local-item", "label": "Updated item"}]
        },
        {
          "id": "WO-NEW",
          "title": "New assignment",
          "site": "East site",
          "status": "assigned",
          "checklist": []
        }
      ]
    ''');
      await repository.mergeRemoteWorkOrders(remote);

      final cached = await repository.getAssignedWorkOrders();
      expect(cached.map((workOrder) => workOrder.id), ['WO-LOCAL', 'WO-NEW']);
      expect(cached.first.title, 'Updated title');
      expect(cached.first.checklist.single.label, 'Updated item');
      expect((await repository.getDraft('WO-LOCAL'))?.note, 'Keep this draft');
      expect(
        (await repository.getChecklistAnswers('WO-LOCAL'))['local-item'],
        const ChecklistAnswer(
          isComplete: true,
          syncState: WorkOrderSyncState.pendingSync,
        ),
      );
      expect(await repository.getPendingOperations(), hasLength(2));
    },
  );

  test(
    'keeps a cached work order absent remotely when it has pending work',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'fieldops_pending_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final repository = await SqliteWorkOrdersRepository.open(
        accountScopeId: 'pending-account',
        databasePath: '${directory.path}${Platform.pathSeparator}cache.db',
        databaseFactory: databaseFactoryFfi,
        operationIdFactory: () => 'pending-operation',
      );
      addTearDown(repository.close);

      await repository.mergeRemoteWorkOrders([
        const WorkOrder(
          id: 'WO-PENDING',
          title: 'Locally edited assignment',
          site: 'Local site',
          status: WorkOrderStatus.assigned,
        ),
      ]);
      await repository.saveNoteDraft(
        workOrderId: 'WO-PENDING',
        note: 'Outbox item',
      );
      await repository.mergeRemoteWorkOrders(const []);

      expect(
        (await repository.getAssignedWorkOrders()).single.id,
        'WO-PENDING',
      );
      expect(await repository.getPendingOperations(), hasLength(1));
    },
  );
}
