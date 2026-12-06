import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/customer.dart';

enum ImportedEntryType {
  customerPayment('Customer Payment'),
  moneyLent('Money Lent'),
  moneyBorrowed('Money Borrowed'),
  otherIncome('Other Income'),
  otherExpense('Other Expense');

  final String label;
  const ImportedEntryType(this.label);
}

class ImportedPdfEntry {
  final String id;
  final String name;
  final String mobile;
  final double amount;
  final DateTime date;
  final ImportedEntryType type;
  final PaymentMethod method;
  final String description;
  final String? matchedCustomerId;
  final bool selected;

  const ImportedPdfEntry({
    required this.id,
    required this.name,
    this.mobile = '',
    required this.amount,
    required this.date,
    required this.type,
    this.method = PaymentMethod.cash,
    this.description = '',
    this.matchedCustomerId,
    this.selected = true,
  });

  ImportedPdfEntry copyWith({
    String? id,
    String? name,
    String? mobile,
    double? amount,
    DateTime? date,
    ImportedEntryType? type,
    PaymentMethod? method,
    String? description,
    String? matchedCustomerId,
    bool clearMatchedCustomer = false,
    bool? selected,
  }) {
    return ImportedPdfEntry(
      id: id ?? this.id,
      name: name ?? this.name,
      mobile: mobile ?? this.mobile,
      amount: amount ?? this.amount,
      date: date ?? this.date,
      type: type ?? this.type,
      method: method ?? this.method,
      description: description ?? this.description,
      matchedCustomerId: clearMatchedCustomer
          ? null
          : (matchedCustomerId ?? this.matchedCustomerId),
      selected: selected ?? this.selected,
    );
  }
}

class KhatabookPdfParser {
  static const Map<String, int> _months = {
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };

  static final RegExp _numericDateRegex = RegExp(
    r'\b(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})\b',
  );
  static final RegExp _isoDateRegex = RegExp(
    r'\b(\d{4})[/-](\d{1,2})[/-](\d{1,2})\b',
  );
  static final RegExp _namedDateRegex = RegExp(
    r'\b(\d{1,2})\s+([A-Za-z]{3,9})\s+(\d{2,4})\b',
  );
  static final RegExp _mobileRegex = RegExp(r'\b(?:\+91[\s-]?)?([6-9]\d{9})\b');
  static final RegExp _currencyAmountRegex = RegExp(
    r'(?:₹|Rs\.?|INR)\s*([0-9][0-9,]*(?:\.\d{1,2})?)',
    caseSensitive: false,
  );
  static final RegExp _plainAmountRegex = RegExp(
    r'(?:^|\s)([+-]?\s*[0-9][0-9,]*(?:\.\d{1,2})?)(?:\s|$)',
  );

  static String extractTextFromPdfBytes(Uint8List bytes) {
    final document = PdfDocument(inputBytes: bytes);
    try {
      return PdfTextExtractor(document).extractText();
    } finally {
      document.dispose();
    }
  }

