import 'package:flutter/foundation.dart';

import '../core/database/app_database.dart';
import '../features/money_management/models/money_transaction.dart';
import '../features/money_management/models/person_activity.dart';
import '../features/money_management/models/person_summary.dart';
import '../features/money_management/models/payment.dart';
import '../features/todo/services/todo_notification_service.dart';

/// Holds money data in memory and coordinates screen actions with SQLite.
///
/// Screens read this state with `context.watch`; successful writes reload rows
/// and call [notifyListeners] so those screens rebuild.
class AppProvider extends ChangeNotifier {
  AppProvider(this._database);

  /// Local database used as the durable source for finance records.
  final AppDatabase _database;

  /// Most recently loaded transaction list used to calculate balances.
  List<MoneyTransaction> transactions = [];

  /// Whether [load] is currently reading the local transactions.
  bool isLoading = true;

  /// Last load failure shown by the overview screen, if any.
  String? loadError;

  /// Groups loaded transactions by person and sorts the summaries by name.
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

  /// Names used by the transaction form's type-ahead person suggestions.
  List<String> get peopleNames => people.map((person) => person.name).toList();

  /// Total positive balances owed to the user, in paise.
  int get toReceivePaise => people.fold(
    0,
    (sum, person) =>
        sum + (person.netBalancePaise > 0 ? person.netBalancePaise : 0),
  );

  /// Total absolute negative balances the user owes others, in paise.
  int get toPayPaise => people.fold(
    0,
    (sum, person) =>
        sum + (person.netBalancePaise < 0 ? -person.netBalancePaise : 0),
  );

  /// Sum of all person balances; positive means the user is owed money.
  int get netPaise =>
      people.fold(0, (sum, person) => sum + person.netBalancePaise);

  /// Reloads transactions from SQLite and notifies all listening screens.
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

  /// Creates a transaction, then reloads provider state for the UI.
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

  /// Updates a transaction after preventing its amount from undercutting payments.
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

  /// Records a repayment and reloads balances and transaction statuses.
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

  /// Loads payment rows for the payment-history screen.
  Future<List<Payment>> paymentsFor(int transactionId) =>
      _database.getPayments(transactionId);

  /// Loads the merged transaction/payment timeline for one person.
  Future<List<PersonActivity>> personHistory(String personName) =>
      _database.getPersonHistory(personName);

  /// Creates a consistent SQLite file snapshot for manual Drive backup.
  Future<Uint8List> createBackupSnapshot() =>
      _database.createConsistentSnapshot();

  /// Replaces local data from a backup, reloads money, and reschedules reminders.
  Future<void> restoreBackup(Uint8List bytes) async {
    await _database.restoreFromBackup(bytes);
    await load();
    await TodoNotificationService.instance.reconcile(
      await _database.getTodoTasks(),
    );
  }

  /// Deletes one transaction and refreshes all derived balances.
  Future<void> deleteTransaction(int id) async {
    await _database.deleteTransaction(id);
    await load();
  }
}
