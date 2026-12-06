import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/customer.dart';
import '../services/khata_store.dart';
import '../utils/formatters.dart';
import '../widgets/khata_dialogs.dart';

class CustomerDetailsScreen extends StatefulWidget {
  final KhataStore store;
  final String customerId;

  const CustomerDetailsScreen({
    super.key,
    required this.store,
    required this.customerId,
  });

  @override
  State<CustomerDetailsScreen> createState() => _CustomerDetailsScreenState();
}

class _CustomerDetailsScreenState extends State<CustomerDetailsScreen> {
  Future<void> _sendReminder(Customer customer, CustomerLedger ledger) async {
    final pendingText = ledger.totalDue > 0.001
        ? 'Pending amount: ${formatRupees(ledger.totalDue)}'
            '${ledger.unpaidMonthsCount > 1 ? ' (${ledger.unpaidMonthsCount} unpaid months)' : ''}.'
        : 'Monthly plan: ${formatRupees(customer.monthlyFee)}.';

    final message =
        'Hello ${customer.name}, your cable TV bill reminder from '
        '${widget.store.businessName}. $pendingText Please make the payment. Thank you.';

    final uri = Uri(
      scheme: 'sms',
      path: customer.mobile,
      queryParameters: {'body': message},
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open the messaging app')),
      );
    }
  }

  Future<void> _showAddOrEditMonthBillDialog(
    Customer customer, {
    MonthlyBill? existingBill,
  }) async {
    final now = DateTime.now();
    final monthOptions = List<String>.generate(12, (i) {
      final dt = DateTime(now.year, now.month - i);
      return BillingDateUtils.monthKeyFromDate(dt);
    });

    var selectedMonth =
        existingBill?.monthKey ?? BillingDateUtils.monthKeyFromDate(now);
    if (!monthOptions.contains(selectedMonth)) {
      monthOptions.insert(0, selectedMonth);
    }

    final amountController = TextEditingController(
      text: (existingBill?.amount ?? customer.monthlyFee).toStringAsFixed(0),
    );

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                existingBill != null
                    ? 'Edit ${BillingDateUtils.formatMonthLabel(existingBill.monthKey)} Bill'
                    : 'Add / Adjust Monthly Bill',
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedMonth,
                    decoration: const InputDecoration(
                      labelText: 'Month',
                      border: OutlineInputBorder(),
                    ),
                    items: monthOptions
                        .map(
                          (key) => DropdownMenuItem(
                            value: key,
                            child: Text(BillingDateUtils.formatMonthLabel(key)),
                          ),
                        )
                        .toList(),
                    onChanged: existingBill != null
                        ? null
                        : (value) {
                            if (value != null) {
                              setDialogState(() => selectedMonth = value);
                            }
                          },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Bill Amount',
                      prefixText: '₹ ',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final amount = double.tryParse(amountController.text.trim());
                    if (amount == null || amount < 0) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a valid bill amount'),
                        ),
                      );
                      return;
                    }

                    await widget.store.addOrUpdateMonthlyBill(
                      customerId: customer.id,
                      monthKey: selectedMonth,
                      amount: amount,
                    );

                    if (!dialogContext.mounted) return;
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();
  }

  Future<void> _confirmDeletePayment(CustomerPayment payment) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Payment'),
        content: Text(
          'Remove payment of ${formatRupees(payment.amount)} from history?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    await widget.store.deleteCustomerPayment(payment.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Payment removed')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final customer = widget.store.customerById(widget.customerId);
        if (customer == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Customer Details')),
            body: const Center(child: Text('Customer no longer exists.')),
          );
        }

        final payments = widget.store.paymentsForCustomer(customer.id);
        final ledger = widget.store.ledgerFor(customer);
        final initial =
            customer.name.isNotEmpty ? customer.name[0].toUpperCase() : '?';

        return Scaffold(
          appBar: AppBar(
            title: Text(customer.name),
            actions: [
              IconButton(
                tooltip: 'Edit Customer',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => showCustomerFormDialog(
                  context: context,
                  store: widget.store,
                  existingCustomer: customer,
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        child: Text(
                          initial,
                          style: const TextStyle(fontSize: 22),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              customer.name,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              customer.mobile,
                              style: TextStyle(
                                fontSize: 15,
                                color: Colors.grey.shade700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Plan: ${formatRupees(customer.monthlyFee)}/mo • '
                              'Due day: ${customer.billingDay}',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Account Summary',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      _summaryRow(
                        'Monthly Plan',
                        formatRupees(customer.monthlyFee),
                      ),
                      const SizedBox(height: 10),
                      _summaryRow(
                        'Total Billed (${ledger.monthStatuses.length} mo)',
                        formatRupees(ledger.totalBilled),
                      ),
                      const SizedBox(height: 10),
                      _summaryRow(
                        'Total Paid',
                        formatRupees(ledger.totalPaid),
                      ),
                      const Divider(height: 26),
                      if (ledger.advanceCredit > 0.001)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Advance Credit',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              formatRupees(ledger.advanceCredit),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue.shade700,
                              ),
                            ),
                          ],
                        )
                      else
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              ledger.unpaidMonthsCount > 1
                                  ? 'Total Due (${ledger.unpaidMonthsCount} months)'
                                  : 'Total Due',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              formatRupees(ledger.totalDue),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: ledger.totalDue > 0.001
                                    ? Colors.red.shade700
                                    : Colors.green.shade700,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => showRecordPaymentDialog(
                        context: context,
                        store: widget.store,
                        customer: customer,
                        totalDue: ledger.totalDue,
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('Add Payment'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _sendReminder(customer, ledger),
                      icon: const Icon(Icons.notifications_outlined),
                      label: const Text('Send Reminder'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Monthly Bills',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                  TextButton.icon(
                    onPressed: () => _showAddOrEditMonthBillDialog(customer),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add/Edit Month'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ...ledger.monthStatuses.reversed.map((status) {
                final Color badgeColor;
                final String badgeText;
                switch (status.state) {
                  case BillMonthState.paid:
                    badgeColor = Colors.green.shade700;
                    badgeText = 'Paid';
                    break;
                  case BillMonthState.partial:
                    badgeColor = Colors.orange.shade800;
                    badgeText = 'Due ${formatRupees(status.remaining)}';
                    break;
                  case BillMonthState.unpaid:
                    badgeColor = Colors.red.shade700;
                    badgeText = 'Unpaid';
                    break;
                }

                return Card(
                  child: ListTile(
                    title: Text(
                      BillingDateUtils.formatMonthLabel(status.bill.monthKey),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Bill ${formatRupees(status.bill.amount)} • '
                      'Paid ${formatRupees(status.paidAmount)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              color: badgeColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _showAddOrEditMonthBillDialog(
                            customer,
                            existingBill: status.bill,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 20),
              const Text(
                'Payment History',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              if (payments.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text(
                      'No payments yet',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              else
                ...payments.map((payment) {
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.check)),
                      title: Text(
                        '${formatRupees(payment.amount)} • ${payment.method.label}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (payment.description.isNotEmpty)
                            Text(payment.description),
                          Text(
                            formatDateTime(payment.date),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _confirmDeletePayment(payment),
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}
