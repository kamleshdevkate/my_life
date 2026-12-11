enum TransactionType { lent, borrowed }

enum TransactionStatus { pending, partiallyPaid, settled }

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

  final int id;
  final String personName;
  final TransactionType type;
  final int amountPaise;
  final int paidPaise;
  final DateTime transactionDate;
  final DateTime? expectedReturnDate;
  final String description;
  final DateTime createdAt;

  int get remainingPaise => amountPaise - paidPaise;
  TransactionStatus get status {
    if (remainingPaise == 0) return TransactionStatus.settled;
    if (paidPaise > 0) return TransactionStatus.partiallyPaid;
    return TransactionStatus.pending;
  }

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
