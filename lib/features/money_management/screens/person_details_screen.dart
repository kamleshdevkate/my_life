import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_provider.dart';
import '../../../app/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/common_widgets.dart';
import '../models/money_transaction.dart';
import '../models/person_activity.dart';
import 'transaction_details_screen.dart';
import 'transaction_form_screen.dart';

/// Shows one person's net balance and combined transaction/payment history.
class PersonDetailsScreen extends StatelessWidget {
  const PersonDetailsScreen({super.key, required this.personName});

  /// Name used to find the person summary and query their activity timeline.
  final String personName;

  /// Builds the balance card and asynchronously loaded history list.
  @override
  Widget build(BuildContext context) {
    final matches = context.watch<AppProvider>().people.where(
      (person) => person.name.toLowerCase() == personName.toLowerCase(),
    );
    if (matches.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(personName)),
        body: const Center(child: Text('No history found for this person.')),
      );
    }
    final person = matches.first;
    final net = person.netBalancePaise;
    final balanceColor = net > 0
        ? AppTheme.green
        : net < 0
        ? AppTheme.red
        : AppTheme.purple;
    final status = net > 0
        ? 'They owe you'
        : net < 0
        ? 'You owe them'
        : 'Settled';

    return Scaffold(
      appBar: AppBar(title: Text(person.name)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                TransactionFormScreen(initialPersonName: person.name),
          ),
        ),
        backgroundColor: AppTheme.purple,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Add entry',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: FutureBuilder<List<PersonActivity>>(
          future: context.read<AppProvider>().personHistory(person.name),
          builder: (context, snapshot) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(19),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NET BALANCE',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 1,
                            fontWeight: FontWeight.w800,
                            color: balanceColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          formatMoney(net.abs()),
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: balanceColor,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          status,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: balanceColor,
                          ),
                        ),
                        const SizedBox(height: 17),
                        const Divider(height: 1),
                        const SizedBox(height: 13),
                        _balanceRow(
                          'Lent outstanding',
                          person.lentOutstandingPaise,
                          AppTheme.green,
                        ),
                        const SizedBox(height: 8),
                        _balanceRow(
                          'Borrowed outstanding',
                          person.borrowedOutstandingPaise,
                          AppTheme.red,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                SectionTitle(
                  'Full history',
                  trailing: Text(
                    '${person.transactions.length} entries',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF77798B),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Could not load history: ${snapshot.error}'),
                  )
                else if ((snapshot.data ?? []).isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No entries yet.', textAlign: TextAlign.center),
                  )
                else
                  ...snapshot.data!.map(
                    (activity) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _ActivityTile(
                        activity: activity,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => TransactionDetailsScreen(
                              transactionId: activity.transactionId,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                const Text(
                  'Each entry stays in this history. The balance above offsets lent and borrowed amounts automatically.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF77798B)),
                  textAlign: TextAlign.center,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Builds one labeled outstanding subtotal in the person balance card.
  Widget _balanceRow(String label, int amount, Color color) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF77798B)),
        ),
      ),
      Text(
        formatMoney(amount),
        style: TextStyle(fontWeight: FontWeight.w700, color: color),
      ),
    ],
  );
}

/// One timeline item; tapping it opens the associated transaction details.
class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.activity, required this.onTap});
  final PersonActivity activity;
  final VoidCallback onTap;

  /// Builds a dated transaction or payment row with direction and amount.
  @override
  Widget build(BuildContext context) {
    final isTransaction = activity.kind == ActivityKind.transaction;
    final isLent = activity.transactionType == TransactionType.lent;
    final addsToBalance = isTransaction ? isLent : !isLent;
    final color = addsToBalance ? AppTheme.green : AppTheme.red;
    final title = switch ((activity.kind, activity.transactionType)) {
      (ActivityKind.transaction, TransactionType.lent) => 'You lent money',
      (ActivityKind.transaction, TransactionType.borrowed) =>
        'You borrowed money',
      (ActivityKind.payment, TransactionType.lent) => 'Money received back',
      (ActivityKind.payment, TransactionType.borrowed) => 'You repaid money',
    };

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: color.withValues(alpha: .10),
                foregroundColor: color,
                child: Icon(
                  isTransaction
                      ? Icons.swap_horiz_rounded
                      : Icons.payments_outlined,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.navy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatDate(activity.date)}${activity.description.isEmpty ? '' : ' · ${activity.description}'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF77798B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatMoney(activity.amountPaise, showSign: true),
                style: TextStyle(fontWeight: FontWeight.w800, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
