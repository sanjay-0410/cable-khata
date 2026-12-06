import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/khata_store.dart';
import '../utils/formatters.dart';
import 'khatabook_import_screen.dart';
import 'reports_screen.dart';

class SettingsTabView extends StatelessWidget {
  final KhataStore store;

  const SettingsTabView({super.key, required this.store});

  Future<void> _editBusinessProfile(BuildContext context) async {
    final nameController = TextEditingController(text: store.businessName);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Business Name'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: 'Business / Operator Name',
            border: OutlineInputBorder(),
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
              if (name.isEmpty) return;
              await store.updateSettings(businessName: name);
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    nameController.dispose();
  }

  Future<void> _editDefaultPlan(BuildContext context) async {
    final feeController = TextEditingController(
      text: store.defaultMonthlyFee.toStringAsFixed(0),
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Default Monthly Plan'),
        content: TextField(
          controller: feeController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Default Plan Amount',
            prefixText: '₹ ',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final fee = double.tryParse(feeController.text.trim());
              if (fee == null || fee <= 0) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('Please enter a valid amount')),
                );
                return;
              }
              await store.updateSettings(defaultMonthlyFee: fee);
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    feeController.dispose();
  }

  Future<void> _showBackupDialog(BuildContext context) async {
    final jsonBackup = store.exportBackupJson();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Backup Data (JSON)'),
        content: SizedBox(
          width: double.maxFinite,
          height: 260,
          child: SingleChildScrollView(
            child: SelectableText(
              jsonBackup,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          TextButton.icon(
            onPressed: () async {
              final bytes = Uint8List.fromList(utf8.encode(jsonBackup));
              final savedUri = await FilePicker.saveFile(
                fileName: 'cable_khata_backup.json',
                bytes: bytes,
                mimeType: 'application/json',
              );
              if (!dialogContext.mounted) return;
              if (savedUri != null) {
                Navigator.pop(dialogContext);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Backup file saved')),
                );
              }
            },
            icon: const Icon(Icons.save_alt),
            label: const Text('Save File'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonBackup));
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Backup JSON copied to clipboard')),
              );
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copy Backup'),
          ),
        ],
      ),
    );
  }

  Future<void> _showRestoreDialog(BuildContext context) async {
    final jsonController = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restore Data from Backup'),
        content: TextField(
          controller: jsonController,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Paste backup JSON here',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await store.importBackupJson(jsonController.text.trim());
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Backup restored successfully')),
                );
              } catch (_) {
                if (!dialogContext.mounted) return;
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('Invalid backup JSON')),
                );
              }
            },
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    jsonController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person)),
                title: Text(
                  store.businessName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text('Cable operator account (tap to edit)'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editBusinessProfile(context),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.currency_rupee),
                title: const Text('Default Monthly Plan'),
                subtitle: Text(
                  'New customers default to ${formatRupees(store.defaultMonthlyFee)}',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editDefaultPlan(context),
              ),
            ),
            Card(
              child: SwitchListTile(
                secondary: const Icon(Icons.notifications_active_outlined),
                title: const Text('Month-End Due Reminders'),
                subtitle: const Text(
                  'Prompt at month-end only for customers with pending dues',
                ),
                value: store.autoRemindersEnabled,
                onChanged: (value) {
                  store.updateSettings(autoRemindersEnabled: value);
                },
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.bar_chart_rounded),
                title: const Text('Reports & Analytics'),
                subtitle: const Text(
                  'Daily, weekly, monthly & pending due reports',
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ReportsScreen(store: store),
                    ),
                  );
                },
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.backup_outlined),
                title: const Text('Backup Data'),
                subtitle: const Text('Export all customers, bills & transactions'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => _showBackupDialog(context),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.restore),
                title: const Text('Restore Data'),
                subtitle: const Text('Restore from a saved JSON backup'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => _showRestoreDialog(context),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.picture_as_pdf),
                title: const Text('Import Khatabook Data'),
                subtitle: const Text('Import old transactions from a PDF'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => KhatabookImportScreen(store: store),
                    ),
                  );
                },
              ),
            ),
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('About Cable Khata'),
                subtitle: Text('Customer and cable payment management'),
              ),
            ),
          ],
        );
      },
    );
  }
}
