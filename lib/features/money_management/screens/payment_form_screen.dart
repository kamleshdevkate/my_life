import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_provider.dart';
import '../../../app/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/common_widgets.dart';
import '../models/money_transaction.dart';

/// Collects a repayment amount, payment date, and optional note.
class PaymentFormScreen extends StatefulWidget {
  const PaymentFormScreen({super.key, required this.transaction});

  /// Transaction whose remaining balance limits the payment amount.
  final MoneyTransaction transaction;
  @override
  State<PaymentFormScreen> createState() => _PaymentFormScreenState();
}

/// Owns payment form state and sends valid amounts to AppProvider.
class _PaymentFormScreenState extends State<PaymentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;

  /// Releases text controllers when the payment route closes.
  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  /// Validates the amount, records the payment, and closes on success.
  ///
  /// Triggered by the Record payment button.
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.read<AppProvider>().addPayment(
        transaction: widget.transaction,
        amountPaise: parseMoney(_amount.text)!,
        paymentDate: _date,
        notes: _notes.text,
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save payment: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Builds the payment form and shows the transaction's remaining balance.
  @override
  Widget build(BuildContext context) {
    final isLent = widget.transaction.type == TransactionType.lent;
    return Scaffold(
      appBar: AppBar(
        title: Text(isLent ? 'Record money received' : 'Record payment'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        isLent
                            ? Icons.call_received_rounded
                            : Icons.call_made_rounded,
                        color: AppTheme.purple,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.transaction.personName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'Remaining',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF77798B),
                            ),
                          ),
                          Text(
                            formatMoney(widget.transaction.remainingPaise),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _amount,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Payment amount',
                  prefixText: '₹ ',
                  hintText: '0.00',
                ),
                validator: (value) {
                  final parsed = value == null ? null : parseMoney(value);
                  if (parsed == null || parsed <= 0) {
                    return 'Enter an amount greater than zero';
                  }
                  if (parsed > widget.transaction.remainingPaise) {
                    return 'Cannot exceed ${formatMoney(widget.transaction.remainingPaise)} remaining';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Payment date',
                    prefixIcon: Icon(Icons.calendar_month_outlined),
                  ),
                  child: Text(formatDate(_date)),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notes,
                textCapitalization: TextCapitalization.sentences,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              const SizedBox(height: 26),
              PrimaryButton(
                label: _saving ? 'Saving…' : 'Save payment',
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
