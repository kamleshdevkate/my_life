import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../../features/money_management/models/money_transaction.dart';
import '../../features/money_management/models/person_activity.dart';
import '../../features/money_management/models/payment.dart';

class AppDatabase {
  AppDatabase._();
  static final instance = AppDatabase._();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final folder = await getDatabasesPath();
    _database = await openDatabase(
      path.join(folder, 'mylife.db'),
      version: 1,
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
      },
    );
    return _database!;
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

  String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}
