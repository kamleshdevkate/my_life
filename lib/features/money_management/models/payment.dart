/// One repayment or amount received against an original transaction.
class Payment {
  const Payment({
    required this.id,
    required this.transactionId,
    required this.amountPaise,
    required this.paymentDate,
    required this.createdAt,
    this.notes = '',
  });

  /// SQLite row ID for this payment.
  final int id;

  /// ID of the original transaction this payment reduces.
  final int transactionId;

  /// Amount paid, stored as integer paise.
  final int amountPaise;

  /// Calendar date on which the repayment was recorded.
  final DateTime paymentDate;

  /// Timestamp when this row was created locally.
  final DateTime createdAt;

  /// Optional note about the repayment.
  final String notes;

  /// Converts one SQLite query row into a typed payment model.
  factory Payment.fromMap(Map<String, Object?> map) => Payment(
    id: map['id']! as int,
    transactionId: map['transaction_id']! as int,
    amountPaise: map['amount_paise']! as int,
    paymentDate: DateTime.parse(map['payment_date']! as String),
    createdAt: DateTime.parse(map['created_at']! as String),
    notes: (map['notes'] as String?) ?? '',
  );
}
