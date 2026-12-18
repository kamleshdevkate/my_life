import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../../features/money_management/models/money_transaction.dart';
import '../../features/money_management/models/person_activity.dart';
import '../../features/money_management/models/payment.dart';
import '../../features/todo/models/todo_task.dart';
import '../../features/diary/models/journal_entry.dart';

class AppDatabase {
  AppDatabase._();
  static final instance = AppDatabase._();
  static const schemaVersion = 4;
  Database? _database;
  String? _databaseFilePath;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final folder = await getDatabasesPath();
    _databaseFilePath ??= path.join(folder, 'mylife.db');
    final databaseFile = File(_databaseFilePath!);
    final safetyFile = File('${_databaseFilePath!}.restore-previous');

    // If the app was closed between the two atomic renames used during restore,
    // put the original database back before opening SQLite.
    if (!await databaseFile.exists() && await safetyFile.exists()) {
      await safetyFile.rename(databaseFile.path);
    }

    try {
      _database = await _openDatabaseAt(databaseFile.path);
    } catch (_) {
      if (!await safetyFile.exists()) rethrow;
      if (await databaseFile.exists()) await databaseFile.delete();
      await _deleteDatabaseSidecars(databaseFile.path);
      await safetyFile.rename(databaseFile.path);
      _database = await _openDatabaseAt(databaseFile.path);
    }
    if (await safetyFile.exists()) {
      try {
        await _validateDatabase(_database!);
        await safetyFile.delete();
      } catch (_) {
        await _database!.close();
        _database = null;
        if (await databaseFile.exists()) await databaseFile.delete();
        await _deleteDatabaseSidecars(databaseFile.path);
        await safetyFile.rename(databaseFile.path);
        _database = await _openDatabaseAt(databaseFile.path);
      }
    }
    return _database!;
  }

  Future<Database> _openDatabaseAt(String filePath, {bool readOnly = false}) =>
      openDatabase(
        filePath,
        version: schemaVersion,
        readOnly: readOnly,
        singleInstance: false,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE people (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL COLLATE NOCASE UNIQUE,
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE money_transactions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              person_id INTEGER NOT NULL,
              type TEXT NOT NULL CHECK(type IN ('lent', 'borrowed')),
              amount_paise INTEGER NOT NULL CHECK(amount_paise > 0),
              transaction_date TEXT NOT NULL,
              expected_return_date TEXT,
              description TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              FOREIGN KEY(person_id) REFERENCES people(id)
            )
          ''');
          await db.execute('''
            CREATE TABLE payments (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              transaction_id INTEGER NOT NULL,
              amount_paise INTEGER NOT NULL CHECK(amount_paise > 0),
              payment_date TEXT NOT NULL,
              notes TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL,
              FOREIGN KEY(transaction_id) REFERENCES money_transactions(id) ON DELETE CASCADE
            )
          ''');
          await db.execute(
            'CREATE INDEX payments_transaction_idx ON payments(transaction_id)',
          );
          await _createPasswordVaultTables(db);
          await _createTodoTasksTable(db);
          await _createJournalEntriesTable(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await _createPasswordVaultTables(db);
          if (oldVersion < 3) await _createTodoTasksTable(db);
          if (oldVersion < 4) await _createJournalEntriesTable(db);
        },
      );

  Future<void> _createPasswordVaultTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE password_vault_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        salt TEXT NOT NULL,
        verifier TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE password_vault_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        encrypted_payload TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createTodoTasksTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE todo_tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        due_at TEXT,
        priority TEXT NOT NULL DEFAULT 'normal' CHECK(priority IN ('low', 'normal', 'high')),
        reminder_enabled INTEGER NOT NULL DEFAULT 0 CHECK(reminder_enabled IN (0, 1)),
        completed INTEGER NOT NULL DEFAULT 0 CHECK(completed IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX todo_tasks_due_idx ON todo_tasks(completed, due_at)',
    );
  }

  Future<void> _createJournalEntriesTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE journal_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entry_date TEXT NOT NULL,
        content TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX journal_entries_date_idx ON journal_entries(entry_date DESC, id DESC)',
    );
  }

  /// Returns a standalone, consistent SQLite snapshot for a manual backup.
  /// SQLite's WAL is checkpointed and the connection is closed before copying.
  Future<Uint8List> createConsistentSnapshot() async {
    final db = await database;
    final checkpoint = await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    if (checkpoint.isNotEmpty && (checkpoint.first['busy'] as int? ?? 0) != 0) {
      throw StateError('The database is busy. Please try the backup again.');
    }
    final filePath = _databaseFilePath!;
    await db.close();
    _database = null;
    try {
      final bytes = await File(filePath).readAsBytes();
      await database; // Reopen the local database for normal app use.
      return bytes;
    } catch (_) {
      await database;
      rethrow;
    }
  }

  /// Validates a downloaded database, then atomically replaces the local file.
  /// The old file is retained until the restored database has passed checks.
  Future<void> restoreFromBackup(Uint8List bytes) async {
    final folder = await getDatabasesPath();
    _databaseFilePath ??= path.join(folder, 'mylife.db');
    final filePath = _databaseFilePath!;
    final stagedFile = File('$filePath.restore-stage');
    final safetyFile = File('$filePath.restore-previous');

    if (bytes.isEmpty) throw const FormatException('The backup file is empty.');
    if (await stagedFile.exists()) await stagedFile.delete();
    if (await safetyFile.exists()) {
      throw StateError('A previous restore recovery file already exists.');
    }
    await stagedFile.writeAsBytes(bytes, flush: true);

    try {
      // Open writable so older backups can run the same schema migration as
      // the on-device database before validation.
      final stagedDb = await _openDatabaseAt(stagedFile.path);
      try {
        await _validateDatabase(stagedDb);
      } finally {
        await stagedDb.close();
      }

      final currentDb = await database;
      final checkpoint = await currentDb.rawQuery(
        'PRAGMA wal_checkpoint(TRUNCATE)',
      );
      if (checkpoint.isNotEmpty &&
          (checkpoint.first['busy'] as int? ?? 0) != 0) {
        throw StateError('The local database is busy. Try restoring again.');
      }
      await currentDb.close();
      _database = null;
      await _deleteDatabaseSidecars(filePath);

      final currentFile = File(filePath);
      if (await currentFile.exists()) await currentFile.rename(safetyFile.path);
      try {
        await stagedFile.rename(filePath);
        _database = await _openDatabaseAt(filePath);
        await _validateDatabase(_database!);
        if (await safetyFile.exists()) await safetyFile.delete();
      } catch (_) {
        if (_database != null) {
          await _database!.close();
          _database = null;
        }
        final failedFile = File(filePath);
        if (await failedFile.exists()) await failedFile.delete();
        await _deleteDatabaseSidecars(filePath);
        if (await safetyFile.exists()) await safetyFile.rename(filePath);
        _database = await _openDatabaseAt(filePath);
        rethrow;
      }
    } finally {
      if (await stagedFile.exists()) await stagedFile.delete();
    }
  }

  Future<void> _validateDatabase(Database db) async {
    final integrity = await db.rawQuery('PRAGMA integrity_check');
    if (integrity.isEmpty || integrity.first.values.first != 'ok') {
      throw const FormatException(
        'The backup database failed integrity checks.',
      );
    }

    final versionRows = await db.rawQuery('PRAGMA user_version');
    final version = versionRows.first.values.first as int;
    if (version != schemaVersion) {
      throw FormatException(
        'This backup uses database version $version; this app supports version $schemaVersion.',
      );
    }

    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final names = tables.map((row) => row['name']).toSet();
    if (!names.containsAll({
      'people',
      'money_transactions',
      'payments',
      'password_vault_settings',
      'password_vault_entries',
      'todo_tasks',
      'journal_entries',
    })) {
      throw const FormatException(
        'The backup is missing required MyLife tables.',
      );
    }

    final foreignKeyErrors = await db.rawQuery('PRAGMA foreign_key_check');
    if (foreignKeyErrors.isNotEmpty) {
      throw const FormatException(
        'The backup contains invalid linked records.',
      );
    }
  }

  Future<void> _deleteDatabaseSidecars(String filePath) async {
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final sidecar = File('$filePath$suffix');
      if (await sidecar.exists()) await sidecar.delete();
    }
  }

  Future<List<MoneyTransaction>> getTransactions() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT t.*, p.name AS person_name,
        COALESCE((SELECT SUM(pay.amount_paise) FROM payments pay WHERE pay.transaction_id = t.id), 0) AS paid_paise
      FROM money_transactions t
      JOIN people p ON p.id = t.person_id
      ORDER BY t.transaction_date DESC, t.id DESC
    ''');
    return rows.map(MoneyTransaction.fromMap).toList();
  }

  Future<List<Payment>> getPayments(int transactionId) async {
    final db = await database;
    final rows = await db.query(
      'payments',
      where: 'transaction_id = ?',
      whereArgs: [transactionId],
      orderBy: 'payment_date DESC, id DESC',
    );
    return rows.map(Payment.fromMap).toList();
  }

  Future<List<PersonActivity>> getPersonHistory(String personName) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT t.id AS item_id, t.id AS transaction_id, 'transaction' AS kind,
        t.type AS transaction_type, t.amount_paise,
        t.transaction_date AS event_date, t.description
      FROM money_transactions t
      JOIN people p ON p.id = t.person_id
      WHERE p.name = ? COLLATE NOCASE
      UNION ALL
      SELECT pay.id AS item_id, t.id AS transaction_id, 'payment' AS kind,
        t.type AS transaction_type, pay.amount_paise,
        pay.payment_date AS event_date, pay.notes AS description
      FROM payments pay
      JOIN money_transactions t ON t.id = pay.transaction_id
      JOIN people p ON p.id = t.person_id
      WHERE p.name = ? COLLATE NOCASE
      ORDER BY event_date DESC, item_id DESC
      ''',
      [personName, personName],
    );
    return rows.map(PersonActivity.fromMap).toList();
  }

  Future<void> addTransaction({
    required String personName,
    required TransactionType type,
    required int amountPaise,
    required DateTime transactionDate,
    DateTime? expectedReturnDate,
    String description = '',
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      final existing = await txn.query(
        'people',
        where: 'name = ? COLLATE NOCASE',
        whereArgs: [personName.trim()],
      );
      final personId = existing.isNotEmpty
          ? existing.first['id']! as int
          : await txn.insert('people', {
              'name': personName.trim(),
              'created_at': now,
            });
      await txn.insert('money_transactions', {
        'person_id': personId,
        'type': type.name,
        'amount_paise': amountPaise,
        'transaction_date': _dateOnly(transactionDate),
        'expected_return_date': expectedReturnDate == null
            ? null
            : _dateOnly(expectedReturnDate),
        'description': description.trim(),
        'created_at': now,
        'updated_at': now,
      });
    });
  }

  Future<void> updateTransaction({
    required MoneyTransaction transaction,
    required String personName,
    required int amountPaise,
    required DateTime transactionDate,
    DateTime? expectedReturnDate,
    required String description,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      final existing = await txn.query(
        'people',
        where: 'name = ? COLLATE NOCASE',
        whereArgs: [personName.trim()],
      );
      final personId = existing.isNotEmpty
          ? existing.first['id']! as int
          : await txn.insert('people', {
              'name': personName.trim(),
              'created_at': now,
            });
      await txn.update(
        'money_transactions',
        {
          'person_id': personId,
          'amount_paise': amountPaise,
          'transaction_date': _dateOnly(transactionDate),
          'expected_return_date': expectedReturnDate == null
              ? null
              : _dateOnly(expectedReturnDate),
          'description': description.trim(),
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [transaction.id],
      );
    });
  }

  Future<void> addPayment({
    required MoneyTransaction transaction,
    required int amountPaise,
    required DateTime paymentDate,
    String notes = '',
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final result = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount_paise), 0) AS total FROM payments WHERE transaction_id = ?',
        [transaction.id],
      );
      final paid = result.first['total']! as int;
      if (amountPaise <= 0 || amountPaise > transaction.amountPaise - paid) {
        throw StateError(
          'Payment must be positive and cannot exceed the remaining balance.',
        );
      }
      await txn.insert('payments', {
        'transaction_id': transaction.id,
        'amount_paise': amountPaise,
        'payment_date': _dateOnly(paymentDate),
        'notes': notes.trim(),
        'created_at': DateTime.now().toIso8601String(),
      });
      await txn.update(
        'money_transactions',
        {'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [transaction.id],
      );
    });
  }

  Future<void> deleteTransaction(int id) async {
    final db = await database;
    await db.delete('money_transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, Object?>?> getPasswordVaultSettings() async {
    final db = await database;
    final rows = await db.query('password_vault_settings', where: 'id = 1');
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> createPasswordVaultSettings({
    required String salt,
    required String verifier,
  }) async {
    final db = await database;
    await db.insert('password_vault_settings', {
      'id': 1,
      'salt': salt,
      'verifier': verifier,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> deletePasswordVault() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('password_vault_entries');
      await txn.delete('password_vault_settings');
    });
  }

  Future<List<Map<String, Object?>>> getEncryptedPasswordEntries() async {
    final db = await database;
    return db.query('password_vault_entries', orderBy: 'updated_at DESC');
  }

  Future<int> saveEncryptedPasswordEntry({
    int? id,
    required String encryptedPayload,
    String? createdAt,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    if (id == null) {
      return db.insert('password_vault_entries', {
        'encrypted_payload': encryptedPayload,
        'created_at': createdAt ?? now,
        'updated_at': now,
      });
    }
    await db.update(
      'password_vault_entries',
      {'encrypted_payload': encryptedPayload, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
    return id;
  }

  Future<void> deleteEncryptedPasswordEntry(int id) async {
    final db = await database;
    await db.delete('password_vault_entries', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<TodoTask>> getTodoTasks() async {
    final db = await database;
    final rows = await db.query(
      'todo_tasks',
      orderBy: 'completed ASC, CASE WHEN due_at IS NULL THEN 1 ELSE 0 END, due_at ASC, id DESC',
    );
    return rows.map(TodoTask.fromMap).toList();
  }

  Future<int> saveTodoTask(TodoTask task) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final values = task.toMap()..['updated_at'] = now;
    if (task.id == null) {
      values['created_at'] = now;
      return db.insert('todo_tasks', values);
    }
    await db.update(
      'todo_tasks',
      values,
      where: 'id = ?',
      whereArgs: [task.id],
    );
    return task.id!;
  }

  Future<void> setTodoTaskCompleted(int id, bool completed) async {
    final db = await database;
    await db.update(
      'todo_tasks',
      {
        'completed': completed ? 1 : 0,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteTodoTask(int id) async {
    final db = await database;
    await db.delete('todo_tasks', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<JournalEntry>> getJournalEntries() async {
    final db = await database;
    final rows = await db.query(
      'journal_entries',
      orderBy: 'entry_date DESC, id DESC',
    );
    return rows.map(JournalEntry.fromMap).toList();
  }

  Future<int> saveJournalEntry({
    int? id,
    required DateTime entryDate,
    required String content,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final values = {
      'entry_date': _dateOnly(entryDate),
      'content': content.trim(),
      'updated_at': now,
    };
    if (id == null) {
      return db.insert('journal_entries', {...values, 'created_at': now});
    }
    await db.update(
      'journal_entries',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    return id;
  }

  Future<void> deleteJournalEntry(int id) async {
    final db = await database;
    await db.delete('journal_entries', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateJournalEntryContent(int id, String content) async {
    final db = await database;
    await db.update(
      'journal_entries',
      {'content': content, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}
