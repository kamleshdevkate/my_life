import 'money_transaction.dart';

/// Tells the person's history UI whether an event is a transaction or payment.
enum ActivityKind { transaction, payment }

/// A normalized event used in the combined person transaction/payment timeline.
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

  /// ID of this event row (transaction ID or payment ID).
  final int id;

  /// Parent transaction ID used to open transaction details.
  final int transactionId;

  /// Whether this event is an original transaction or a payment.
  final ActivityKind kind;

  /// Lent/borrowed direction of the parent transaction.
  final TransactionType transactionType;

  /// Event amount in integer paise.
  final int amountPaise;

  /// Date on which this event occurred.
  final DateTime date;

  /// Transaction description or payment note.
  final String description;

  /// Converts a combined history query row into a typed activity.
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
