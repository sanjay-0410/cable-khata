import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/khata_store.dart';
import '../utils/formatters.dart';

Future<void> showAutoReminderSheet({
  required BuildContext context,
  required KhataStore store,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AutoReminderSheet(store: store),
  );
}

class _AutoReminderSheet extends StatelessWidget {
  final KhataStore store;

  const _AutoReminderSheet({required this.store});

  Future<void> _sendSms(
    BuildContext context,
    PendingCustomerSummary item,
  ) async {
    final customer = item.customer;
    final ledger = item.ledger;
    final message =
        'Hello ${customer.name}, your cable TV bill reminder from '
        '${store.businessName}. Pending amount: ${formatRupees(ledger.totalDue)}'
        '${ledger.unpaidMonthsCount > 1 ? ' (${ledger.unpaidMonthsCount} unpaid months)' : ''}. '
        'Please make the payment. Thank you.';

    final uri = Uri(
      scheme: 'sms',
      path: customer.mobile,
      queryParameters: {'body': message},
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
      await store.markRemindedToday(customer.id);
    } else {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open the messaging app')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final dueList = store.getDueRemindersForToday();
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Month-End Due Reminders',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (dueList.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'All due customers have been reminded today!',
                        style: TextStyle(fontSize: 15),
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: dueList.length,
                      itemBuilder: (context, index) {
                        final item = dueList[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Text(
                              item.customer.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              'Due ${formatRupees(item.ledger.totalDue)} • '
                              '${item.customer.mobile}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: () =>
                                      store.markRemindedToday(item.customer.id),
                                  child: const Text('Skip'),
                                ),
                                ElevatedButton.icon(
                                  onPressed: () => _sendSms(context, item),
                                  icon: const Icon(Icons.sms, size: 16),
                                  label: const Text('Send'),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
