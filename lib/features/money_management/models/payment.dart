class Payment {
  const Payment({
    required this.id,
    required this.transactionId,
    required this.amountPaise,
    required this.paymentDate,
    required this.createdAt,
    this.notes = '',
  });

  final int id;
  final int transactionId;
  final int amountPaise;
  final DateTime paymentDate;
  final DateTime createdAt;
  final String notes;

  factory Payment.fromMap(Map<String, Object?> map) => Payment(
    id: map['id']! as int,
    transactionId: map['transaction_id']! as int,
    amountPaise: map['amount_paise']! as int,
    paymentDate: DateTime.parse(map['payment_date']! as String),
    createdAt: DateTime.parse(map['created_at']! as String),
    notes: (map['notes'] as String?) ?? '',
  );
}
