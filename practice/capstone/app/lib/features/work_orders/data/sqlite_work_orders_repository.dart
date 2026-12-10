import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart' as sqflite;

import '../domain/work_order.dart';
import '../domain/work_order_draft.dart';
import '../domain/work_order_sync.dart';
import '../domain/work_orders_repository.dart';

class SqliteWorkOrdersRepository
    implements WorkOrdersRepository, WorkOrderSyncStore {
  SqliteWorkOrdersRepository._({
    required this._database,
    required this._accountScopeId,
    required this._operationIdFactory,
  });

  static const int schemaVersion = 5;
  static const String _tableName = 'work_orders';
  static const String _draftsTableName = 'work_order_drafts';
  static const String _checklistAnswersTableName = 'checklist_answers';
  static const String _outboxTableName = 'outbox';

  final sqflite.Database _database;
  final String _accountScopeId;
  final String Function() _operationIdFactory;

  static Future<SqliteWorkOrdersRepository> open({
    required String accountScopeId,
    String? databasePath,
    sqflite.DatabaseFactory? databaseFactory,
    String Function()? operationIdFactory,
  }) async {
    if (accountScopeId.trim().isEmpty) {
      throw ArgumentError.value(accountScopeId, 'accountScopeId');
    }

    final factory = databaseFactory ?? sqflite.databaseFactory;
    final path =
        databasePath ??
        '${await sqflite.getDatabasesPath()}${Platform.pathSeparator}field_ops.db';
    final database = await factory.openDatabase(
      path,
      options: sqflite.OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
        onDowngrade: (database, oldVersion, newVersion) async {
          throw StateError(
            'Database downgrade from $oldVersion to $newVersion is not supported.',
          );
        },
      ),
    );

    return SqliteWorkOrdersRepository._(
      database: database,
      accountScopeId: accountScopeId,
      operationIdFactory: operationIdFactory ?? _generateOperationId,
    );
  }

  @override
  Future<List<WorkOrder>> getAssignedWorkOrders() async {
    final rows = await _database.query(
      _tableName,
      where: 'account_scope_id = ?',
      whereArgs: [_accountScopeId],
      orderBy: 'position ASC, id ASC',
    );

    return rows.map(_workOrderFromRow).toList(growable: false);
  }

  @override
  Future<WorkOrderDraft?> getDraft(String workOrderId) async {
    final rows = await _database.query(
      _draftsTableName,
      where: 'account_scope_id = ? AND work_order_id = ?',
      whereArgs: [_accountScopeId, workOrderId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _draftFromRow(rows.single);
  }

  @override
  Future<WorkOrderDraft> saveNoteDraft({
    required String workOrderId,
    required String note,
  }) {
    _validateIdentifier(workOrderId, 'workOrderId');

    final now = DateTime.now().toUtc();
    final timestamp = now.millisecondsSinceEpoch;
    final payload = jsonEncode({'note': note});

    return _database.transaction((transaction) async {
      final pendingRows = await transaction.query(
        _outboxTableName,
        columns: ['operation_id', 'created_at'],
        where: '''
          account_scope_id = ? AND work_order_id = ?
          AND operation_type = ? AND status = ?
        ''',
        whereArgs: [_accountScopeId, workOrderId, 'save_note', 'pending'],
        orderBy: 'created_at ASC',
        limit: 1,
      );

      final existingOperation = pendingRows.isEmpty ? null : pendingRows.single;
      final operationId = existingOperation == null
          ? _newOperationId()
          : existingOperation['operation_id']! as String;
      final createdAt = existingOperation == null
          ? timestamp
          : existingOperation['created_at']! as int;

      await transaction.insert(_draftsTableName, {
        'account_scope_id': _accountScopeId,
        'work_order_id': workOrderId,
        'note': note,
        'sync_state': DraftSyncState.pendingSync.name,
        'operation_id': operationId,
        'updated_at': timestamp,
      }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);

      final outboxValues = {'payload_json': payload, 'status': 'pending'};
      if (existingOperation == null) {
        await transaction.insert(_outboxTableName, {
          'operation_id': operationId,
          'account_scope_id': _accountScopeId,
          'work_order_id': workOrderId,
          'operation_type': 'save_note',
          ...outboxValues,
          'attempt_count': 0,
          'created_at': createdAt,
        });
      } else {
        await transaction.update(
          _outboxTableName,
          outboxValues,
          where: 'operation_id = ? AND account_scope_id = ?',
          whereArgs: [operationId, _accountScopeId],
        );
      }

      return WorkOrderDraft(
        workOrderId: workOrderId,
        note: note,
        operationId: operationId,
        syncState: DraftSyncState.pendingSync,
        updatedAt: now,
      );
    });
  }

  @override
  Future<Map<String, bool>> getChecklistAnswers(String workOrderId) async {
    final rows = await _database.query(
      _checklistAnswersTableName,
      columns: ['item_id', 'is_complete'],
      where: 'account_scope_id = ? AND work_order_id = ?',
      whereArgs: [_accountScopeId, workOrderId],
    );

    return Map.fromEntries(
      rows.map(
        (row) => MapEntry(
          row['item_id']! as String,
          row['is_complete']! as int == 1,
        ),
      ),
    );
  }

  @override
  Future<void> setChecklistItemCompletion({
    required String workOrderId,
    required String itemId,
    required bool isComplete,
  }) {
    _validateIdentifier(workOrderId, 'workOrderId');
    _validateIdentifier(itemId, 'itemId');

    final timestamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    final payload = jsonEncode({'isComplete': isComplete});

    return _database.transaction((transaction) async {
      final pendingRows = await transaction.query(
        _outboxTableName,
        columns: ['operation_id', 'created_at'],
        where: '''
          account_scope_id = ? AND work_order_id = ? AND entity_id = ?
          AND operation_type = ? AND status = ?
        ''',
        whereArgs: [
          _accountScopeId,
          workOrderId,
          itemId,
          'set_checklist_item',
          'pending',
        ],
        orderBy: 'created_at ASC',
        limit: 1,
      );

      final existingOperation = pendingRows.isEmpty ? null : pendingRows.single;
      final operationId = existingOperation == null
          ? _newOperationId()
          : existingOperation['operation_id']! as String;
      final createdAt = existingOperation == null
          ? timestamp
          : existingOperation['created_at']! as int;

      await transaction.insert(
        _checklistAnswersTableName,
        {
          'account_scope_id': _accountScopeId,
          'work_order_id': workOrderId,
          'item_id': itemId,
          'is_complete': isComplete ? 1 : 0,
          'operation_id': operationId,
          'updated_at': timestamp,
        },
        conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
      );

      final outboxValues = {'payload_json': payload, 'status': 'pending'};
      if (existingOperation == null) {
        await transaction.insert(_outboxTableName, {
          'operation_id': operationId,
          'account_scope_id': _accountScopeId,
          'work_order_id': workOrderId,
          'operation_type': 'set_checklist_item',
          'entity_id': itemId,
          ...outboxValues,
          'attempt_count': 0,
          'created_at': createdAt,
        });
      } else {
        await transaction.update(
          _outboxTableName,
          outboxValues,
          where: 'operation_id = ? AND account_scope_id = ?',
          whereArgs: [operationId, _accountScopeId],
        );
      }
    });
  }

  @override
  Future<List<PendingWorkOrderOperation>> getPendingOperations() async {
    final rows = await _database.query(
      _outboxTableName,
      where: 'account_scope_id = ? AND status IN (?, ?)',
      whereArgs: [_accountScopeId, 'pending', 'outcome_unknown'],
      orderBy: 'created_at ASC, operation_id ASC',
    );

    return rows.map(_pendingOperationFromRow).toList(growable: false);
  }

  @override
  Future<void> recordAttemptStarted(String operationId) async {
    _validateIdentifier(operationId, 'operationId');
    final changedRows = await _database.rawUpdate(
      '''
      UPDATE $_outboxTableName
      SET attempt_count = attempt_count + 1
      WHERE operation_id = ? AND account_scope_id = ?
        AND status IN (?, ?)
      ''',
      [operationId, _accountScopeId, 'pending', 'outcome_unknown'],
    );
    if (changedRows != 1) {
      throw StateError('The work-order operation is no longer eligible.');
    }
  }

  @override
  Future<void> recordOutcome(
    String operationId,
    WorkOrderSyncResponse response,
  ) {
    _validateIdentifier(operationId, 'operationId');

    return _database.transaction((transaction) async {
      final rows = await transaction.query(
        _outboxTableName,
        columns: ['operation_type', 'work_order_id'],
        where: '''
          operation_id = ? AND account_scope_id = ?
          AND status IN (?, ?)
        ''',
        whereArgs: [operationId, _accountScopeId, 'pending', 'outcome_unknown'],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('The work-order operation is no longer eligible.');
      }

      final operationType = rows.single['operation_type']! as String;
      final workOrderId = rows.single['work_order_id']! as String;
      final status = switch (response.outcome) {
        WorkOrderSyncOutcome.accepted => 'accepted',
        WorkOrderSyncOutcome.retryableFailure => 'pending',
        WorkOrderSyncOutcome.outcomeUnknown => 'outcome_unknown',
        WorkOrderSyncOutcome.needsAttention => 'needs_attention',
      };
      final changedRows = await transaction.update(
        _outboxTableName,
        {'status': status, 'reason_code': response.reasonCode},
        where: '''
          operation_id = ? AND account_scope_id = ?
          AND status IN (?, ?)
        ''',
        whereArgs: [operationId, _accountScopeId, 'pending', 'outcome_unknown'],
      );
      if (changedRows != 1) {
        throw StateError('The work-order operation changed while syncing.');
      }

      if (operationType == 'save_note') {
        final syncState = switch (response.outcome) {
          WorkOrderSyncOutcome.accepted => DraftSyncState.accepted,
          WorkOrderSyncOutcome.retryableFailure => DraftSyncState.pendingSync,
          WorkOrderSyncOutcome.outcomeUnknown => DraftSyncState.outcomeUnknown,
          WorkOrderSyncOutcome.needsAttention => DraftSyncState.needsAttention,
        };
        await transaction.update(
          _draftsTableName,
          {'sync_state': syncState.name},
          where: '''
            account_scope_id = ? AND work_order_id = ? AND operation_id = ?
          ''',
          whereArgs: [_accountScopeId, workOrderId, operationId],
        );
      }
    });
  }

  Future<void> replaceCachedWorkOrders(List<WorkOrder> workOrders) async {
    final ids = workOrders.map((workOrder) => workOrder.id).toSet();
    if (ids.length != workOrders.length) {
      throw ArgumentError('Cached work-order IDs must be unique.');
    }

    final cachedAt = DateTime.now().millisecondsSinceEpoch;
    await _database.transaction((transaction) async {
      await transaction.delete(
        _tableName,
        where: 'account_scope_id = ?',
        whereArgs: [_accountScopeId],
      );

      final batch = transaction.batch();
      for (var index = 0; index < workOrders.length; index++) {
        batch.insert(_tableName, {
          'account_scope_id': _accountScopeId,
          ..._rowFromWorkOrder(workOrders[index]),
          'position': index,
          'cached_at': cachedAt,
        });
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> seedDemoDataIfEmpty(List<WorkOrder> demoWorkOrders) async {
    final rows = await _database.rawQuery(
      'SELECT COUNT(*) AS count FROM $_tableName WHERE account_scope_id = ?',
      [_accountScopeId],
    );
    final count = rows.single['count'] as int;
    if (count == 0 && demoWorkOrders.isNotEmpty) {
      await replaceCachedWorkOrders(demoWorkOrders);
    }
  }

  Future<void> close() => _database.close();

  String _newOperationId() {
    final operationId = _operationIdFactory();
    if (operationId.trim().isEmpty) {
      throw StateError('The operation ID factory returned an empty ID.');
    }
    return operationId;
  }

  static Future<void> _onCreate(sqflite.Database database, int version) async {
    await database.execute('''
      CREATE TABLE $_tableName (
        account_scope_id TEXT NOT NULL,
        id TEXT NOT NULL,
        title TEXT NOT NULL,
        site TEXT NOT NULL,
        status TEXT NOT NULL,
        position INTEGER NOT NULL,
        cached_at INTEGER NOT NULL,
        checklist_json TEXT NOT NULL,
        PRIMARY KEY (account_scope_id, id)
      )
    ''');
    await database.execute('''
      CREATE INDEX work_orders_scope_position
      ON $_tableName (account_scope_id, position)
    ''');
    await _createDraftTables(
      database,
      includeChecklist: true,
      includeSyncOutcome: true,
    );
  }

  static Future<void> _onUpgrade(
    sqflite.Database database,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2 && newVersion >= 2) {
      await database.execute('''
        ALTER TABLE $_tableName
        ADD COLUMN cached_at INTEGER NOT NULL DEFAULT 0
      ''');
    }
    if (oldVersion < 3 && newVersion >= 3) {
      await _createDraftTables(
        database,
        includeChecklist: false,
        includeSyncOutcome: false,
      );
    }
    if (oldVersion < 4 && newVersion >= 4) {
      await database.execute('''
        ALTER TABLE $_tableName
        ADD COLUMN checklist_json TEXT NOT NULL DEFAULT '[]'
      ''');
      await database.execute(
        'ALTER TABLE $_outboxTableName ADD COLUMN entity_id TEXT',
      );
      await _createChecklistAnswersTable(database);
      await database.execute('''
        CREATE UNIQUE INDEX outbox_one_pending_checklist_item
        ON $_outboxTableName (account_scope_id, work_order_id, entity_id)
        WHERE status = 'pending' AND operation_type = 'set_checklist_item'
      ''');
    }
    if (oldVersion < 5 && newVersion >= 5) {
      await database.execute(
        'ALTER TABLE $_outboxTableName ADD COLUMN reason_code TEXT',
      );
    }
  }

  static Future<void> _createDraftTables(
    sqflite.Database database, {
    required bool includeChecklist,
    required bool includeSyncOutcome,
  }) async {
    await database.execute('''
      CREATE TABLE $_draftsTableName (
        account_scope_id TEXT NOT NULL,
        work_order_id TEXT NOT NULL,
        note TEXT NOT NULL,
        sync_state TEXT NOT NULL,
        operation_id TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (account_scope_id, work_order_id)
      )
    ''');
    await database.execute('''
      CREATE TABLE $_outboxTableName (
        operation_id TEXT PRIMARY KEY,
        account_scope_id TEXT NOT NULL,
        work_order_id TEXT NOT NULL,
        operation_type TEXT NOT NULL,
        ${includeChecklist ? 'entity_id TEXT,' : ''}
        ${includeSyncOutcome ? 'reason_code TEXT,' : ''}
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL,
        attempt_count INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');
    await database.execute('''
      CREATE INDEX outbox_scope_status_created
      ON $_outboxTableName (account_scope_id, status, created_at)
    ''');
    await database.execute('''
      CREATE UNIQUE INDEX outbox_one_pending_note_per_work_order
      ON $_outboxTableName (account_scope_id, work_order_id, operation_type)
      WHERE status = 'pending' AND operation_type = 'save_note'
    ''');
    if (includeChecklist) {
      await _createChecklistAnswersTable(database);
      await database.execute('''
        CREATE UNIQUE INDEX outbox_one_pending_checklist_item
        ON $_outboxTableName (account_scope_id, work_order_id, entity_id)
        WHERE status = 'pending' AND operation_type = 'set_checklist_item'
      ''');
    }
  }

  static Future<void> _createChecklistAnswersTable(
    sqflite.Database database,
  ) async {
    await database.execute('''
      CREATE TABLE $_checklistAnswersTableName (
        account_scope_id TEXT NOT NULL,
        work_order_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        is_complete INTEGER NOT NULL CHECK (is_complete IN (0, 1)),
        operation_id TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (account_scope_id, work_order_id, item_id)
      )
    ''');
  }

  static WorkOrder _workOrderFromRow(Map<String, Object?> row) {
    final statusName = row['status']! as String;
    final status = WorkOrderStatus.values.firstWhere(
      (value) => value.name == statusName,
      orElse: () => throw FormatException(
        'Unsupported cached work-order status: $statusName',
      ),
    );
    final checklist = _checklistFromJson(row['checklist_json']! as String);

    return WorkOrder(
      id: row['id']! as String,
      title: row['title']! as String,
      site: row['site']! as String,
      status: status,
      checklist: checklist,
    );
  }

  static WorkOrderDraft _draftFromRow(Map<String, Object?> row) {
    final syncStateName = row['sync_state']! as String;
    final syncState = DraftSyncState.values.firstWhere(
      (value) => value.name == syncStateName,
      orElse: () => throw FormatException(
        'Unsupported work-order draft state: $syncStateName',
      ),
    );

    return WorkOrderDraft(
      workOrderId: row['work_order_id']! as String,
      note: row['note']! as String,
      operationId: row['operation_id']! as String,
      syncState: syncState,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        row['updated_at']! as int,
        isUtc: true,
      ),
    );
  }

  static PendingWorkOrderOperation _pendingOperationFromRow(
    Map<String, Object?> row,
  ) {
    final decodedPayload = jsonDecode(row['payload_json']! as String);
    if (decodedPayload is! Map<String, dynamic>) {
      throw const FormatException('Unsupported work-order outbox payload.');
    }

    final operationType = row['operation_type']! as String;
    final operationId = row['operation_id']! as String;
    final workOrderId = row['work_order_id']! as String;
    final attemptCount = row['attempt_count']! as int;
    final status = switch (row['status']! as String) {
      'pending' => WorkOrderOperationStatus.pending,
      'outcome_unknown' => WorkOrderOperationStatus.outcomeUnknown,
      'accepted' => WorkOrderOperationStatus.accepted,
      'needs_attention' => WorkOrderOperationStatus.needsAttention,
      final value => throw FormatException(
        'Unsupported work-order operation status: $value',
      ),
    };
    final reasonCode = row['reason_code'] as String?;
    final createdAt = DateTime.fromMillisecondsSinceEpoch(
      row['created_at']! as int,
      isUtc: true,
    );

    switch (operationType) {
      case 'save_note':
        final note = decodedPayload['note'];
        if (note is! String) {
          throw const FormatException('Invalid note outbox payload.');
        }
        return PendingWorkOrderOperation(
          operationId: operationId,
          workOrderId: workOrderId,
          operationType: WorkOrderOperationType.saveNote,
          attemptCount: attemptCount,
          createdAt: createdAt,
          status: status,
          reasonCode: reasonCode,
          note: note,
        );
      case 'set_checklist_item':
        final itemId = row['entity_id'];
        final isComplete = decodedPayload['isComplete'];
        if (itemId is! String || itemId.isEmpty || isComplete is! bool) {
          throw const FormatException('Invalid checklist outbox payload.');
        }
        return PendingWorkOrderOperation(
          operationId: operationId,
          workOrderId: workOrderId,
          operationType: WorkOrderOperationType.setChecklistItem,
          attemptCount: attemptCount,
          createdAt: createdAt,
          status: status,
          reasonCode: reasonCode,
          checklistItemId: itemId,
          isComplete: isComplete,
        );
      default:
        throw FormatException('Unsupported outbox operation: $operationType');
    }
  }

  static List<ChecklistItem> _checklistFromJson(String json) {
    final decoded = jsonDecode(json);
    if (decoded is! List) {
      throw const FormatException('Invalid work-order checklist cache.');
    }
    return decoded
        .map((item) {
          if (item is! Map<String, dynamic> ||
              item['id'] is! String ||
              item['label'] is! String) {
            throw const FormatException('Invalid work-order checklist item.');
          }
          return ChecklistItem(
            id: item['id']! as String,
            label: item['label']! as String,
          );
        })
        .toList(growable: false);
  }

  static Map<String, Object?> _rowFromWorkOrder(WorkOrder workOrder) => {
    'id': workOrder.id,
    'title': workOrder.title,
    'site': workOrder.site,
    'status': workOrder.status.name,
    'checklist_json': jsonEncode(
      workOrder.checklist
          .map((item) => {'id': item.id, 'label': item.label})
          .toList(growable: false),
    ),
  };

  static void _validateIdentifier(String value, String name) {
    if (value.trim().isEmpty) throw ArgumentError.value(value, name);
  }
}

String _generateOperationId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0F) | 0x40;
  bytes[8] = (bytes[8] & 0x3F) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
      '${hex.substring(20)}';
}
