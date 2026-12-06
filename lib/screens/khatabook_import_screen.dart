import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../services/khatabook_pdf_parser.dart';
import '../services/khata_store.dart';
import '../utils/formatters.dart';

class KhatabookImportScreen extends StatefulWidget {
  final KhataStore store;
  final List<ImportedPdfEntry>? initialEntries;

  const KhatabookImportScreen({
    super.key,
    required this.store,
    this.initialEntries,
  });

  @override
  State<KhatabookImportScreen> createState() => _KhatabookImportScreenState();
}

class _KhatabookImportScreenState extends State<KhatabookImportScreen> {
  List<ImportedPdfEntry> _entries = [];
  String _extractedText = '';
  String? _fileName;
  bool _isLoading = false;
  bool _createMissingCustomers = true;
  bool _showRawText = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialEntries != null) {
      _entries = List<ImportedPdfEntry>.from(widget.initialEntries!);
    }
  }

  Future<void> _pickPdfFile() async {
    setState(() => _isLoading = true);
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );

      if (file == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read the selected PDF file')),
        );
        return;
      }

      final text = KhatabookPdfParser.extractTextFromPdfBytes(bytes);
      final parsed = KhatabookPdfParser.parseExtractedText(
        text,
        existingCustomers: widget.store.customers,
      );

      if (!mounted) return;
      setState(() {
        _fileName = file.name;
        _extractedText = text;
        _entries = parsed;
        _isLoading = false;
      });

      if (parsed.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No dated transaction rows detected. Check raw text or paste lines manually.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to read PDF: $e')),
      );
    }
  }

  Future<void> _showPasteTextDialog() async {
    final textController = TextEditingController(text: _extractedText);
    final customerController = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Paste Statement Text'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: customerController,
                decoration: const InputDecoration(
                  labelText: 'Default Customer Name (Optional)',
                  hintText: 'If single-customer statement',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textController,
                maxLines: 8,
                decoration: const InputDecoration(
                  hintText: 'Example:\n05 Dec 2026 Ramesh You Got ₹300',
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
            onPressed: () {
              final raw = textController.text;
              final fallback = customerController.text.trim();
              final parsed = KhatabookPdfParser.parseExtractedText(
                raw,
                existingCustomers: widget.store.customers,
                fallbackCustomerName: fallback.isEmpty ? null : fallback,
              );
              setState(() {
                _fileName = 'Pasted Text';
                _extractedText = raw;
                _entries = parsed;
              });
              Navigator.pop(dialogContext);
            },
            child: const Text('Parse'),
          ),
        ],
      ),
    );

    textController.dispose();
    customerController.dispose();
  }

  Future<void> _editEntry(int index) async {
    final entry = _entries[index];
    final nameController = TextEditingController(text: entry.name);
    final mobileController = TextEditingController(text: entry.mobile);
    final amountController =
        TextEditingController(text: entry.amount.toStringAsFixed(0));
    final descController = TextEditingController(text: entry.description);

    var selectedType = entry.type;
    var selectedMethod = entry.method;
    var selectedCustomerId = entry.matchedCustomerId;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Verify & Edit Entry'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<ImportedEntryType>(
                      initialValue: selectedType,
                      decoration: const InputDecoration(
                        labelText: 'Transaction Type',
                        border: OutlineInputBorder(),
                      ),
                      items: ImportedEntryType.values
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text(t.label),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedType = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    if (selectedType == ImportedEntryType.customerPayment &&
                        widget.store.customers.isNotEmpty) ...[
                      DropdownButtonFormField<String?>(
                        initialValue: selectedCustomerId,
                        decoration: const InputDecoration(
                          labelText: 'Match Existing Customer',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Use Name Below / Create New'),
                          ),
                          ...widget.store.customers.map(
                            (c) => DropdownMenuItem<String?>(
                              value: c.id,
                              child: Text('${c.name} (${c.mobile})'),
                            ),
                          ),
                        ],
                        onChanged: (value) {
                          setDialogState(() {
                            selectedCustomerId = value;
                            if (value != null) {
                              final matched = widget.store.customerById(value);
                              if (matched != null) {
                                nameController.text = matched.name;
                                mobileController.text = matched.mobile;
                              }
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Name / Party',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: mobileController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Mobile (Optional)',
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
                        if (value != null) {
                          setDialogState(() => selectedMethod = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descController,
                      decoration: const InputDecoration(
                        labelText: 'Description',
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
                  onPressed: () {
                    final amount = double.tryParse(amountController.text.trim());
                    final name = nameController.text.trim();
                    if (name.isEmpty || amount == null || amount <= 0) {
                      return;
                    }
                    setState(() {
                      _entries[index] = entry.copyWith(
                        name: name,
                        mobile: mobileController.text.trim(),
                        amount: amount,
                        type: selectedType,
                        method: selectedMethod,
                        description: descController.text.trim(),
                        matchedCustomerId: selectedCustomerId,
                        clearMatchedCustomer: selectedCustomerId == null,
                      );
                    });
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    mobileController.dispose();
    amountController.dispose();
    descController.dispose();
  }

  Future<void> _confirmAndSave() async {
    final selectedCount = _entries.where((e) => e.selected).length;
    if (selectedCount == 0) return;

    setState(() => _isLoading = true);
    final imported = await widget.store.importVerifiedPdfEntries(
      _entries,
      createMissingCustomers: _createMissingCustomers,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Imported $imported verified transactions')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _entries.where((e) => e.selected).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Import Khatabook PDF',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (_extractedText.isNotEmpty)
            IconButton(
              tooltip: _showRawText ? 'Hide Raw Text' : 'View Raw Text',
              icon: Icon(
                _showRawText ? Icons.visibility_off : Icons.article_outlined,
              ),
              onPressed: () => setState(() => _showRawText = !_showRawText),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _pickPdfFile,
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('Select PDF File'),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _isLoading ? null : _showPasteTextDialog,
                  icon: const Icon(Icons.paste),
                  label: const Text('Paste Text'),
                ),
              ],
            ),
          ),
          if (_fileName != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Source: $_fileName (${_entries.length} found)',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_entries.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        final allSelected =
                            _entries.every((e) => e.selected);
                        setState(() {
                          _entries = _entries
                              .map((e) => e.copyWith(selected: !allSelected))
                              .toList();
                        });
                      },
                      child: Text(
                        _entries.every((e) => e.selected)
                            ? 'Deselect All'
                            : 'Select All',
                      ),
                    ),
                ],
              ),
            ),
          if (_entries.isNotEmpty)
            SwitchListTile(
              dense: true,
              title: const Text('Create new customers if not matched'),
              value: _createMissingCustomers,
              onChanged: (v) => setState(() => _createMissingCustomers = v),
            ),
          if (_showRawText && _extractedText.isNotEmpty)
            Container(
              height: 130,
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  _extractedText,
                  style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                ),
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _entries.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.picture_as_pdf_outlined,
                                size: 68,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Select a Khatabook PDF to preview transactions',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'You can review, edit, and match customers before saving.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                        itemCount: _entries.length,
                        itemBuilder: (context, index) {
                          final entry = _entries[index];
                          final matched = entry.matchedCustomerId != null;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: CheckboxListTile(
                              value: entry.selected,
                              onChanged: (checked) {
                                setState(() {
                                  _entries[index] = entry.copyWith(
                                    selected: checked ?? false,
                                  );
                                });
                              },
                              title: Text(
                                '${entry.name} • ${formatRupees(entry.amount)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                '${entry.type.label} (${entry.method.label}) • '
                                '${formatShortDate(entry.date)}\n'
                                '${matched ? 'Matched existing customer' : 'New / unmatched'} • '
                                '${entry.description}',
                              ),
                              isThreeLine: true,
                              secondary: IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => _editEntry(index),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      bottomNavigationBar: _entries.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ElevatedButton.icon(
                  onPressed: selectedCount > 0 && !_isLoading
                      ? _confirmAndSave
                      : null,
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text('Verify & Import ($selectedCount)'),
                ),
              ),
            ),
    );
  }
}
