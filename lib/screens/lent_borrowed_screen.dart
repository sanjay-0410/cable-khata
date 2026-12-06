import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../models/ledger_record.dart';
import '../services/khata_store.dart';
import '../utils/formatters.dart';

class LentBorrowedScreen extends StatelessWidget {
  final KhataStore store;

  const LentBorrowedScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Lent & Borrowed',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final metrics = store.getDashboardMetrics();
          final net =
              metrics.totalLentOutstanding - metrics.totalBorrowedOutstanding;
          final lentActive =
              store.lentRecords.where((r) => !r.isSettled).length;
          final borrowedActive =
              store.borrowedRecords.where((r) => !r.isSettled).length;
          final combinedRecent = <LentBorrowedRecord>[
            ...store.lentRecords,
            ...store.borrowedRecords,
          ]..sort((a, b) => b.date.compareTo(a.date));

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Net Lending & Borrowing',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _HubStatTile(
                              label: 'To Receive',
                              value: formatRupees(metrics.totalLentOutstanding),
                              color: Colors.green.shade700,
                              icon: Icons.arrow_upward,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _HubStatTile(
                              label: 'To Repay',
                              value: formatRupees(
                                metrics.totalBorrowedOutstanding,
                              ),
                              color: Colors.red.shade700,
                              icon: Icons.arrow_downward,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 22),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Net Balance',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${net >= 0 ? '+' : '-'}${formatRupees(net.abs())}',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: net >= 0
                                  ? Colors.green.shade700
                                  : Colors.red.shade700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.green.shade50,
                    child: Icon(
                      Icons.arrow_upward,
                      color: Colors.green.shade700,
                    ),
                  ),
                  title: const Text(
                    'Money Lent',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'To receive: ${formatRupees(metrics.totalLentOutstanding)} • '
                    '$lentActive active',
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LentBorrowedListScreen(
                          store: store,
                          type: LentBorrowedType.lent,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.red.shade50,
                    child: Icon(
                      Icons.arrow_downward,
                      color: Colors.red.shade700,
                    ),
                  ),
                  title: const Text(
                    'Money Borrowed',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'To repay: ${formatRupees(metrics.totalBorrowedOutstanding)} • '
                    '$borrowedActive active',
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LentBorrowedListScreen(
                          store: store,
                          type: LentBorrowedType.borrowed,
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (combinedRecent.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Recent Records',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...combinedRecent.take(5).map((record) {
                  final isLent = record.type == LentBorrowedType.lent;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Icon(
                          isLent ? Icons.arrow_upward : Icons.arrow_downward,
                        ),
                      ),
                      title: Text(
                        record.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${isLent ? 'Lent' : 'Borrowed'} • ${record.category} • '
                        '${record.isSettled ? 'Settled' : 'Rem ${formatRupees(record.remainingAmount)}'}',
                      ),
                      trailing: Text(
                        formatRupees(record.amount),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => LentBorrowedListScreen(
                              store: store,
                              type: record.type,
                            ),
                          ),
                        );
                      },
                    ),
                  );
                }),
              ],
            ],
          );
        },
      ),
    );
  }
}

class LentBorrowedListScreen extends StatefulWidget {
  final KhataStore store;
  final LentBorrowedType type;

  const LentBorrowedListScreen({
    super.key,
    required this.store,
    required this.type,
  });

  @override
  State<LentBorrowedListScreen> createState() => _LentBorrowedListScreenState();
}

class _LentBorrowedListScreenState extends State<LentBorrowedListScreen> {
  static const List<String> _categories = [
    'Personal',
    'Business',
    'Equipment',
    'Others',
  ];

  bool get _isLent => widget.type == LentBorrowedType.lent;

