import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../services/khata_store.dart';
import '../utils/formatters.dart';
import '../widgets/khata_dialogs.dart';
import 'customer_details_screen.dart';

enum CustomerFilter { all, pending, settled, advance }

class CustomersView extends StatefulWidget {
  final KhataStore store;
  final bool autofocusSearch;

  const CustomersView({
    super.key,
    required this.store,
    this.autofocusSearch = false,
  });

  @override
  State<CustomersView> createState() => _CustomersViewState();
}

class _CustomersViewState extends State<CustomersView> {
  final TextEditingController _searchController = TextEditingController();
  CustomerFilter _filter = CustomerFilter.all;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmDeleteCustomer(Customer customer) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Customer'),
          content: Text(
            'Are you sure you want to delete ${customer.name}? '
            'Their customer profile and payment records will be removed.',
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
        );
      },
    );

    if (confirm != true) return;
    await widget.store.deleteCustomer(customer.id);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Customer deleted')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final query = _searchController.text.trim().toLowerCase();
        final allCustomers = widget.store.customers;

        final filtered = allCustomers.where((customer) {
          final matchesQuery = query.isEmpty ||
              customer.name.toLowerCase().contains(query) ||
              customer.mobile.toLowerCase().contains(query);
          if (!matchesQuery) return false;

          final ledger = widget.store.ledgerFor(customer);
          switch (_filter) {
            case CustomerFilter.all:
              return true;
            case CustomerFilter.pending:
              return ledger.totalDue > 0.001;
            case CustomerFilter.settled:
              return ledger.totalDue <= 0.001 && ledger.advanceCredit <= 0.001;
            case CustomerFilter.advance:
              return ledger.advanceCredit > 0.001;
          }
        }).toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchController,
                autofocus: widget.autofocusSearch,
                decoration: InputDecoration(
                  hintText: 'Search customer by name or mobile',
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
                  _buildFilterChip(CustomerFilter.all, 'All'),
                  const SizedBox(width: 8),
                  _buildFilterChip(CustomerFilter.pending, 'Pending Due'),
                  const SizedBox(width: 8),
                  _buildFilterChip(CustomerFilter.settled, 'Settled'),
                  const SizedBox(width: 8),
                  _buildFilterChip(CustomerFilter.advance, 'Advance'),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.people_outline,
                            size: 68,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            allCustomers.isEmpty
                                ? 'No customers yet'
                                : 'No matching customers',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (allCustomers.isEmpty) ...[
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: () => showCustomerFormDialog(
                                context: context,
                                store: widget.store,
                              ),
                              icon: const Icon(Icons.person_add),
                              label: const Text('Add Customer'),
                            ),
                          ],
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final customer = filtered[index];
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
                          onEdit: () => showCustomerFormDialog(
                            context: context,
                            store: widget.store,
                            existingCustomer: customer,
                          ),
                          onAddPayment: () => showRecordPaymentDialog(
                            context: context,
                            store: widget.store,
                            customer: customer,
                            totalDue: ledger.totalDue,
                          ),
                          onDelete: () => _confirmDeleteCustomer(customer),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterChip(CustomerFilter filter, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == filter,
      onSelected: (selected) {
        if (selected) {
          setState(() => _filter = filter);
        }
      },
    );
  }
}

class CustomerListCard extends StatelessWidget {
  final Customer customer;
  final CustomerLedger ledger;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onAddPayment;
  final VoidCallback? onDelete;

  const CustomerListCard({
    super.key,
    required this.customer,
    required this.ledger,
    required this.onTap,
    this.onEdit,
    this.onAddPayment,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final initial =
        customer.name.isNotEmpty ? customer.name[0].toUpperCase() : '?';

    final String statusText;
    final Color statusColor;
    if (ledger.totalDue > 0.001) {
      statusText = 'Due ${formatRupees(ledger.totalDue)}';
      statusColor = Colors.red.shade700;
    } else if (ledger.advanceCredit > 0.001) {
      statusText = 'Adv ${formatRupees(ledger.advanceCredit)}';
      statusColor = Colors.blue.shade700;
    } else {
      statusText = 'Paid';
      statusColor = Colors.green.shade700;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(child: Text(initial)),
        title: Text(
          customer.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${customer.mobile} • Plan ${formatRupees(customer.monthlyFee)}/mo',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                statusText,
                style: TextStyle(
                  color: statusColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            if (onEdit != null || onDelete != null || onAddPayment != null)
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'payment') onAddPayment?.call();
                  if (value == 'edit') onEdit?.call();
                  if (value == 'delete') onDelete?.call();
                },
                itemBuilder: (_) => [
                  if (onAddPayment != null)
                    const PopupMenuItem(
                      value: 'payment',
                      child: Text('Add Payment'),
                    ),
                  if (onEdit != null)
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit Customer'),
                    ),
                  if (onDelete != null)
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete'),
                    ),
                ],
              ),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

class CustomerSearchScreen extends StatelessWidget {
  final KhataStore store;

  const CustomerSearchScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Search Customers',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: CustomersView(store: store, autofocusSearch: true),
    );
  }
}
