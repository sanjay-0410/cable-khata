import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../models/ledger_record.dart';
import '../services/khata_store.dart';
import '../utils/formatters.dart';

enum TransactionFilter { all, customerPayment, lentBorrowed, others }

class TransactionsScreen extends StatefulWidget {
  final KhataStore store;

  const TransactionsScreen({super.key, required this.store});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final TextEditingController _searchController = TextEditingController();
  TransactionFilter _filter = TransactionFilter.all;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showAddOtherTransactionDialog() async {
    final nameController = TextEditingController();
    final amountController = TextEditingController();
    final descriptionController = TextEditingController();
    var isIncome = false;
    var selectedMethod = PaymentMethod.cash;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Other Transaction'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Expense')),
                        ButtonSegment(value: true, label: Text('Income')),
                      ],
                      selected: {isIncome},
                      onSelectionChanged: (selection) {
                        setDialogState(() => isIncome = selection.first);
                      },
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Title / Party Name',
                        hintText: 'e.g., Cable Wire, Booster Repair',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Amount',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<PaymentMethod>(
                      initialValue: selectedMethod,
                      decoration: const InputDecoration(
                        labelText: 'Payment Method',
                        border: OutlineInputBorder(),
                      ),
                      items: PaymentMethod.values
                          .map(
                            (m) => DropdownMenuItem(
                              value: m,
                              child: Text(m.label),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedMethod = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descriptionController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description (Optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final name = nameController.text.trim();
                    final amount = double.tryParse(amountController.text.trim());
                    if (name.isEmpty || amount == null || amount <= 0) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a title and valid amount'),
                        ),
                      );
                      return;
                    }

                    await widget.store.addOtherTransaction(
                      name: name,
                      amount: amount,
                      isIncome: isIncome,
                      method: selectedMethod,
                      description: descriptionController.text,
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

    nameController.dispose();
    amountController.dispose();
    descriptionController.dispose();
  }

  bool _matchesFilter(AppTransaction tx) {
    switch (_filter) {
      case TransactionFilter.all:
        return true;
      case TransactionFilter.customerPayment:
        return tx.type == 'Customer Payment';
      case TransactionFilter.lentBorrowed:
        return tx.type == 'Money Lent' ||
            tx.type == 'Money Borrowed' ||
            tx.type == 'Lent Repayment' ||
            tx.type == 'Borrowed Repayment';
      case TransactionFilter.others:
        return tx.type == 'Other Income' || tx.type == 'Other Expense';
    }
  }

  Future<void> _confirmDeleteTransaction(AppTransaction tx) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Transaction'),
        content: Text(
          'Delete "${tx.name}" (${formatRupees(tx.amount)})? '
          'If this is a customer payment, their due balance will also update.',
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
    await widget.store.deleteTransaction(tx.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Transaction deleted')),
    );
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'Money Lent':
      case 'Other Expense':
      case 'Borrowed Repayment':
        return Icons.arrow_upward;
      case 'Money Borrowed':
      case 'Lent Repayment':
      case 'Other Income':
        return Icons.arrow_downward;
      default:
        return Icons.payments;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Transactions',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Add Other Transaction',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: _showAddOtherTransactionDialog,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final query = _searchController.text.trim().toLowerCase();
          final sorted = List<AppTransaction>.from(widget.store.transactions)
            ..sort((a, b) => b.date.compareTo(a.date));

          final filtered = sorted.where((tx) {
            if (!_matchesFilter(tx)) return false;
            if (query.isEmpty) return true;
            return tx.name.toLowerCase().contains(query) ||
                tx.type.toLowerCase().contains(query) ||
                tx.description.toLowerCase().contains(query);
          }).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search transactions',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            onPressed: _searchController.clear,
                            icon: const Icon(Icons.clear),
                          )
                        : null,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    _chip(TransactionFilter.all, 'All'),
                    const SizedBox(width: 8),
                    _chip(TransactionFilter.customerPayment, 'Customer Bills'),
                    const SizedBox(width: 8),
                    _chip(TransactionFilter.lentBorrowed, 'Lent & Borrowed'),
                    const SizedBox(width: 8),
                    _chip(TransactionFilter.others, 'Others'),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          widget.store.transactions.isEmpty
                              ? 'No transactions yet'
                              : 'No matching transactions',
                          style: const TextStyle(fontSize: 17),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final tx = filtered[index];
                          final amountColor = tx.isIncoming
                              ? Colors.green.shade700
                              : Colors.red.shade700;
                          final prefix = tx.isIncoming ? '+' : '-';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: CircleAvatar(
                                child: Icon(_iconForType(tx.type)),
                              ),
                              title: Text(
                                tx.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tx.method != null
                                        ? '${tx.type} • ${tx.method}'
                                        : tx.type,
                                  ),
                                  if (tx.description.isNotEmpty)
                                    Text(
                                      tx.description,
                                      style: TextStyle(
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                  Text(
                                    'Date: ${formatDateTime(tx.date)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$prefix${formatRupees(tx.amount)}',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: amountColor,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete Transaction',
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 20,
                                    ),
                                    onPressed: () =>
                                        _confirmDeleteTransaction(tx),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(TransactionFilter filter, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == filter,
      onSelected: (selected) {
        if (selected) setState(() => _filter = filter);
      },
    );
  }
}
