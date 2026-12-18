import 'money_transaction.dart';

/// Aggregates one person's transactions into lent, borrowed, and net balances.
class PersonSummary {
  const PersonSummary({required this.name, required this.transactions});

  /// Person's display name taken from their transaction rows.
  final String name;

  /// All original transactions associated with this person.
  final List<MoneyTransaction> transactions;

  /// Remaining money lent to this person, in integer paise.
  int get lentOutstandingPaise => transactions
      .where((item) => item.type == TransactionType.lent)
      .fold(0, (total, item) => total + item.remainingPaise);

  /// Remaining money borrowed from this person, in integer paise.
  int get borrowedOutstandingPaise => transactions
      .where((item) => item.type == TransactionType.borrowed)
      .fold(0, (total, item) => total + item.remainingPaise);

  /// Positive means the person owes the user; negative means the user owes them.
  /// Net paise balance; positive means the person owes the user.
  int get netBalancePaise => lentOutstandingPaise - borrowedOutstandingPaise;

  /// Whether the lent and borrowed balances offset to zero.
  bool get isSettled => netBalancePaise == 0;
}