  Future<void> _showAddRecordDialog() async {
    final nameController = TextEditingController();
    final amountController = TextEditingController();
    final descriptionController = TextEditingController();
    var selectedCategory = 'Personal';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(_isLent ? 'Add Money Lent' : 'Add Money Borrowed'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Person Name',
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
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                      ),
                      items: _categories
                          .map(
                            (cat) => DropdownMenuItem(
                              value: cat,
                              child: Text(cat),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedCategory = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descriptionController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                        hintText: 'Enter note or description',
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
                          content: Text('Please enter a name and valid amount'),
                        ),
                      );
                      return;
                    }

                    await widget.store.addLentBorrowed(
                      type: widget.type,
                      name: name,
                      amount: amount,
                      category: selectedCategory,
                      description: descriptionController.text,
                    );

                    if (!dialogContext.mounted) return;
                    Navigator.pop(dialogContext);

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _isLent
                              ? '${formatRupees(amount)} lent to $name'
                              : '${formatRupees(amount)} borrowed from $name',
                        ),
                      ),
                    );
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

  Future<void> _showRepaymentDialog(LentBorrowedRecord record) async {
    final amountController = TextEditingController(
      text: record.remainingAmount.toStringAsFixed(0),
    );
    final noteController = TextEditingController();
    var method = PaymentMethod.cash;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('Record Repayment • ${record.name}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Remaining balance: ${formatRupees(record.remainingAmount)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Repayment Amount',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<PaymentMethod>(
                      initialValue: method,
                      decoration: const InputDecoration(
                        labelText: 'Method',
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
                        if (value != null) setDialogState(() => method = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteController,
                      decoration: const InputDecoration(
                        labelText: 'Note (Optional)',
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
                    final amount = double.tryParse(amountController.text.trim());
                    if (amount == null || amount <= 0) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a valid amount'),
                        ),
                      );
                      return;
                    }

                    await widget.store.recordLentBorrowedRepayment(
                      recordId: record.id,
                      type: widget.type,
                      amount: amount,
                      method: method,
                      description: noteController.text,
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
    noteController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isLent ? 'Money Lent' : 'Money Borrowed'),
      ),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final records = _isLent
              ? widget.store.lentRecords
              : widget.store.borrowedRecords;

          if (records.isEmpty) {
            return Center(
              child: Text(
                _isLent
                    ? 'No money lent records yet'
                    : 'No money borrowed records yet',
                style: const TextStyle(fontSize: 18),
              ),
            );
          }

          final totalRemaining = records.fold<double>(
            0,
            (sum, r) => sum + r.remainingAmount,
          );

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Icon(
                        _isLent ? Icons.arrow_upward : Icons.arrow_downward,
                      ),
                    ),
                    title: Text(
                      _isLent ? 'Total Pending to Receive' : 'Total Pending to Repay',
                    ),
                    trailing: Text(
                      formatRupees(totalRemaining),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                  itemCount: records.length,
                  itemBuilder: (context, index) {
                    final record = records[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  child: Icon(
                                    _isLent
                                        ? Icons.arrow_upward
                                        : Icons.arrow_downward,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        record.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      Text(
                                        '${record.category} • ${formatShortDate(record.date)}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatRupees(record.amount),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            if (record.description.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(record.description),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (record.isSettled
                                            ? Colors.green
                                            : Colors.orange)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    record.isSettled
                                        ? 'Settled'
                                        : 'Remaining ${formatRupees(record.remainingAmount)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: record.isSettled
                                          ? Colors.green.shade800
                                          : Colors.orange.shade900,
                                    ),
                                  ),
                                ),
                                Row(
                                  children: [
                                    if (!record.isSettled)
                                      TextButton(
                                        onPressed: () =>
                                            _showRepaymentDialog(record),
                                        child: const Text('Repayment'),
                                      ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () =>
                                          widget.store.deleteLentBorrowed(
                                        recordId: record.id,
                                        type: widget.type,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddRecordDialog,
        icon: const Icon(Icons.add),
        label: Text(_isLent ? 'Add Lent' : 'Add Borrowed'),
      ),
    );
  }
}

class _HubStatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _HubStatTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
