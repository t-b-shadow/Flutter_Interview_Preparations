import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart' as sqflite;

import '../../attachments/attachment.dart';
import '../../attachments/attachment_store.dart';
import '../domain/work_order.dart';
import '../domain/work_order_draft.dart';
import '../domain/work_order_sync.dart';
import '../domain/work_orders_repository.dart';

class SqliteWorkOrdersRepository
    implements
        WorkOrdersRepository,
        WorkOrderSyncStore,
        WorkOrderAttachmentStore {
  SqliteWorkOrdersRepository._({
    required this._database,
    required this._accountScopeId,
    required this._operationIdFactory,
  });

  static const int schemaVersion = 9;
  static const String _tableName = 'work_orders';
  static const String _draftsTableName = 'work_order_drafts';
  static const String _checklistAnswersTableName = 'checklist_answers';
  static const String _outboxTableName = 'outbox';
  static const String _syncLeasesTableName = 'sync_leases';
  static const String _attachmentsTableName = 'work_order_attachments';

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
        'sync_state': WorkOrderSyncState.pendingSync.name,
        'operation_id': operationId,
        'updated_at': timestamp,
      }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);

      final outboxValues = {
        'payload_json': payload,
        'status': 'pending',
        'next_attempt_at': null,
      };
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
        syncState: WorkOrderSyncState.pendingSync,
        updatedAt: now,
      );
    });
  }

  @override
  Future<Map<String, ChecklistAnswer>> getChecklistAnswers(
    String workOrderId,
  ) async {
    final rows = await _database.query(
      _checklistAnswersTableName,
      columns: [
        'item_id',
        'is_complete',
        'sync_state',
        'reason_code',
        'server_is_complete',
      ],
      where: 'account_scope_id = ? AND work_order_id = ?',
      whereArgs: [_accountScopeId, workOrderId],
    );

    return Map.fromEntries(
      rows.map((row) {
        final syncStateName = row['sync_state']! as String;
        final syncState = WorkOrderSyncState.values.firstWhere(
          (value) => value.name == syncStateName,
          orElse: () => throw FormatException(
            'Unsupported checklist answer state: $syncStateName',
          ),
        );
        return MapEntry(
          row['item_id']! as String,
          ChecklistAnswer(
            isComplete: row['is_complete']! as int == 1,
            syncState: syncState,
            reasonCode: row['reason_code'] as String?,
            serverIsComplete: switch (row['server_is_complete']) {
              null => null,
              final value => value as int == 1,
            },
          ),
        );
      }),
    );
  }

  @override
  Future<ChecklistAnswer> setChecklistItemCompletion({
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

      await transaction.insert(_checklistAnswersTableName, {
        'account_scope_id': _accountScopeId,
        'work_order_id': workOrderId,
        'item_id': itemId,
        'is_complete': isComplete ? 1 : 0,
        'sync_state': WorkOrderSyncState.pendingSync.name,
        'reason_code': null,
        'server_is_complete': null,
        'operation_id': operationId,
        'updated_at': timestamp,
      }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);

      final outboxValues = {
        'payload_json': payload,
        'status': 'pending',
        'next_attempt_at': null,
      };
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

      return ChecklistAnswer(
        isComplete: isComplete,
        syncState: WorkOrderSyncState.pendingSync,
      );
    });
  }

  @override
  Future<List<WorkOrderAttachment>> getAttachments(String workOrderId) async {
    final rows = await _database.query(
      _attachmentsTableName,
      where: 'account_scope_id = ? AND work_order_id = ?',
      whereArgs: [_accountScopeId, workOrderId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(_attachmentFromRow).toList(growable: false);
  }

  @override
  Future<List<WorkOrderAttachment>> getAllAttachments() async {
    final rows = await _database.query(
      _attachmentsTableName,
      where: 'account_scope_id = ?',
      whereArgs: [_accountScopeId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(_attachmentFromRow).toList(growable: false);
  }

  @override
  Future<WorkOrderAttachment?> getAttachment(String attachmentId) async {
    final rows = await _database.query(
      _attachmentsTableName,
      where: 'account_scope_id = ? AND id = ?',
      whereArgs: [_accountScopeId, attachmentId],
      limit: 1,
    );
    return rows.isEmpty ? null : _attachmentFromRow(rows.single);
  }

  @override
  Future<void> insertAttachment(WorkOrderAttachment attachment) async {
    _validateIdentifier(attachment.id, 'attachment.id');
    _validateIdentifier(attachment.workOrderId, 'attachment.workOrderId');
    if (attachment.sizeBytes <= 0 ||
        attachment.uploadedBytes < 0 ||
        attachment.uploadedBytes > attachment.sizeBytes) {
      throw ArgumentError('Attachment byte counts are invalid.');
    }
    await _database.insert(_attachmentsTableName, {
      'account_scope_id': _accountScopeId,
      ..._attachmentValues(attachment),
    });
  }

  @override
  Future<void> updateAttachment(WorkOrderAttachment attachment) async {
    _validateIdentifier(attachment.id, 'attachment.id');
    if (attachment.uploadedBytes < 0 ||
        attachment.uploadedBytes > attachment.sizeBytes) {
      throw ArgumentError('Attachment byte counts are invalid.');
    }
    final changedRows = await _database.update(
      _attachmentsTableName,
      _attachmentValues(attachment),
      where: 'account_scope_id = ? AND id = ?',
      whereArgs: [_accountScopeId, attachment.id],
    );
    if (changedRows != 1) {
      throw StateError('The attachment is no longer available.');
    }
  }

  @override
  Future<void> deleteAttachment(String attachmentId) async {
    _validateIdentifier(attachmentId, 'attachmentId');
    await _database.delete(
      _attachmentsTableName,
      where: 'account_scope_id = ? AND id = ?',
      whereArgs: [_accountScopeId, attachmentId],
    );
  }

  @override
  Future<void> clearAttachments() async {
    await _database.delete(
      _attachmentsTableName,
      where: 'account_scope_id = ?',
      whereArgs: [_accountScopeId],
    );
  }

  @override
  Future<bool> acquireSyncLease({
    required String ownerId,
    required DateTime now,
    required DateTime expiresAt,
  }) async {
    _validateIdentifier(ownerId, 'ownerId');
    if (!expiresAt.isAfter(now)) {
      throw ArgumentError('A sync lease expiry must be in the future.');
    }

    return _database.transaction((transaction) async {
      await transaction.rawInsert(
        '''
        INSERT INTO $_syncLeasesTableName (
          account_scope_id, owner_id, expires_at
        ) VALUES (?, ?, ?)
        ON CONFLICT(account_scope_id) DO UPDATE SET
          owner_id = excluded.owner_id,
          expires_at = excluded.expires_at
        WHERE $_syncLeasesTableName.expires_at <= ?
          OR $_syncLeasesTableName.owner_id = ?
        ''',
        [
          _accountScopeId,
          ownerId,
          expiresAt.toUtc().millisecondsSinceEpoch,
          now.toUtc().millisecondsSinceEpoch,
          ownerId,
        ],
      );
      final rows = await transaction.query(
        _syncLeasesTableName,
        columns: ['owner_id'],
        where: 'account_scope_id = ?',
        whereArgs: [_accountScopeId],
        limit: 1,
      );
      final acquired = rows.single['owner_id'] == ownerId;
      if (acquired) {
        await transaction.update(
          _outboxTableName,
          {
            'status': 'outcome_unknown',
            'reason_code': 'worker_interrupted',
            'next_attempt_at': null,
          },
          where: 'account_scope_id = ? AND status = ?',
          whereArgs: [_accountScopeId, 'sending'],
        );
      }
      return acquired;
    });
  }

  @override
  Future<void> releaseSyncLease(String ownerId) async {
    _validateIdentifier(ownerId, 'ownerId');
    await _database.delete(
      _syncLeasesTableName,
      where: 'account_scope_id = ? AND owner_id = ?',
      whereArgs: [_accountScopeId, ownerId],
    );
  }

  @override
  Future<ChecklistAnswer> useServerChecklistValue({
    required String workOrderId,
    required String itemId,
  }) {
    _validateIdentifier(workOrderId, 'workOrderId');
    _validateIdentifier(itemId, 'itemId');

    return _database.transaction((transaction) async {
      final rows = await transaction.query(
        _checklistAnswersTableName,
        columns: ['server_is_complete', 'operation_id'],
        where: '''
          account_scope_id = ? AND work_order_id = ? AND item_id = ?
          AND sync_state = ? AND server_is_complete IS NOT NULL
        ''',
        whereArgs: [
          _accountScopeId,
          workOrderId,
          itemId,
          WorkOrderSyncState.needsAttention.name,
        ],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('No server checklist value is available to use.');
      }

      final row = rows.single;
      final serverIsComplete = row['server_is_complete']! as int == 1;
      final operationId = row['operation_id']! as String;
      final changedRows = await transaction.update(
        _checklistAnswersTableName,
        {
          'is_complete': serverIsComplete ? 1 : 0,
          'sync_state': WorkOrderSyncState.accepted.name,
          'reason_code': null,
          'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        },
        where: '''
          account_scope_id = ? AND work_order_id = ? AND item_id = ?
          AND operation_id = ? AND sync_state = ?
        ''',
        whereArgs: [
          _accountScopeId,
          workOrderId,
          itemId,
          operationId,
          WorkOrderSyncState.needsAttention.name,
        ],
      );
      if (changedRows != 1) {
        throw StateError('The checklist answer changed during resolution.');
      }

      return ChecklistAnswer(
        isComplete: serverIsComplete,
        syncState: WorkOrderSyncState.accepted,
        serverIsComplete: serverIsComplete,
      );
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
  Future<void> recordAttemptStarted(String operationId, {DateTime? now}) async {
    _validateIdentifier(operationId, 'operationId');
    final changedRows = await _database.rawUpdate(
      '''
      UPDATE $_outboxTableName
      SET attempt_count = attempt_count + 1, status = 'sending'
      WHERE operation_id = ? AND account_scope_id = ?
        AND status IN (?, ?)
        AND (next_attempt_at IS NULL OR next_attempt_at <= ?)
      ''',
      [
        operationId,
        _accountScopeId,
        'pending',
        'outcome_unknown',
        (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch,
      ],
    );
    if (changedRows != 1) {
      throw StateError('The work-order operation is no longer eligible.');
    }
  }

  @override
  Future<void> recordOutcome(
    String operationId,
    WorkOrderSyncResponse response, {
    DateTime? retryAt,
  }) {
    _validateIdentifier(operationId, 'operationId');

    return _database.transaction((transaction) async {
      final rows = await transaction.query(
        _outboxTableName,
        columns: ['operation_type', 'work_order_id', 'entity_id'],
        where: '''
          operation_id = ? AND account_scope_id = ?
          AND status IN (?, ?, ?)
        ''',
        whereArgs: [
          operationId,
          _accountScopeId,
          'pending',
          'outcome_unknown',
          'sending',
        ],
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
        {
          'status': status,
          'reason_code': response.reasonCode,
          'next_attempt_at': retryAt?.toUtc().millisecondsSinceEpoch,
        },
        where: '''
          operation_id = ? AND account_scope_id = ?
          AND status IN (?, ?, ?)
        ''',
        whereArgs: [
          operationId,
          _accountScopeId,
          'pending',
          'outcome_unknown',
          'sending',
        ],
      );
      if (changedRows != 1) {
        throw StateError('The work-order operation changed while syncing.');
      }

      if (operationType == 'save_note') {
        final syncState = switch (response.outcome) {
          WorkOrderSyncOutcome.accepted => WorkOrderSyncState.accepted,
          WorkOrderSyncOutcome.retryableFailure =>
            WorkOrderSyncState.pendingSync,
          WorkOrderSyncOutcome.outcomeUnknown =>
            WorkOrderSyncState.outcomeUnknown,
          WorkOrderSyncOutcome.needsAttention =>
            WorkOrderSyncState.needsAttention,
        };
        await transaction.update(
          _draftsTableName,
          {'sync_state': syncState.name},
          where: '''
            account_scope_id = ? AND work_order_id = ? AND operation_id = ?
          ''',
          whereArgs: [_accountScopeId, workOrderId, operationId],
        );
      } else if (operationType == 'set_checklist_item') {
        final entityId = rows.single['entity_id']! as String;
        final syncState = switch (response.outcome) {
          WorkOrderSyncOutcome.accepted => WorkOrderSyncState.accepted,
          WorkOrderSyncOutcome.retryableFailure =>
            WorkOrderSyncState.pendingSync,
          WorkOrderSyncOutcome.outcomeUnknown =>
            WorkOrderSyncState.outcomeUnknown,
          WorkOrderSyncOutcome.needsAttention =>
            WorkOrderSyncState.needsAttention,
        };
        await transaction.update(
          _checklistAnswersTableName,
          {
            'sync_state': syncState.name,
            'reason_code': response.reasonCode,
            'server_is_complete': response.serverChecklistValue == null
                ? null
                : response.serverChecklistValue!
                ? 1
                : 0,
          },
          where: '''
            account_scope_id = ? AND work_order_id = ? AND item_id = ?
            AND operation_id = ?
          ''',
          whereArgs: [_accountScopeId, workOrderId, entityId, operationId],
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

  Future<void> mergeRemoteWorkOrders(List<WorkOrder> remoteWorkOrders) async {
    final ids = remoteWorkOrders.map((workOrder) => workOrder.id).toSet();
    if (ids.length != remoteWorkOrders.length) {
      throw ArgumentError('Remote work-order IDs must be unique.');
    }

    final cachedAt = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _database.transaction((transaction) async {
      final cachedRows = await transaction.query(
        _tableName,
        where: 'account_scope_id = ?',
        whereArgs: [_accountScopeId],
        orderBy: 'position ASC, id ASC',
      );
      final preservedRows = <Map<String, Object?>>[];
      for (final row in cachedRows) {
        final id = row['id']! as String;
        if (ids.contains(id)) continue;
        final hasLocalState = await _hasLocalWorkOrderState(transaction, id);
        if (hasLocalState) {
          preservedRows.add(row);
        } else {
          await transaction.delete(
            _tableName,
            where: 'account_scope_id = ? AND id = ?',
            whereArgs: [_accountScopeId, id],
          );
        }
      }

      final batch = transaction.batch();
      for (var index = 0; index < remoteWorkOrders.length; index++) {
        batch.insert(_tableName, {
          'account_scope_id': _accountScopeId,
          ..._rowFromWorkOrder(remoteWorkOrders[index]),
          'position': index,
          'cached_at': cachedAt,
        }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
      }
      for (var index = 0; index < preservedRows.length; index++) {
        batch.update(
          _tableName,
          {'position': remoteWorkOrders.length + index},
          where: 'account_scope_id = ? AND id = ?',
          whereArgs: [_accountScopeId, preservedRows[index]['id']],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<bool> _hasLocalWorkOrderState(
    sqflite.Transaction transaction,
    String workOrderId,
  ) async {
    for (final table in [
      _draftsTableName,
      _outboxTableName,
      _checklistAnswersTableName,
      _attachmentsTableName,
    ]) {
      final rows = await transaction.query(
        table,
        columns: ['work_order_id'],
        where: 'account_scope_id = ? AND work_order_id = ?',
        whereArgs: [_accountScopeId, workOrderId],
        limit: 1,
      );
      if (rows.isNotEmpty) return true;
    }
    return false;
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
    await _createSyncLeasesTable(database);
    await _createAttachmentsTable(database);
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
      await _createChecklistAnswersTable(database, includeSyncOutcome: false);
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
    if (oldVersion < 6 && newVersion >= 6) {
      await database.execute('''
        ALTER TABLE $_checklistAnswersTableName
        ADD COLUMN sync_state TEXT NOT NULL DEFAULT 'pendingSync'
      ''');
      await database.execute('''
        ALTER TABLE $_checklistAnswersTableName ADD COLUMN reason_code TEXT
      ''');
    }
    if (oldVersion < 7 && newVersion >= 7) {
      await database.execute('''
        ALTER TABLE $_outboxTableName ADD COLUMN next_attempt_at INTEGER
      ''');
      await _createSyncLeasesTable(database);
    }
    if (oldVersion < 8 && newVersion >= 8) {
      await database.execute('''
        ALTER TABLE $_checklistAnswersTableName
        ADD COLUMN server_is_complete INTEGER
        CHECK (server_is_complete IS NULL OR server_is_complete IN (0, 1))
      ''');
    }
    if (oldVersion < 9 && newVersion >= 9) {
      await _createAttachmentsTable(database);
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
        ${includeSyncOutcome ? 'next_attempt_at INTEGER,' : ''}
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
      await _createChecklistAnswersTable(
        database,
        includeSyncOutcome: includeSyncOutcome,
      );
      await database.execute('''
        CREATE UNIQUE INDEX outbox_one_pending_checklist_item
        ON $_outboxTableName (account_scope_id, work_order_id, entity_id)
        WHERE status = 'pending' AND operation_type = 'set_checklist_item'
      ''');
    }
  }

  static Future<void> _createAttachmentsTable(sqflite.Database database) async {
    await database.execute('''
      CREATE TABLE $_attachmentsTableName (
        account_scope_id TEXT NOT NULL,
        id TEXT NOT NULL,
        work_order_id TEXT NOT NULL,
        local_path TEXT NOT NULL,
        content_type TEXT NOT NULL,
        size_bytes INTEGER NOT NULL CHECK (size_bytes > 0),
        upload_state TEXT NOT NULL CHECK (
          upload_state IN ('local', 'uploading', 'uploaded')
        ),
        uploaded_bytes INTEGER NOT NULL CHECK (
          uploaded_bytes >= 0 AND uploaded_bytes <= size_bytes
        ),
        created_at INTEGER NOT NULL,
        upload_session_id TEXT,
        remote_attachment_id TEXT,
        PRIMARY KEY (account_scope_id, id)
      )
    ''');
    await database.execute('''
      CREATE INDEX work_order_attachments_scope_order
      ON $_attachmentsTableName (account_scope_id, work_order_id, created_at)
    ''');
  }

  static Future<void> _createSyncLeasesTable(sqflite.Database database) async {
    await database.execute('''
      CREATE TABLE $_syncLeasesTableName (
        account_scope_id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        expires_at INTEGER NOT NULL
      )
    ''');
  }

  static Future<void> _createChecklistAnswersTable(
    sqflite.Database database, {
    required bool includeSyncOutcome,
  }) async {
    await database.execute('''
      CREATE TABLE $_checklistAnswersTableName (
        account_scope_id TEXT NOT NULL,
        work_order_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        is_complete INTEGER NOT NULL CHECK (is_complete IN (0, 1)),
        ${includeSyncOutcome ? "sync_state TEXT NOT NULL DEFAULT 'pendingSync',\n        reason_code TEXT,\n        server_is_complete INTEGER CHECK (server_is_complete IS NULL OR server_is_complete IN (0, 1))," : ''}
        operation_id TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (account_scope_id, work_order_id, item_id)
      )
    ''');
  }

  static WorkOrderAttachment _attachmentFromRow(Map<String, Object?> row) {
    final stateName = row['upload_state']! as String;
    final uploadState = AttachmentUploadState.values.firstWhere(
      (value) => value.name == stateName,
      orElse: () => throw FormatException(
        'Unsupported attachment upload state: $stateName',
      ),
    );
    return WorkOrderAttachment(
      id: row['id']! as String,
      workOrderId: row['work_order_id']! as String,
      localPath: row['local_path']! as String,
      contentType: row['content_type']! as String,
      sizeBytes: row['size_bytes']! as int,
      uploadState: uploadState,
      uploadedBytes: row['uploaded_bytes']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        row['created_at']! as int,
        isUtc: true,
      ),
      uploadSessionId: row['upload_session_id'] as String?,
      remoteAttachmentId: row['remote_attachment_id'] as String?,
    );
  }

  static Map<String, Object?> _attachmentValues(
    WorkOrderAttachment attachment,
  ) => {
    'id': attachment.id,
    'work_order_id': attachment.workOrderId,
    'local_path': attachment.localPath,
    'content_type': attachment.contentType,
    'size_bytes': attachment.sizeBytes,
    'upload_state': attachment.uploadState.name,
    'uploaded_bytes': attachment.uploadedBytes,
    'created_at': attachment.createdAt.toUtc().millisecondsSinceEpoch,
    'upload_session_id': attachment.uploadSessionId,
    'remote_attachment_id': attachment.remoteAttachmentId,
  };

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
    final syncState = WorkOrderSyncState.values.firstWhere(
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
    final nextAttemptAtMillis = row['next_attempt_at'] as int?;
    final nextAttemptAt = nextAttemptAtMillis == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(nextAttemptAtMillis, isUtc: true);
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
          nextAttemptAt: nextAttemptAt,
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
          nextAttemptAt: nextAttemptAt,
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
