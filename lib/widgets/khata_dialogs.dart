import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../services/khata_store.dart';
import '../utils/formatters.dart';

Future<void> showCustomerFormDialog({
  required BuildContext context,
  required KhataStore store,
  Customer? existingCustomer,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _CustomerFormDialog(
      store: store,
      existingCustomer: existingCustomer,
    ),
  );
}

class _CustomerFormDialog extends StatefulWidget {
  final KhataStore store;
  final Customer? existingCustomer;

  const _CustomerFormDialog({
    required this.store,
    this.existingCustomer,
  });

  @override
  State<_CustomerFormDialog> createState() => _CustomerFormDialogState();
}

class _CustomerFormDialogState extends State<_CustomerFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _mobileController;
  late final TextEditingController _feeController;
  late int _billingDay;
  late String _selectedStartMonth;
  late final List<String> _recentMonths;
  late final String _currentMonthKey;
  bool _updateCurrentMonthBill = false;
  bool _isSaving = false;

  bool get _isEditing => widget.existingCustomer != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingCustomer;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _mobileController = TextEditingController(text: existing?.mobile ?? '');
    _feeController = TextEditingController(
      text: (existing?.monthlyFee ?? widget.store.defaultMonthlyFee)
          .toStringAsFixed(0),
    );
    _billingDay = existing?.billingDay ?? 1;

    final now = DateTime.now();
    _currentMonthKey = BillingDateUtils.monthKeyFromDate(now);
    _recentMonths = List<String>.generate(6, (idx) {
      final dt = DateTime(now.year, now.month - idx);
      return BillingDateUtils.monthKeyFromDate(dt);
    });
    _selectedStartMonth = existing?.startMonth ?? _currentMonthKey;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mobileController.dispose();
    _feeController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final name = _nameController.text.trim();
    final mobile = _mobileController.text.trim();
    final fee = double.tryParse(_feeController.text.trim());

    if (name.isEmpty || mobile.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter customer name and mobile number'),
        ),
      );
      return;
    }

    if (fee == null || fee <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid monthly plan'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    if (_isEditing) {
      await widget.store.updateCustomer(
        customerId: widget.existingCustomer!.id,
        name: name,
        mobile: mobile,
        monthlyFee: fee,
        billingDay: _billingDay,
        updateCurrentMonthBill: _updateCurrentMonthBill,
      );
    } else {
      await widget.store.addCustomer(
        name: name,
        mobile: mobile,
        monthlyFee: fee,
        billingDay: _billingDay,
        startMonth: _selectedStartMonth,
      );
    }

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          _isEditing ? 'Customer updated' : 'Customer added successfully',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parsedFee = double.tryParse(_feeController.text.trim());
    final feeChanged = _isEditing &&
        parsedFee != null &&
        (parsedFee - widget.existingCustomer!.monthlyFee).abs() > 0.01;

    return AlertDialog(
      title: Text(_isEditing ? 'Edit Customer' : 'Add Customer'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Customer Name',
                hintText: 'Enter customer name',
                prefixIcon: Icon(Icons.person),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _mobileController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Mobile Number',
                hintText: 'Enter mobile number',
                prefixIcon: Icon(Icons.phone),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _feeController,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Monthly Plan Amount',
                hintText: 'Example: 300',
                prefixIcon: Icon(Icons.currency_rupee),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              initialValue: _billingDay,
              decoration: const InputDecoration(
                labelText: 'Monthly Due Day',
                prefixIcon: Icon(Icons.calendar_today),
                border: OutlineInputBorder(),
              ),
              items: List.generate(28, (i) => i + 1)
                  .map(
                    (day) => DropdownMenuItem(
                      value: day,
                      child: Text('Day $day of month'),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _billingDay = value);
                }
              },
            ),
            if (!_isEditing) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _recentMonths.contains(_selectedStartMonth)
                    ? _selectedStartMonth
                    : _currentMonthKey,
                decoration: const InputDecoration(
                  labelText: 'Billing Start Month',
                  prefixIcon: Icon(Icons.event_note),
                  border: OutlineInputBorder(),
                ),
                items: _recentMonths
                    .map(
                      (key) => DropdownMenuItem(
                        value: key,
                        child: Text(BillingDateUtils.formatMonthLabel(key)),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedStartMonth = value);
                  }
                },
              ),
            ],
            if (feeChanged) ...[
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _updateCurrentMonthBill,
                onChanged: (value) {
                  setState(() => _updateCurrentMonthBill = value ?? false);
                },
                title: Text(
                  'Update ${BillingDateUtils.formatMonthLabel(_currentMonthKey)} bill too',
                ),
                subtitle: const Text(
                  'Past month bills always remain unchanged.',
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _save,
          child: Text(_isEditing ? 'Update' : 'Save'),
        ),
      ],
    );
  }
}

Future<void> showRecordPaymentDialog({
  required BuildContext context,
  required KhataStore store,
  required Customer customer,
  double? totalDue,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _RecordPaymentDialog(
      store: store,
      customer: customer,
      totalDue: totalDue,
    ),
  );
}

class _RecordPaymentDialog extends StatefulWidget {
  final KhataStore store;
  final Customer customer;
  final double? totalDue;

  const _RecordPaymentDialog({
    required this.store,
    required this.customer,
    this.totalDue,
  });

  @override
  State<_RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<_RecordPaymentDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;
  var _selectedMethod = PaymentMethod.cash;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.totalDue != null && widget.totalDue! > 0
          ? widget.totalDue!.toStringAsFixed(0)
          : '',
    );
    _descriptionController = TextEditingController();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid amount')),
      );
      return;
    }

    setState(() => _isSaving = true);
    await widget.store.addCustomerPayment(
      customerId: widget.customer.id,
      amount: amount,
      method: _selectedMethod,
      description: _descriptionController.text,
    );

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Payment of ${formatRupees(amount)} (${_selectedMethod.label}) added',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalDue = widget.totalDue;

    return AlertDialog(
      title: Text('Add Payment • ${widget.customer.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Payment Amount',
                prefixText: '₹ ',
                hintText: 'Enter amount',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (totalDue != null && totalDue > 0)
                  ActionChip(
                    label: Text('Full Due (${formatRupees(totalDue)})'),
                    onPressed: () {
                      _amountController.text = totalDue.toStringAsFixed(0);
                    },
                  ),
                ActionChip(
                  label: Text(
                    '1 Month (${formatRupees(widget.customer.monthlyFee)})',
                  ),
                  onPressed: () {
                    _amountController.text =
                        widget.customer.monthlyFee.toStringAsFixed(0);
                  },
                ),
                ActionChip(
                  label: Text(
                    '2 Months (${formatRupees(widget.customer.monthlyFee * 2)})',
                  ),
                  onPressed: () {
                    _amountController.text =
                        (widget.customer.monthlyFee * 2).toStringAsFixed(0);
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Payment Method',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: PaymentMethod.values.map((method) {
                return ChoiceChip(
                  label: Text(method.label),
                  selected: _selectedMethod == method,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => _selectedMethod = method);
                    }
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _descriptionController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (Optional)',
                hintText: 'e.g., Dec cable bill / advance',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
