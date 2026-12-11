import 'money_transaction.dart';

enum ActivityKind { transaction, payment }

class PersonActivity {
  const PersonActivity({
    required this.id,
    required this.transactionId,
    required this.kind,
    required this.transactionType,
    required this.amountPaise,
    required this.date,
    this.description = '',
  });

  final int id;
  final int transactionId;
  final ActivityKind kind;
  final TransactionType transactionType;
  final int amountPaise;
  final DateTime date;
  final String description;

  factory PersonActivity.fromMap(Map<String, Object?> map) => PersonActivity(
    id: map['item_id']! as int,
    transactionId: map['transaction_id']! as int,
    kind: map['kind'] == 'payment'
        ? ActivityKind.payment
        : ActivityKind.transaction,
    transactionType: map['transaction_type'] == 'lent'
        ? TransactionType.lent
        : TransactionType.borrowed,
    amountPaise: map['amount_paise']! as int,
    date: DateTime.parse(map['event_date']! as String),
    description: (map['description'] as String?) ?? '',
  );
}
