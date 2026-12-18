import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_provider.dart';
import '../../../app/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../models/money_transaction.dart';
import '../models/payment.dart';

/// Loads and displays payments recorded against one transaction.
/// Payment rows are queried from SQLite through [AppProvider].
class PaymentHistoryScreen extends StatelessWidget {
  const PaymentHistoryScreen({super.key, required this.transactionId});

  /// Parent transaction database ID used for both summary and payment query.
  final int transactionId;

  /// Watches the transaction and asynchronously renders its payment history.
  @override
  Widget build(BuildContext context) {
    final transactions = context.watch<AppProvider>().transactions.where(
      (item) => item.id == transactionId,
    );
    if (transactions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Payment history')),
        body: const Center(child: Text('Transaction not found.')),
      );
    }
    final item = transactions.first;
    return Scaffold(
      appBar: AppBar(title: const Text('Payment history')),
      body: SafeArea(
        child: FutureBuilder<List<Payment>>(
          future: context.read<AppProvider>().paymentsFor(transactionId),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Text('Could not load payments: ${snapshot.error}'),
              );
            }
            final payments = snapshot.data ?? [];
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(17),
                    child: Column(
                      children: [
                        _summary('Original amount', item.amountPaise),
                        _summary(
                          item.type == TransactionType.lent
                              ? 'Received back'
                              : 'Paid back',
                          item.paidPaise,
                        ),
                        const Divider(height: 22),
                        _summary('Remaining', item.remainingPaise, bold: true),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'PAYMENTS (${payments.length})',
                  style: const TextStyle(
                    fontSize: 11,
                    letterSpacing: 1,
                    color: Color(0xFF858697),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                if (payments.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Column(
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 36,
                          color: Color(0xFFA8A7B7),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'No payments recorded yet',
                          style: TextStyle(
                            color: AppTheme.navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Payments you record will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFF77798B)),
                        ),
                      ],
                    ),
                  )
                else
                  ...payments.map(
                    (payment) => Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: _paymentTile(payment),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Formats one amount row in the payment summary card.
  Widget _summary(String label, int paise, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: bold ? AppTheme.navy : const Color(0xFF77798B),
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        Text(
          formatMoney(paise),
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: AppTheme.navy,
          ),
        ),
      ],
    ),
  );

  /// Displays a payment date, optional note, and amount in the history list.
  Widget _paymentTile(Payment payment) => Card(
    child: Padding(
      padding: const EdgeInsets.all(15),
      child: Row(
        children: [
          const CircleAvatar(
            backgroundColor: Color(0xFFEAF5EF),
            foregroundColor: AppTheme.green,
            child: Icon(Icons.check_rounded),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatDate(payment.paymentDate),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.navy,
                  ),
                ),
                if (payment.notes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    payment.notes,
                    style: const TextStyle(
                      color: Color(0xFF77798B),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Text(
            formatMoney(payment.amountPaise),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppTheme.green,
            ),
          ),
        ],
      ),
    ),
  );
}
