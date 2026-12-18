/// Direction of an original money record from the user's point of view.
enum TransactionType { lent, borrowed }

/// Derived settlement state for a transaction after its payments are counted.
enum TransactionStatus { pending, partiallyPaid, settled }

/// One original amount lent or borrowed, with its associated payments summed.
class MoneyTransaction {
  const MoneyTransaction({
    required this.id,
    required this.personName,
    required this.type,
    required this.amountPaise,
    required this.paidPaise,
    required this.transactionDate,
    required this.createdAt,
    this.expectedReturnDate,
    this.description = '',
  });

  /// SQLite row ID for the original transaction.
  final int id;

  /// Name of the person associated with the transaction.
  final String personName;

  /// Whether the user lent money or borrowed it.
  final TransactionType type;

  /// Original amount in integer paise.
  final int amountPaise;

  /// Sum of all linked payments, in integer paise.
  final int paidPaise;

  /// Date the original lending/borrowing occurred.
  final DateTime transactionDate;

  /// Optional expected date for the money to be returned.
  final DateTime? expectedReturnDate;

  /// Optional user-entered context for the transaction.
  final String description;

  /// Creation time of this local database row.
  final DateTime createdAt;

  /// Original amount minus linked payments, in integer paise.
  int get remainingPaise => amountPaise - paidPaise;

  /// Current settlement status, recalculated from [remainingPaise].
  TransactionStatus get status {
    if (remainingPaise == 0) return TransactionStatus.settled;
    if (paidPaise > 0) return TransactionStatus.partiallyPaid;
    return TransactionStatus.pending;
  }

  /// Builds a transaction model from the joined SQLite query row.
  factory MoneyTransaction.fromMap(Map<String, Object?> map) {
    return MoneyTransaction(
      id: map['id']! as int,
      personName: map['person_name']! as String,
      type: map['type'] == 'lent'
          ? TransactionType.lent
          : TransactionType.borrowed,
      amountPaise: map['amount_paise']! as int,
      paidPaise: map['paid_paise']! as int,
      transactionDate: DateTime.parse(map['transaction_date']! as String),
      expectedReturnDate: map['expected_return_date'] == null
          ? null
          : DateTime.parse(map['expected_return_date']! as String),
      description: (map['description'] as String?) ?? '',
      createdAt: DateTime.parse(map['created_at']! as String),
    );
  }
}
