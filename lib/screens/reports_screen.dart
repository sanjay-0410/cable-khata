import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../services/khata_store.dart';
import '../utils/formatters.dart';
import 'customer_details_screen.dart';

class ReportsScreen extends StatefulWidget {
  final KhataStore store;

  const ReportsScreen({super.key, required this.store});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late String _selectedMonthKey;

  @override
  void initState() {
    super.initState();
    _selectedMonthKey = BillingDateUtils.monthKeyFromDate(DateTime.now());
  }

  void _shiftMonth(int delta) {
    final current = BillingDateUtils.parseMonthKey(_selectedMonthKey);
    final shifted = DateTime(current.year, current.month + delta);
    setState(() {
      _selectedMonthKey = BillingDateUtils.monthKeyFromDate(shifted);
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Reports & Analytics',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.bar_chart), text: 'Collections'),
              Tab(icon: Icon(Icons.pending_actions), text: 'Pending Dues'),
            ],
          ),
        ),
        body: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final summary = widget.store.getReportSummary(
              monthKey: _selectedMonthKey,
            );
            return TabBarView(
              children: [
                _CollectionsTab(
                  summary: summary,
                  onPreviousMonth: () => _shiftMonth(-1),
                  onNextMonth: () => _shiftMonth(1),
                ),
                _PendingDuesTab(
                  store: widget.store,
                  summary: summary,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CollectionsTab extends StatelessWidget {
  final ReportSummary summary;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;

  const _CollectionsTab({
    required this.summary,
    required this.onPreviousMonth,
    required this.onNextMonth,
  });

  @override
  Widget build(BuildContext context) {
    final progress = summary.monthlyBilled > 0
        ? (summary.monthlyReceived / summary.monthlyBilled).clamp(0.0, 1.0)
        : 0.0;
    final progressPct = (progress * 100).toStringAsFixed(0);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: onPreviousMonth,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  BillingDateUtils.formatMonthLabel(summary.monthKey),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  onPressed: onNextMonth,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Today',
                value: formatRupees(summary.dailyReceived),
                color: Colors.green.shade700,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'Last 7 Days',
                value: formatRupees(summary.weeklyReceived),
                color: Colors.blue.shade700,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                label: 'This Month',
                value: formatRupees(summary.monthlyReceived),
                color: Colors.indigo.shade700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Monthly Collection Progress',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '$progressPct%',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 8),
                Text(
                  'Collected ${formatRupees(summary.monthlyReceived)} of '
                  '${formatRupees(summary.monthlyBilled)} billed',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Income & Expenses (Selected Month)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _keyValueRow(
                  'Total Income',
                  formatRupees(summary.businessIncome),
                  Colors.green.shade700,
                ),
                const SizedBox(height: 8),
                _keyValueRow(
                  'Total Expenses / Outflow',
                  formatRupees(summary.businessExpenses),
                  Colors.red.shade700,
                ),
                const Divider(height: 22),
                _keyValueRow(
                  'Net Cash Flow',
                  formatRupees(summary.netCashFlow),
                  summary.netCashFlow >= 0
                      ? Colors.blue.shade700
                      : Colors.red.shade700,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'By Payment Method',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                ...PaymentMethod.values.map((method) {
                  final amount = summary.paymentMethodTotals[method] ?? 0;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(method.label),
                        Text(
                          formatRupees(amount),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Last 7 Days Collections',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                ...summary.last7Days.map((day) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(formatShortDate(day.date)),
                        Text(
                          '${day.paymentCount} payment${day.paymentCount == 1 ? '' : 's'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        Text(
                          formatRupees(day.amount),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _keyValueRow(String label, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }
}

class _PendingDuesTab extends StatelessWidget {
  final KhataStore store;
  final ReportSummary summary;

  const _PendingDuesTab({
    required this.store,
    required this.summary,
  });

  @override
  Widget build(BuildContext context) {
    if (summary.pendingCustomers.isEmpty) {
      return const Center(
        child: Text(
          'All customer accounts are settled!',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.red.shade50,
                child: Icon(Icons.warning_amber, color: Colors.red.shade700),
              ),
              title: Text(
                '${summary.pendingCustomers.length} customer'
                '${summary.pendingCustomers.length == 1 ? '' : 's'} with pending dues',
              ),
              trailing: Text(
                formatRupees(summary.totalPendingDues),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.red.shade700,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: summary.pendingCustomers.length,
            itemBuilder: (context, index) {
              final item = summary.pendingCustomers[index];
              final customer = item.customer;
              final ledger = item.ledger;

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      customer.name.isNotEmpty
                          ? customer.name[0].toUpperCase()
                          : '?',
                    ),
                  ),
                  title: Text(
                    customer.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${customer.mobile} • ${ledger.unpaidMonthsCount} unpaid month'
                    '${ledger.unpaidMonthsCount == 1 ? '' : 's'}',
                  ),
                  trailing: Text(
                    formatRupees(ledger.totalDue),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.red.shade700,
                    ),
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CustomerDetailsScreen(
                          store: store,
                          customerId: customer.id,
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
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
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
