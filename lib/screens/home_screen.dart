import 'package:flutter/material.dart';

import '../services/khata_store.dart';
import '../utils/formatters.dart';
import '../widgets/auto_reminder_sheet.dart';
import '../widgets/khata_dialogs.dart';
import 'customer_details_screen.dart';
import 'customers_screen.dart';
import 'lent_borrowed_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'transactions_screen.dart';

class HomeScreen extends StatefulWidget {
  final KhataStore store;

  const HomeScreen({super.key, required this.store});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  String get _currentTitle {
    switch (_selectedIndex) {
      case 0:
        return widget.store.businessName;
      case 1:
        return 'Customers';
      case 4:
        return 'Settings';
      default:
        return widget.store.businessName;
    }
  }

  Widget _buildHomeTab() {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final metrics = widget.store.getDashboardMetrics();
        final customers = widget.store.customers;
        final dueReminders = widget.store.autoRemindersEnabled
            ? widget.store.getDueRemindersForToday()
            : const <PendingCustomerSummary>[];

        return ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Business Overview',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ReportsScreen(store: widget.store),
                                ),
                              );
                            },
                            icon: const Icon(Icons.bar_chart_rounded, size: 18),
                            label: Text(
                              'This month: ${formatRupees(metrics.monthReceived)}',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _DashboardMetricTile(
                              title: 'Received Today',
                              amount: formatRupees(metrics.todayReceived),
                              subtitle:
                                  '${metrics.todayPaymentCount} payment${metrics.todayPaymentCount == 1 ? '' : 's'}',
                              icon: Icons.arrow_downward,
                              accentColor: Colors.green.shade700,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DashboardMetricTile(
                              title: "Today's Pending",
                              amount: formatRupees(metrics.todayPending),
                              subtitle:
                                  '${metrics.dueTodayCount} due this cycle',
                              icon: Icons.schedule,
                              accentColor: Colors.orange.shade800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _DashboardMetricTile(
                              title: 'Total Dues',
                              amount:
                                  formatRupees(metrics.totalOutstandingDues),
                              subtitle:
                                  '${metrics.customersWithDuesCount} customer${metrics.customersWithDuesCount == 1 ? '' : 's'} pending',
                              icon: Icons.account_balance_wallet_outlined,
                              accentColor: Colors.red.shade700,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DashboardMetricTile(
                              title: 'Total Customers',
                              amount: '${metrics.totalCustomers}',
                              subtitle: metrics.totalAdvanceCredit > 0.001
                                  ? 'Adv ${formatRupees(metrics.totalAdvanceCredit)}'
                                  : 'Active accounts',
                              icon: Icons.people_outline,
                              accentColor: Colors.blue.shade700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (dueReminders.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Card(
                  color: Colors.orange.shade50,
                  child: ListTile(
                    leading: Icon(
                      Icons.notifications_active_outlined,
                      color: Colors.orange.shade800,
                    ),
                    title: Text(
                      '${dueReminders.length} due reminder${dueReminders.length == 1 ? '' : 's'} ready',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text('Tap to send automatic SMS reminders'),
                    trailing: FilledButton(
                      onPressed: () => showAutoReminderSheet(
                        context: context,
                        store: widget.store,
                      ),
                      child: const Text('Remind'),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Customers',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => _selectedIndex = 1);
                    },
                    child: const Text('View All'),
                  ),
                ],
              ),
            ),
            if (customers.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.people_outline,
                      size: 64,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No customers yet',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Add your first cable customer',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () => showCustomerFormDialog(
                        context: context,
                        store: widget.store,
                      ),
                      icon: const Icon(Icons.person_add),
                      label: const Text('Add Customer'),
                    ),
                  ],
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                itemCount: customers.length,
                itemBuilder: (context, index) {
                  final customer = customers[index];
                  final ledger = widget.store.ledgerFor(customer);
                  return CustomerListCard(
                    customer: customer,
                    ledger: ledger,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CustomerDetailsScreen(
                            store: widget.store,
                            customerId: customer.id,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildBody() {
    switch (_selectedIndex) {
      case 0:
        return _buildHomeTab();
      case 1:
        return CustomersView(store: widget.store);
      case 2:
        return TransactionsScreen(store: widget.store);
      case 3:
        return LentBorrowedScreen(store: widget.store);
      case 4:
        return SettingsTabView(store: widget.store);
      default:
        return _buildHomeTab();
    }
  }

  @override
  Widget build(BuildContext context) {
    final showRootAppBar = _selectedIndex != 2 && _selectedIndex != 3;

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        return Scaffold(
          appBar: showRootAppBar
              ? AppBar(
                  title: Text(
                    _currentTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  actions: _selectedIndex == 0
                      ? [
                          IconButton(
                            tooltip: 'Reports & Analytics',
                            icon: const Icon(Icons.bar_chart_rounded),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ReportsScreen(store: widget.store),
                                ),
                              );
                            },
                          ),
                          IconButton(
                            tooltip: 'Search Customers',
                            icon: const Icon(Icons.search),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      CustomerSearchScreen(store: widget.store),
                                ),
                              );
                            },
                          ),
                        ]
                      : null,
                )
              : null,
          body: _buildBody(),
          floatingActionButton: _selectedIndex == 0 || _selectedIndex == 1
              ? FloatingActionButton.extended(
                  onPressed: () => showCustomerFormDialog(
                    context: context,
                    store: widget.store,
                  ),
                  icon: const Icon(Icons.person_add),
                  label: const Text('Add Customer'),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() => _selectedIndex = index);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.people_outline),
                selectedIcon: Icon(Icons.people),
                label: 'Customers',
              ),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long),
                label: 'Transactions',
              ),
              NavigationDestination(
                icon: Icon(Icons.swap_horiz_outlined),
                selectedIcon: Icon(Icons.swap_horiz),
                label: 'Lent & Borrowed',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Settings',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DashboardMetricTile extends StatelessWidget {
  final String title;
  final String amount;
  final String subtitle;
  final IconData icon;
  final Color accentColor;

  const _DashboardMetricTile({
    required this.title,
    required this.amount,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: accentColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            amount,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
