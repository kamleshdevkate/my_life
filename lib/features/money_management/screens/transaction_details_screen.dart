import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_provider.dart';
import '../../../app/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/common_widgets.dart';
import '../models/money_transaction.dart';
import 'payment_form_screen.dart';
import 'payment_history_screen.dart';
import 'transaction_form_screen.dart';

/// Shows one transaction, its person-level balance, and payment actions/history.
/// The overview and person screens navigate here using the transaction ID.
class TransactionDetailsScreen extends StatelessWidget {
  const TransactionDetailsScreen({super.key, required this.transactionId});

  /// Database ID used to find the live transaction in [AppProvider].
  final int transactionId;

  /// Rebuilds from provider state and routes edit, delete, and payment actions.
  @override
  Widget build(BuildContext context) {
    final matches = context.watch<AppProvider>().transactions.where(
      (item) => item.id == transactionId,
    );
    if (matches.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This transaction was deleted.')),
      );
    }
    final item = matches.first;
    final personMatches = context.watch<AppProvider>().people.where(
      (person) => person.name.toLowerCase() == item.personName.toLowerCase(),
    );
    final personBalance = personMatches.isEmpty
        ? 0
        : personMatches.first.netBalancePaise;
    final lent = item.type == TransactionType.lent;
    final statusText = switch (item.status) {
      TransactionStatus.pending => 'Pending',
      TransactionStatus.partiallyPaid => 'Partially paid',
      TransactionStatus.settled => 'Settled',
    };
    final statusColor = item.status == TransactionStatus.settled
        ? AppTheme.green
        : AppTheme.purple;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transaction details'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'edit') {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => TransactionFormScreen(transaction: item),
                  ),
                );
              } else if (value == 'delete') {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Delete transaction?'),
                    content: const Text(
                      'This also deletes its payment history. This action cannot be undone.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true && context.mounted) {
                  await context.read<AppProvider>().deleteTransaction(item.id);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit transaction')),
              PopupMenuItem(value: 'delete', child: Text('Delete transaction')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor:
                              (lent ? AppTheme.green : AppTheme.red).withValues(
                                alpha: .1,
                              ),
                          foregroundColor: lent ? AppTheme.green : AppTheme.red,
                          child: Icon(
                            lent
                                ? Icons.call_made_rounded
                                : Icons.call_received_rounded,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.personName,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.navy,
                                ),
                              ),
                              Text(
                                lent ? 'You lent money' : 'You borrowed money',
                                style: const TextStyle(
                                  color: Color(0xFF77798B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(
                      formatMoney(item.remainingPaise),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.navy,
                      ),
                    ),
                    Text(
                      'remaining on this entry of ${formatMoney(item.amountPaise)}',
                      style: const TextStyle(color: Color(0xFF77798B)),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Row(
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      color: AppTheme.purple,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.personName} · net balance',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF77798B),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            personBalance == 0
                                ? 'Settled'
                                : personBalance > 0
                                ? 'They owe you'
                                : 'You owe them',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatMoney(personBalance.abs()),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: personBalance > 0
                            ? AppTheme.green
                            : personBalance < 0
                            ? AppTheme.red
                            : AppTheme.purple,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(17),
                child: Column(
                  children: [
                    _detailRow(
                      'Original amount',
                      formatMoney(item.amountPaise),
                    ),
                    _detailRow(
                      lent ? 'Received back' : 'Paid back',
                      formatMoney(item.paidPaise),
                    ),
                    _detailRow(
                      'Remaining balance',
                      formatMoney(item.remainingPaise),
                      emphasize: true,
                    ),
                    const Divider(height: 22),
                    _detailRow(
                      'Transaction date',
                      formatDate(item.transactionDate),
                    ),
                    _detailRow(
                      'Expected return',
                      item.expectedReturnDate == null
                          ? 'Not set'
                          : formatDate(item.expectedReturnDate!),
                    ),
                    if (item.description.isNotEmpty)
                      _detailRow('Description', item.description),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: item.remainingPaise == 0
                  ? 'Fully settled'
                  : 'Record ${lent ? 'money received' : 'payment'}',
              icon: Icons.add_card_rounded,
              onPressed: item.remainingPaise == 0
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PaymentFormScreen(transaction: item),
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PaymentHistoryScreen(transactionId: item.id),
                ),
              ),
              icon: const Icon(Icons.history_rounded),
              label: const Text('View payment history'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Lays out one label/value pair in the transaction summary card.
  Widget _detailRow(String label, String value, {bool emphasize = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: emphasize ? AppTheme.navy : const Color(0xFF77798B),
                  fontWeight: emphasize ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: AppTheme.navy,
                  fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
}
