import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_provider.dart';
import '../../../app/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/common_widgets.dart';
import '../models/person_summary.dart';
import 'person_details_screen.dart';
import 'transaction_form_screen.dart';

/// Optional transaction-direction filter applied to person summary cards.
enum _TypeFilter { all, lent, borrowed }

/// Controls whether the overview shows unsettled or fully settled people.
enum _StatusFilter { outstanding, settled }

/// Main money dashboard with aggregate totals, filters, and person summaries.
class OverviewScreen extends StatefulWidget {
  const OverviewScreen({super.key});
  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  _TypeFilter _type = _TypeFilter.all;
  _StatusFilter _status = _StatusFilter.outstanding;

  /// Rebuilds when provider data or local filters change.
  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppProvider>();
    final visible = data.people.where((person) {
      final typeMatches =
          _type == _TypeFilter.all ||
          (_type == _TypeFilter.lent && person.lentOutstandingPaise > 0) ||
          (_type == _TypeFilter.borrowed &&
              person.borrowedOutstandingPaise > 0);
      final statusMatches = _status == _StatusFilter.outstanding
          ? !person.isSettled
          : person.isSettled;
      return typeMatches && statusMatches;
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Lent & Borrowed')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const TransactionFormScreen()),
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
        child: RefreshIndicator(
          onRefresh: data.load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
            children: [
              Text(
                'Balances by person',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  SummaryCard(
                    title: 'To receive',
                    amountPaise: data.toReceivePaise,
                    color: AppTheme.green,
                    icon: Icons.south_west_rounded,
                  ),
                  const SizedBox(width: 8),
                  SummaryCard(
                    title: 'To pay',
                    amountPaise: data.toPayPaise,
                    color: AppTheme.red,
                    icon: Icons.north_east_rounded,
                  ),
                  const SizedBox(width: 8),
                  SummaryCard(
                    title: 'Net balance',
                    amountPaise: data.netPaise,
                    color: data.netPaise < 0 ? AppTheme.red : AppTheme.purple,
                    icon: Icons.balance_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: AppTheme.purple,
                        size: 20,
                      ),
                      const SizedBox(width: 9),
                      const Expanded(
                        child: Text(
                          'Balances automatically offset lent and borrowed amounts for each person.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF66687A),
                          ),
                        ),
                      ),
                      Text(
                        formatMoney(data.netPaise, showSign: true),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: data.netPaise < 0
                              ? AppTheme.red
                              : AppTheme.green,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              SectionTitle(
                'People',
                trailing: Text(
                  '${data.people.length}',
                  style: const TextStyle(color: Color(0xFF77798B)),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  _filterChip(
                    'All',
                    _type == _TypeFilter.all,
                    () => setState(() => _type = _TypeFilter.all),
                  ),
                  _filterChip(
                    'Lent',
                    _type == _TypeFilter.lent,
                    () => setState(() => _type = _TypeFilter.lent),
                  ),
                  _filterChip(
                    'Borrowed',
                    _type == _TypeFilter.borrowed,
                    () => setState(() => _type = _TypeFilter.borrowed),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SegmentedButton<_StatusFilter>(
                segments: const [
                  ButtonSegment(
                    value: _StatusFilter.outstanding,
                    label: Text('Outstanding'),
                  ),
                  ButtonSegment(
                    value: _StatusFilter.settled,
                    label: Text('Settled'),
                  ),
                ],
                selected: {_status},
                onSelectionChanged: (value) =>
                    setState(() => _status = value.first),
                showSelectedIcon: false,
              ),
              const SizedBox(height: 14),
              if (data.isLoading && data.transactions.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(36),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (data.loadError != null)
                _EmptyState(
                  icon: Icons.error_outline,
                  title: 'Could not load your records',
                  message: 'Please try again.',
                  action: TextButton(
                    onPressed: data.load,
                    child: const Text('Retry'),
                  ),
                )
              else if (visible.isEmpty)
                _EmptyState(
                  icon: _status == _StatusFilter.settled
                      ? Icons.task_alt_rounded
                      : Icons.people_outline_rounded,
                  title: _status == _StatusFilter.settled
                      ? 'No settled people yet'
                      : 'No people to show',
                  message: _status == _StatusFilter.settled
                      ? 'People whose net balance reaches zero will appear here.'
                      : 'Add a lent or borrowed entry to start a person’s history.',
                )
              else
                ...visible.map(
                  (person) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _PersonTile(
                      person: person,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              PersonDetailsScreen(personName: person.name),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Builds a direction filter chip; tapping it updates local filter state.
  Widget _filterChip(String label, bool selected, VoidCallback onTap) =>
      FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: const Color(0xFFEAE7FF),
      );
}

/// Displays one person's net balance and opens their history when tapped.
class _PersonTile extends StatelessWidget {
  const _PersonTile({required this.person, required this.onTap});
  final PersonSummary person;
  final VoidCallback onTap;

  /// Builds one person summary card in the overview list.
  @override
  Widget build(BuildContext context) {
    final balance = person.netBalancePaise;
    final color = balance == 0
        ? const Color(0xFF7D7F90)
        : balance > 0
        ? AppTheme.green
        : AppTheme.red;
    final label = balance == 0
        ? 'Settled'
        : balance > 0
        ? 'They owe you'
        : 'You owe them';
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xFFEFEAFF),
                foregroundColor: AppTheme.purple,
                child: Text(
                  person.name.trim().isEmpty
                      ? '?'
                      : person.name.trim()[0].toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.navy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$label · ${person.transactions.length} ${person.transactions.length == 1 ? 'entry' : 'entries'}',
                      style: TextStyle(fontSize: 12, color: color),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatMoney(balance.abs()),
                    style: TextStyle(fontWeight: FontWeight.w800, color: color),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'net balance',
                    style: TextStyle(fontSize: 10, color: Color(0xFF858697)),
                  ),
                ],
              ),
              const SizedBox(width: 3),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF9999A8)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Explains why the current person filters produced no visible results.
class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  /// Builds the empty/filtered-results illustration and supporting text.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
    child: Column(
      children: [
        Icon(icon, size: 38, color: const Color(0xFFA8A7B7)),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppTheme.navy,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: Color(0xFF77798B)),
        ),
        ?action,
      ],
    ),
  );
}
