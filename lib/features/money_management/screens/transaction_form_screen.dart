import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_provider.dart';
import '../../../app/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/common_widgets.dart';
import '../models/money_transaction.dart';

/// Adds a lent/borrowed record or edits an existing transaction.
class TransactionFormScreen extends StatefulWidget {
  const TransactionFormScreen({
    super.key,
    this.transaction,
    this.initialPersonName,
  });

  /// Existing transaction to edit; null means create a new row.
  final MoneyTransaction? transaction;

  /// Optional person name prefilled when opened from that person's page.
  final String? initialPersonName;

  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

/// Owns form inputs, date/type selections, validation, and save feedback.
class _TransactionFormScreenState extends State<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final FocusNode _nameFocusNode;
  late final TextEditingController _amount;
  late final TextEditingController _description;
  late DateTime _transactionDate;
  DateTime? _expectedDate;
  late TransactionType _type;
  bool _saving = false;

  bool get _editing => widget.transaction != null;

  /// Prefills controller values from the edit target or navigation arguments.
  @override
  void initState() {
    super.initState();
    final item = widget.transaction;
    _nameFocusNode = FocusNode();
    _name = TextEditingController(
      text: item?.personName ?? widget.initialPersonName ?? '',
    );
    _amount = TextEditingController(
      text: item == null ? '' : (item.amountPaise / 100).toStringAsFixed(2),
    );
    _description = TextEditingController(text: item?.description ?? '');
    _transactionDate = item?.transactionDate ?? DateTime.now();
    _expectedDate = item?.expectedReturnDate;
    _type = item?.type ?? TransactionType.lent;
  }

  /// Releases text and focus controllers when the form route is removed.
  @override
  void dispose() {
    _name.dispose();
    _nameFocusNode.dispose();
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  /// Opens the system date picker and returns the chosen date, if any.
  Future<DateTime?> _pickDate(DateTime initial) => showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );

  /// Validates the form, writes through AppProvider, and closes on success.
  ///
  /// Triggered by the Save transaction or Save changes button.
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final paise = parseMoney(_amount.text)!;
    if (_expectedDate != null &&
        _expectedDate!.isBefore(
          DateTime(
            _transactionDate.year,
            _transactionDate.month,
            _transactionDate.day,
          ),
        )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Return date cannot be earlier than the transaction date.',
          ),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final provider = context.read<AppProvider>();
      if (_editing) {
        await provider.updateTransaction(
          transaction: widget.transaction!,
          personName: _name.text,
          amountPaise: paise,
          transactionDate: _transactionDate,
          expectedReturnDate: _expectedDate,
          description: _description.text,
        );
      } else {
        await provider.addTransaction(
          personName: _name.text,
          type: _type,
          amountPaise: paise,
          transactionDate: _transactionDate,
          expectedReturnDate: _expectedDate,
          description: _description.text,
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save: $error')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Builds the form, autocomplete, date fields, and save button.
  @override
  Widget build(BuildContext context) {
    final item = widget.transaction;
    final hasPayments = (item?.paidPaise ?? 0) > 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit transaction' : 'Add transaction'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Text(
                _editing
                    ? 'Update the details below.'
                    : 'Record money you gave or borrowed.',
                style: const TextStyle(color: Color(0xFF77798B)),
              ),
              const SizedBox(height: 22),
              RawAutocomplete<String>(
                textEditingController: _name,
                focusNode: _nameFocusNode,
                optionsBuilder: (value) {
                  final query = value.text.trim().toLowerCase();
                  if (query.isEmpty) return const Iterable<String>.empty();
                  return context
                      .read<AppProvider>()
                      .peopleNames
                      .where((name) => name.toLowerCase().contains(query))
                      .take(6);
                },
                displayStringForOption: (name) => name,
                fieldViewBuilder:
                    (context, controller, focusNode, onFieldSubmitted) =>
                        TextFormField(
                          controller: controller,
                          focusNode: focusNode,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Person’s name',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                            suffixIcon: Icon(Icons.expand_more_rounded),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Enter a person’s name'
                              : null,
                          onFieldSubmitted: (_) => onFieldSubmitted(),
                        ),
                optionsViewBuilder: (context, onSelected, options) => Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    elevation: 5,
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: MediaQuery.sizeOf(context).width - 40,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 240),
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          shrinkWrap: true,
                          itemCount: options.length,
                          itemBuilder: (context, index) {
                            final name = options.elementAt(index);
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.person_outline_rounded),
                              title: Text(name),
                              onTap: () => onSelected(name),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Transaction type',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _typeButton(TransactionType.lent, 'I lent money'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _typeButton(TransactionType.borrowed, 'I borrowed'),
                  ),
                ],
              ),
              if (hasPayments) ...[
                const SizedBox(height: 6),
                const Text(
                  'Type is locked because this transaction has payments.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF77798B)),
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Amount',
                  prefixText: '₹ ',
                  hintText: '0.00',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter an amount';
                  }
                  final parsed = parseMoney(value);
                  if (parsed == null || parsed <= 0) {
                    return 'Enter an amount greater than zero (up to 2 decimals)';
                  }
                  if (item != null && parsed < item.paidPaise) {
                    return 'Cannot be less than ${formatMoney(item.paidPaise)} already paid';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _dateField(
                label: 'Transaction date',
                value: _transactionDate,
                onTap: () async {
                  final date = await _pickDate(_transactionDate);
                  if (date != null) setState(() => _transactionDate = date);
                },
              ),
              const SizedBox(height: 16),
              _dateField(
                label: 'Expected return date (optional)',
                value: _expectedDate,
                optional: true,
                onTap: () async {
                  final date = await _pickDate(
                    _expectedDate ?? _transactionDate,
                  );
                  if (date != null) setState(() => _expectedDate = date);
                },
                onClear: _expectedDate == null
                    ? null
                    : () => setState(() => _expectedDate = null),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _description,
                textCapitalization: TextCapitalization.sentences,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  alignLabelWithHint: true,
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              const SizedBox(height: 26),
              PrimaryButton(
                label: _saving
                    ? 'Saving…'
                    : _editing
                    ? 'Save changes'
                    : 'Save transaction',
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Builds a lent/borrowed selector, disabled when payments already exist.
  Widget _typeButton(TransactionType value, String label) {
    final selected = _type == value;
    final disabled =
        widget.transaction?.paidPaise != null &&
        widget.transaction!.paidPaise > 0;
    return OutlinedButton.icon(
      onPressed: disabled ? null : () => setState(() => _type = value),
      icon: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_off,
        size: 18,
      ),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        foregroundColor: selected ? AppTheme.purple : AppTheme.navy,
        backgroundColor: selected ? const Color(0xFFEFEAFF) : Colors.white,
        side: BorderSide(
          color: selected ? AppTheme.purple : const Color(0xFFE4E4ED),
        ),
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
      ),
    );
  }

  /// Builds a date row that opens a picker and can optionally be cleared.
  Widget _dateField({
    required String label,
    required DateTime? value,
    required VoidCallback onTap,
    bool optional = false,
    VoidCallback? onClear,
  }) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.calendar_month_outlined),
        suffixIcon: onClear == null
            ? null
            : IconButton(
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded),
              ),
      ),
      child: Text(
        value == null && optional ? 'Not set' : formatDate(value!),
        style: TextStyle(
          color: value == null ? const Color(0xFF858697) : AppTheme.navy,
        ),
      ),
    ),
  );
}
