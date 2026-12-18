import 'package:flutter/foundation.dart';

import '../core/database/app_database.dart';
import '../features/money_management/models/money_transaction.dart';
import '../features/money_management/models/person_activity.dart';
import '../features/money_management/models/person_summary.dart';
import '../features/money_management/models/payment.dart';
import '../features/todo/services/todo_notification_service.dart';

class AppProvider extends ChangeNotifier {
  AppProvider(this._database);
  final AppDatabase _database;

  List<MoneyTransaction> transactions = [];
  bool isLoading = true;
  String? loadError;

  List<PersonSummary> get people {
    final grouped = <String, List<MoneyTransaction>>{};
    for (final transaction in transactions) {
      grouped
          .putIfAbsent(transaction.personName.toLowerCase(), () => [])
          .add(transaction);
    }
    final summaries = grouped.values
        .map(
          (items) =>
              PersonSummary(name: items.first.personName, transactions: items),
        )
        .toList();
    summaries.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return summaries;
  }

  List<String> get peopleNames => people.map((person) => person.name).toList();

  int get toReceivePaise => people.fold(
    0,
    (sum, person) =>
        sum + (person.netBalancePaise > 0 ? person.netBalancePaise : 0),
  );
  int get toPayPaise => people.fold(
    0,
    (sum, person) =>
        sum + (person.netBalancePaise < 0 ? -person.netBalancePaise : 0),
  );
  int get netPaise =>
      people.fold(0, (sum, person) => sum + person.netBalancePaise);

  Future<void> load() async {
    isLoading = true;
    loadError = null;
    notifyListeners();
    try {
      transactions = await _database.getTransactions();
    } catch (error) {
      loadError = error.toString();
    }
    isLoading = false;
    notifyListeners();
  }

  Future<void> addTransaction({
    required String personName,
    required TransactionType type,
    required int amountPaise,
    required DateTime transactionDate,
    DateTime? expectedReturnDate,
    String description = '',
  }) async {
    await _database.addTransaction(
      personName: personName,
      type: type,
      amountPaise: amountPaise,
      transactionDate: transactionDate,
      expectedReturnDate: expectedReturnDate,
      description: description,
    );
    await load();
  }

  Future<void> updateTransaction({
    required MoneyTransaction transaction,
    required String personName,
    required int amountPaise,
    required DateTime transactionDate,
    DateTime? expectedReturnDate,
    required String description,
  }) async {
    if (amountPaise < transaction.paidPaise) {
      throw StateError(
        'Amount cannot be lower than payments already recorded.',
      );
    }
    await _database.updateTransaction(
      transaction: transaction,
      personName: personName,
      amountPaise: amountPaise,
      transactionDate: transactionDate,
      expectedReturnDate: expectedReturnDate,
      description: description,
    );
    await load();
  }

  Future<void> addPayment({
    required MoneyTransaction transaction,
    required int amountPaise,
    required DateTime paymentDate,
    String notes = '',
  }) async {
    await _database.addPayment(
      transaction: transaction,
      amountPaise: amountPaise,
      paymentDate: paymentDate,
      notes: notes,
    );
    await load();
  }

  Future<List<Payment>> paymentsFor(int transactionId) =>
      _database.getPayments(transactionId);

  Future<List<PersonActivity>> personHistory(String personName) =>
      _database.getPersonHistory(personName);

  Future<Uint8List> createBackupSnapshot() =>
      _database.createConsistentSnapshot();

  Future<void> restoreBackup(Uint8List bytes) async {
    await _database.restoreFromBackup(bytes);
    await load();
    await TodoNotificationService.instance.reconcile(
      await _database.getTodoTasks(),
    );
  }

  Future<void> deleteTransaction(int id) async {
    await _database.deleteTransaction(id);
    await load();
  }
}