  static List<ImportedPdfEntry> parseExtractedText(
    String rawText, {
    List<Customer> existingCustomers = const [],
    String? fallbackCustomerName,
  }) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isEmpty) return const [];

    String? headerCustomerName = fallbackCustomerName;
    String headerMobile = '';

    for (final line in lines.take(10)) {
      final headerMatch = RegExp(
        r'^(?:Customer|Party|Name|Account)\s*[:\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (headerMatch != null) {
        var candidate = headerMatch.group(1)!.trim();
        final mobMatch = _mobileRegex.firstMatch(candidate);
        if (mobMatch != null) {
          headerMobile = mobMatch.group(1)!;
          candidate = candidate.replaceAll(mobMatch.group(0)!, '').trim();
        }
        candidate = candidate.replaceAll(RegExp(r'[|,\-]+$'), '').trim();
        if (candidate.isNotEmpty) {
          headerCustomerName = candidate;
        }
      } else if (headerMobile.isEmpty) {
        final mobMatch = _mobileRegex.firstMatch(line);
        if (mobMatch != null && _extractDate(line) == null) {
          headerMobile = mobMatch.group(1)!;
        }
      }
    }

    // Group lines into logical transaction blocks when dates start multi-line rows.
    final blocks = <String>[];
    var currentBlock = StringBuffer();
    for (final line in lines) {
      if (_isIgnoredSummaryLine(line)) continue;

      final hasDate = _extractDate(line) != null;
      final currentStr = currentBlock.toString();
      if (hasDate && currentStr.isNotEmpty) {
        blocks.add(currentStr.trim());
        currentBlock = StringBuffer(line);
      } else {
        if (currentBlock.isNotEmpty) {
          currentBlock.write(' | ');
        }
        currentBlock.write(line);
      }
    }
    if (currentBlock.isNotEmpty) {
      blocks.add(currentBlock.toString().trim());
    }

    final results = <ImportedPdfEntry>[];
    var index = 0;

    for (final block in blocks) {
      final parsed = _parseBlock(
        block,
        index: index,
        existingCustomers: existingCustomers,
        headerCustomerName: headerCustomerName,
        headerMobile: headerMobile,
      );
      if (parsed != null) {
        results.add(parsed);
        index++;
      }
    }

    return results;
  }

  static bool _isIgnoredSummaryLine(String line) {
    final lower = line.toLowerCase();
    const skipPrefixes = [
      'total',
      'net balance',
      'opening balance',
      'closing balance',
      'grand total',
      'page ',
      'khatabook',
      'generated on',
      'date ',
      'particulars',
    ];
    for (final prefix in skipPrefixes) {
      if (lower.startsWith(prefix)) return true;
    }
    if (lower.contains('total you got') || lower.contains('total you gave')) {
      return true;
    }
    return false;
  }

  static ImportedPdfEntry? _parseBlock(
    String block, {
    required int index,
    required List<Customer> existingCustomers,
    String? headerCustomerName,
    String headerMobile = '',
  }) {
    final date = _extractDate(block);
    if (date == null) return null;

    final mobileMatch = _mobileRegex.firstMatch(block);
    final mobile = mobileMatch?.group(1) ?? headerMobile;

    // Strip date and mobile before searching for amounts so dates/phones aren't misread.
    var textWithoutDateAndPhone = block;
    textWithoutDateAndPhone = _removeDateMatch(textWithoutDateAndPhone);
    if (mobileMatch != null) {
      textWithoutDateAndPhone =
          textWithoutDateAndPhone.replaceFirst(mobileMatch.group(0)!, ' ');
    }

    final amount = _extractAmount(textWithoutDateAndPhone);
    if (amount == null || amount <= 0) return null;

    final type = _detectType(textWithoutDateAndPhone);
    final method = _detectMethod(textWithoutDateAndPhone);

    final cleanedSegments = _cleanDescriptionSegments(textWithoutDateAndPhone);
    var name = headerCustomerName ?? '';
    var description = '';

    if (cleanedSegments.isNotEmpty) {
      if (name.isEmpty) {
        name = cleanedSegments.first;
        if (cleanedSegments.length > 1) {
          description = cleanedSegments.sublist(1).join(' • ');
        }
      } else {
        // Check if first segment matches another customer; otherwise treat as description.
        final firstLower = cleanedSegments.first.toLowerCase();
        final matchesExisting = existingCustomers.any(
          (c) => c.name.toLowerCase() == firstLower,
        );
        if (matchesExisting) {
          name = cleanedSegments.first;
          if (cleanedSegments.length > 1) {
            description = cleanedSegments.sublist(1).join(' • ');
          }
        } else {
          description = cleanedSegments.join(' • ');
        }
      }
    }

    if (name.isEmpty) {
      name = 'Imported Entry ${index + 1}';
    }

    final matchedCustomer = _matchCustomer(
      existingCustomers,
      name: name,
      mobile: mobile,
    );

    return ImportedPdfEntry(
      id: 'pdf_import_$index',
      name: matchedCustomer?.name ?? name,
      mobile: matchedCustomer?.mobile ?? mobile,
      amount: amount,
      date: date,
      type: type,
      method: method,
      description:
          description.isEmpty ? 'Imported from Khatabook PDF' : description,
      matchedCustomerId: matchedCustomer?.id,
    );
  }

  static Customer? _matchCustomer(
    List<Customer> customers, {
    required String name,
    required String mobile,
  }) {
    if (mobile.isNotEmpty) {
      for (final c in customers) {
        if (c.mobile.trim() == mobile.trim()) return c;
      }
    }
    final normalizedName = name.trim().toLowerCase();
    for (final c in customers) {
      if (c.name.trim().toLowerCase() == normalizedName) return c;
    }
    return null;
  }

  static DateTime? _extractDate(String input) {
    final named = _namedDateRegex.firstMatch(input);
    if (named != null) {
      final day = int.tryParse(named.group(1)!);
      final month = _months[named.group(2)!.toLowerCase()];
      var year = int.tryParse(named.group(3)!);
      if (day != null && month != null && year != null) {
        if (year < 100) year += 2000;
        if (day >= 1 && day <= 31) {
          return DateTime(year, month, day);
        }
      }
    }

    final iso = _isoDateRegex.firstMatch(input);
    if (iso != null) {
      final year = int.tryParse(iso.group(1)!);
      final month = int.tryParse(iso.group(2)!);
      final day = int.tryParse(iso.group(3)!);
      if (year != null &&
          month != null &&
          day != null &&
          month >= 1 &&
          month <= 12 &&
          day >= 1 &&
          day <= 31) {
        return DateTime(year, month, day);
      }
    }

    final numeric = _numericDateRegex.firstMatch(input);
    if (numeric != null) {
      final day = int.tryParse(numeric.group(1)!);
      final month = int.tryParse(numeric.group(2)!);
      var year = int.tryParse(numeric.group(3)!);
      if (day != null && month != null && year != null) {
        if (year < 100) year += 2000;
        if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
          return DateTime(year, month, day);
        }
      }
    }

    return null;
  }

  static String _removeDateMatch(String input) {
    return input
        .replaceFirst(_namedDateRegex, ' ')
        .replaceFirst(_isoDateRegex, ' ')
        .replaceFirst(_numericDateRegex, ' ');
  }

  static double? _extractAmount(String input) {
    final currencyMatches = _currencyAmountRegex.allMatches(input).toList();
    if (currencyMatches.isNotEmpty) {
      final raw = currencyMatches.first.group(1)!.replaceAll(',', '');
      return double.tryParse(raw);
    }

    final plainMatches = _plainAmountRegex.allMatches(input).toList();
    for (final match in plainMatches.reversed) {
      final raw = match
          .group(1)!
          .replaceAll(',', '')
          .replaceAll('+', '')
          .replaceAll('-', '')
          .trim();
      final value = double.tryParse(raw);
      if (value != null && value > 0) {
        return value;
      }
    }
    return null;
  }

  static ImportedEntryType _detectType(String input) {
    final lower = input.toLowerCase();
    if (lower.contains('you gave') ||
        lower.contains('gave') ||
        lower.contains('debit') ||
        RegExp(r'\bdr\b').hasMatch(lower)) {
      return ImportedEntryType.moneyLent;
    }
    if (lower.contains('borrowed')) {
      return ImportedEntryType.moneyBorrowed;
    }
    if (lower.contains('expense')) {
      return ImportedEntryType.otherExpense;
    }
    return ImportedEntryType.customerPayment;
  }

  static PaymentMethod _detectMethod(String input) {
    final lower = input.toLowerCase();
    if (lower.contains('upi') ||
        lower.contains('gpay') ||
        lower.contains('phonepe') ||
        lower.contains('paytm')) {
      return PaymentMethod.upi;
    }
    if (lower.contains('bank') ||
        lower.contains('neft') ||
        lower.contains('imps')) {
      return PaymentMethod.bankTransfer;
    }
    return PaymentMethod.cash;
  }

  static List<String> _cleanDescriptionSegments(String input) {
    var cleaned = input
        .replaceAll(_currencyAmountRegex, ' ')
        .replaceAll(
          RegExp(
            r'\b(you got|you gave|got|gave|credit|debit|cr|dr|received|paid)\b',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(_plainAmountRegex, ' ');

    return cleaned
        .split('|')
        .map((s) => s.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
}
