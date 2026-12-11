import 'money_transaction.dart';

class PersonSummary {
  const PersonSummary({required this.name, required this.transactions});

  final String name;
  final List<MoneyTransaction> transactions;

  int get lentOutstandingPaise => transactions
      .where((item) => item.type == TransactionType.lent)
      .fold(0, (total, item) => total + item.remainingPaise);

  int get borrowedOutstandingPaise => transactions
      .where((item) => item.type == TransactionType.borrowed)
      .fold(0, (total, item) => total + item.remainingPaise);

  /// Positive means the person owes the user; negative means the user owes them.
  int get netBalancePaise => lentOutstandingPaise - borrowedOutstandingPaise;

  bool get isSettled => netBalancePaise == 0;
}
