import 'dart:io';

import 'package:sqflite/sqflite.dart' as sqflite;

import '../domain/work_order.dart';
import '../domain/work_orders_repository.dart';

class SqliteWorkOrdersRepository implements WorkOrdersRepository {
  SqliteWorkOrdersRepository._({
    required this._database,
    required this._accountScopeId,
  });

  static const int schemaVersion = 2;
  static const String _tableName = 'work_orders';

  final sqflite.Database _database;
  final String _accountScopeId;

  static Future<SqliteWorkOrdersRepository> open({
    required String accountScopeId,
    String? databasePath,
    sqflite.DatabaseFactory? databaseFactory,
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
        PRIMARY KEY (account_scope_id, id)
      )
    ''');
    await database.execute('''
      CREATE INDEX work_orders_scope_position
      ON $_tableName (account_scope_id, position)
    ''');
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
  }

  static WorkOrder _workOrderFromRow(Map<String, Object?> row) {
    final statusName = row['status']! as String;
    final status = WorkOrderStatus.values.firstWhere(
      (value) => value.name == statusName,
      orElse: () => throw FormatException(
        'Unsupported cached work-order status: $statusName',
      ),
    );

    return WorkOrder(
      id: row['id']! as String,
      title: row['title']! as String,
      site: row['site']! as String,
      status: status,
    );
  }

  static Map<String, Object?> _rowFromWorkOrder(WorkOrder workOrder) => {
    'id': workOrder.id,
    'title': workOrder.title,
    'site': workOrder.site,
    'status': workOrder.status.name,
  };
}
