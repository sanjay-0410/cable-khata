import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/customer.dart';
import '../models/ledger_record.dart';
import 'khatabook_pdf_parser.dart';

class DashboardMetrics {
  final double todayReceived;
  final int todayPaymentCount;
  final double todayPending;
  final int dueTodayCount;
  final double totalOutstandingDues;
  final int customersWithDuesCount;
  final double totalAdvanceCredit;
  final int totalCustomers;
  final double monthReceived;
  final double totalLentOutstanding;
  final double totalBorrowedOutstanding;

  const DashboardMetrics({
    required this.todayReceived,
    required this.todayPaymentCount,
    required this.todayPending,
    required this.dueTodayCount,
    required this.totalOutstandingDues,
    required this.customersWithDuesCount,
    required this.totalAdvanceCredit,
    required this.totalCustomers,
    required this.monthReceived,
    required this.totalLentOutstanding,
    required this.totalBorrowedOutstanding,
  });
}

class DailyCollectionPoint {
  final DateTime date;
  final double amount;
  final int paymentCount;

  const DailyCollectionPoint({
    required this.date,
    required this.amount,
    required this.paymentCount,
  });
}

class PendingCustomerSummary {
  final Customer customer;
  final CustomerLedger ledger;

  const PendingCustomerSummary({
    required this.customer,
    required this.ledger,
  });
}

class ReportSummary {
  final String monthKey;
  final double dailyReceived;
  final double weeklyReceived;
  final double monthlyReceived;
  final double monthlyBilled;
  final Map<PaymentMethod, double> paymentMethodTotals;
  final List<DailyCollectionPoint> last7Days;
  final List<PendingCustomerSummary> pendingCustomers;
  final double totalPendingDues;
  final double businessIncome;
  final double businessExpenses;

  const ReportSummary({
    required this.monthKey,
    required this.dailyReceived,
    required this.weeklyReceived,
    required this.monthlyReceived,
    required this.monthlyBilled,
    required this.paymentMethodTotals,
    required this.last7Days,
    required this.pendingCustomers,
    required this.totalPendingDues,
    required this.businessIncome,
    required this.businessExpenses,
  });

  double get netCashFlow => businessIncome - businessExpenses;
}

class KhataStore extends ChangeNotifier {
  static const String _legacyCustomersKey = 'customers';
  static const String _customersV2Key = 'customers_v2';
  static const String _paymentsV2Key = 'customer_payments_v2';
  static const String _transactionsKey = 'transactions';
  static const String _lentKey = 'lent_records';
  static const String _borrowedKey = 'borrowed_records';
  static const String _migrationV2DoneKey = 'migration_v2_done';
  static const String _defaultFeeKey = 'settings_default_monthly_fee';
  static const String _businessNameKey = 'settings_business_name';
  static const String _autoRemindersKey = 'settings_auto_reminders';
  static const String _remindedDateKey = 'reminded_date';
  static const String _remindedIdsKey = 'reminded_customer_ids';

  final List<Customer> _customers = [];
  final List<CustomerPayment> _payments = [];
  final List<AppTransaction> _transactions = [];
  final List<LentBorrowedRecord> _lentRecords = [];
  final List<LentBorrowedRecord> _borrowedRecords = [];

  double _defaultMonthlyFee = 300;
  String _businessName = 'Cable Khata';
  bool _autoRemindersEnabled = true;
  String _remindedDate = '';
  final Set<String> _remindedTodayIds = {};
  int _idCounter = 0;

  List<Customer> get customers => List.unmodifiable(_customers);
  List<CustomerPayment> get payments => List.unmodifiable(_payments);
  List<AppTransaction> get transactions => List.unmodifiable(_transactions);
  List<LentBorrowedRecord> get lentRecords => List.unmodifiable(_lentRecords);
  List<LentBorrowedRecord> get borrowedRecords =>
      List.unmodifiable(_borrowedRecords);

  double get defaultMonthlyFee => _defaultMonthlyFee;
  String get businessName => _businessName;
  bool get autoRemindersEnabled => _autoRemindersEnabled;

  String _nextId(String prefix) {
    _idCounter++;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idCounter';
  }

  Future<void> load({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final reference = now ?? DateTime.now();

    _defaultMonthlyFee = prefs.getDouble(_defaultFeeKey) ?? 300;
    _businessName = prefs.getString(_businessNameKey) ?? 'Cable Khata';
    _autoRemindersEnabled = prefs.getBool(_autoRemindersKey) ?? true;
    final monthKey = BillingDateUtils.monthKeyFromDate(reference);
    _remindedDate = prefs.getString(_remindedDateKey) ?? '';
    _remindedTodayIds.clear();
    if (_remindedDate == monthKey) {
      _remindedTodayIds.addAll(prefs.getStringList(_remindedIdsKey) ?? const []);
    } else {
      _remindedDate = monthKey;
    }

    _loadTransactions(prefs);
    _loadLentBorrowed(prefs);

    final migrated = prefs.getBool(_migrationV2DoneKey) ?? false;
    final hasV2Customers = prefs.containsKey(_customersV2Key);

    if (!migrated && !hasV2Customers) {
      await _migrateFromV1(prefs, reference);
    } else {
      _loadV2CustomersAndPayments(prefs);
    }

    final billsAdded = _syncMonthlyBillsInMemory(reference);
    if (billsAdded) {
      await _saveCustomersV2(prefs);
    }

    notifyListeners();
  }

  void _loadTransactions(SharedPreferences prefs) {
    _transactions.clear();
    final raw = prefs.getString(_transactionsKey);
    if (raw == null || raw.isEmpty) return;

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      for (var i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is Map) {
          _transactions.add(
            AppTransaction.fromJson(Map<String, dynamic>.from(item), index: i),
          );
        }
      }
    } catch (_) {
      // Keep list empty if malformed JSON.
    }
  }

  void _loadLentBorrowed(SharedPreferences prefs) {
    _lentRecords.clear();
    _borrowedRecords.clear();

    final rawLent = prefs.getString(_lentKey);
    if (rawLent != null && rawLent.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLent) as List<dynamic>;
        for (var i = 0; i < decoded.length; i++) {
          final item = decoded[i];
          if (item is Map) {
            var record = LentBorrowedRecord.fromJson(
              Map<String, dynamic>.from(item),
              defaultType: LentBorrowedType.lent,
            );
            if (record.id.isEmpty) {
              record = record.copyWith(id: 'lent_legacy_$i');
            }
            _lentRecords.add(record);
          }
        }
      } catch (_) {}
    }

    final rawBorrowed = prefs.getString(_borrowedKey);
    if (rawBorrowed != null && rawBorrowed.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawBorrowed) as List<dynamic>;
        for (var i = 0; i < decoded.length; i++) {
          final item = decoded[i];
          if (item is Map) {
            var record = LentBorrowedRecord.fromJson(
              Map<String, dynamic>.from(item),
              defaultType: LentBorrowedType.borrowed,
            );
            if (record.id.isEmpty) {
              record = record.copyWith(id: 'borrowed_legacy_$i');
            }
            _borrowedRecords.add(record);
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _migrateFromV1(
    SharedPreferences prefs,
    DateTime reference,
  ) async {
    _customers.clear();
    _payments.clear();

    final currentMonth = BillingDateUtils.monthKeyFromDate(reference);
    final legacyCustomers = prefs.getStringList(_legacyCustomersKey) ?? [];

    // Keep track of matched transaction indices so legacy payment dates can be recovered accurately.
    final usedTxIndices = <int>{};

    for (var i = 0; i < legacyCustomers.length; i++) {
      final parts = legacyCustomers[i].split('|');
      if (parts.length < 3) continue;

      final fee = double.tryParse(parts.last.trim()) ?? 300;
      final mobile = parts[parts.length - 2].trim();
      final name = parts.sublist(0, parts.length - 2).join('|').trim();
      if (name.isEmpty) continue;

      final customerId = 'cust_migrated_$i';
      final customer = Customer(
        id: customerId,
        name: name,
        mobile: mobile,
        monthlyFee: fee,
        startMonth: currentMonth,
        billingDay: 1,
        monthlyBills: [MonthlyBill(monthKey: currentMonth, amount: fee)],
      );
      _customers.add(customer);

      final legacyPayments = prefs.getStringList('payments_$mobile') ?? [];
      for (var pIdx = 0; pIdx < legacyPayments.length; pIdx++) {
        final amount = double.tryParse(legacyPayments[pIdx]) ?? 0;
        if (amount <= 0) continue;

        DateTime paymentDate = reference;
        String description = 'Migrated payment';
        String method = PaymentMethod.cash.label;

        for (var tIdx = 0; tIdx < _transactions.length; tIdx++) {
          if (usedTxIndices.contains(tIdx)) continue;
          final tx = _transactions[tIdx];
          if (tx.type == 'Customer Payment' &&
              tx.name == name &&
              (tx.amount - amount).abs() < 0.01) {
            usedTxIndices.add(tIdx);
            paymentDate = tx.date;
            if (tx.description.isNotEmpty) {
              description = tx.description;
            }
            if (tx.method != null && tx.method!.isNotEmpty) {
              method = tx.method!;
            }
            break;
          }
        }

        _payments.add(
          CustomerPayment(
            id: 'pay_migrated_${i}_$pIdx',
            customerId: customerId,
            amount: amount,
            date: paymentDate,
            method: PaymentMethod.fromString(method),
            description: description,
          ),
        );
      }
    }

    await _saveCustomersV2(prefs);
    await _savePaymentsV2(prefs);
    await prefs.setBool(_migrationV2DoneKey, true);
  }

  void _loadV2CustomersAndPayments(SharedPreferences prefs) {
    _customers.clear();
    _payments.clear();

    final rawCustomers = prefs.getString(_customersV2Key);
    if (rawCustomers != null && rawCustomers.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCustomers) as List<dynamic>;
        for (final item in decoded) {
          if (item is Map) {
            _customers.add(
              Customer.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      } catch (_) {}
    }

    final rawPayments = prefs.getString(_paymentsV2Key);
    if (rawPayments != null && rawPayments.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPayments) as List<dynamic>;
        for (final item in decoded) {
          if (item is Map) {
            _payments.add(
              CustomerPayment.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      } catch (_) {}
    }
  }

  bool _syncMonthlyBillsInMemory(DateTime reference) {
    final currentMonthKey = BillingDateUtils.monthKeyFromDate(reference);
    var changed = false;

    for (var i = 0; i < _customers.length; i++) {
      final customer = _customers[i];
      final existingKeys = customer.monthlyBills.map((b) => b.monthKey).toSet();
      final requiredKeys = BillingDateUtils.monthKeysBetween(
        customer.startMonth,
        currentMonthKey,
      );

      final updatedBills = List<MonthlyBill>.from(customer.monthlyBills);
      var customerChanged = false;

      for (final key in requiredKeys) {
        if (!existingKeys.contains(key)) {
          updatedBills.add(
            MonthlyBill(monthKey: key, amount: customer.monthlyFee),
          );
          customerChanged = true;
        }
      }

      if (updatedBills.isEmpty) {
        updatedBills.add(
          MonthlyBill(monthKey: currentMonthKey, amount: customer.monthlyFee),
        );
        customerChanged = true;
      }

      if (customerChanged) {
        updatedBills.sort((a, b) => a.monthKey.compareTo(b.monthKey));
        _customers[i] = customer.copyWith(monthlyBills: updatedBills);
        changed = true;
      }
    }

    return changed;
  }

  Future<void> _saveCustomersV2([SharedPreferences? existingPrefs]) async {
    final prefs = existingPrefs ?? await SharedPreferences.getInstance();
    await prefs.setString(
      _customersV2Key,
      jsonEncode(_customers.map((c) => c.toJson()).toList()),
    );
  }

  Future<void> _savePaymentsV2([SharedPreferences? existingPrefs]) async {
    final prefs = existingPrefs ?? await SharedPreferences.getInstance();
    await prefs.setString(
      _paymentsV2Key,
      jsonEncode(_payments.map((p) => p.toJson()).toList()),
    );
  }

  Future<void> _saveTransactions([SharedPreferences? existingPrefs]) async {
    final prefs = existingPrefs ?? await SharedPreferences.getInstance();
    await prefs.setString(
      _transactionsKey,
      jsonEncode(_transactions.map((t) => t.toJson()).toList()),
    );
  }

  Future<void> _saveLentBorrowed([SharedPreferences? existingPrefs]) async {
    final prefs = existingPrefs ?? await SharedPreferences.getInstance();
    await prefs.setString(
      _lentKey,
      jsonEncode(_lentRecords.map((r) => r.toJson()).toList()),
    );
    await prefs.setString(
      _borrowedKey,
      jsonEncode(_borrowedRecords.map((r) => r.toJson()).toList()),
    );
  }

  List<CustomerPayment> paymentsForCustomer(String customerId) {
    final list = _payments.where((p) => p.customerId == customerId).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Customer? customerById(String customerId) {
    for (final c in _customers) {
      if (c.id == customerId) return c;
    }
    return null;
  }

  CustomerLedger ledgerFor(Customer customer, {DateTime? now}) {
    return CustomerLedger.compute(
      customer,
      paymentsForCustomer(customer.id),
      now: now,
    );
  }

  DashboardMetrics getDashboardMetrics({DateTime? now}) {
    final reference = now ?? DateTime.now();

    var todayReceived = 0.0;
    var todayPaymentCount = 0;
    var monthReceived = 0.0;

    for (final payment in _payments) {
      if (BillingDateUtils.isSameDay(payment.date, reference)) {
        todayReceived += payment.amount;
        todayPaymentCount++;
      }
      if (BillingDateUtils.isSameMonth(payment.date, reference)) {
        monthReceived += payment.amount;
      }
    }

    var todayPending = 0.0;
    var dueTodayCount = 0;
    var totalOutstandingDues = 0.0;
    var customersWithDuesCount = 0;
    var totalAdvanceCredit = 0.0;

    for (final customer in _customers) {
      final ledger = ledgerFor(customer, now: reference);
      if (ledger.totalDue > 0.001) {
        totalOutstandingDues += ledger.totalDue;
        customersWithDuesCount++;
      }
      if (ledger.advanceCredit > 0.001) {
        totalAdvanceCredit += ledger.advanceCredit;
      }
      if (customer.billingDay <= reference.day &&
          ledger.currentMonthDue > 0.001) {
        todayPending += ledger.currentMonthDue;
        dueTodayCount++;
      }
    }

    final totalLentOutstanding = _lentRecords.fold<double>(
      0,
      (sum, r) => sum + r.remainingAmount,
    );
    final totalBorrowedOutstanding = _borrowedRecords.fold<double>(
      0,
      (sum, r) => sum + r.remainingAmount,
    );

    return DashboardMetrics(
      todayReceived: todayReceived,
      todayPaymentCount: todayPaymentCount,
      todayPending: todayPending,
      dueTodayCount: dueTodayCount,
      totalOutstandingDues: totalOutstandingDues,
      customersWithDuesCount: customersWithDuesCount,
      totalAdvanceCredit: totalAdvanceCredit,
      totalCustomers: _customers.length,
      monthReceived: monthReceived,
      totalLentOutstanding: totalLentOutstanding,
      totalBorrowedOutstanding: totalBorrowedOutstanding,
    );
  }

  ReportSummary getReportSummary({DateTime? now, String? monthKey}) {
    final reference = now ?? DateTime.now();
    final todayStart = DateTime(reference.year, reference.month, reference.day);
    final weekStart = todayStart.subtract(const Duration(days: 6));
    final targetMonthKey =
        monthKey ?? BillingDateUtils.monthKeyFromDate(reference);
    final targetMonthDate = BillingDateUtils.parseMonthKey(targetMonthKey);

    var dailyReceived = 0.0;
    var weeklyReceived = 0.0;
    var monthlyReceived = 0.0;

    final methodTotals = <PaymentMethod, double>{
      for (final m in PaymentMethod.values) m: 0.0,
    };

    final dayAmounts = List<double>.filled(7, 0.0);
    final dayCounts = List<int>.filled(7, 0);

    for (final payment in _payments) {
      if (BillingDateUtils.isSameDay(payment.date, reference)) {
        dailyReceived += payment.amount;
      }

      final payDay =
          DateTime(payment.date.year, payment.date.month, payment.date.day);
      final dayDiff = payDay.difference(weekStart).inDays;
      if (dayDiff >= 0 && dayDiff < 7) {
        weeklyReceived += payment.amount;
        dayAmounts[dayDiff] += payment.amount;
        dayCounts[dayDiff]++;
      }

      if (BillingDateUtils.isSameMonth(payment.date, targetMonthDate)) {
        monthlyReceived += payment.amount;
        methodTotals[payment.method] =
            (methodTotals[payment.method] ?? 0) + payment.amount;
      }
    }

    final last7Days = List<DailyCollectionPoint>.generate(7, (idx) {
      return DailyCollectionPoint(
        date: weekStart.add(Duration(days: idx)),
        amount: dayAmounts[idx],
        paymentCount: dayCounts[idx],
      );
    }).reversed.toList();

    var monthlyBilled = 0.0;
    var totalPendingDues = 0.0;
    final pendingCustomers = <PendingCustomerSummary>[];

    for (final customer in _customers) {
      for (final bill in customer.monthlyBills) {
        if (bill.monthKey == targetMonthKey) {
          monthlyBilled += bill.amount;
        }
      }
      final ledger = ledgerFor(customer, now: reference);
      if (ledger.totalDue > 0.001) {
        totalPendingDues += ledger.totalDue;
        pendingCustomers.add(
          PendingCustomerSummary(customer: customer, ledger: ledger),
        );
      }
    }
    pendingCustomers
        .sort((a, b) => b.ledger.totalDue.compareTo(a.ledger.totalDue));

    var businessIncome = 0.0;
    var businessExpenses = 0.0;

    for (final tx in _transactions) {
      if (!BillingDateUtils.isSameMonth(tx.date, targetMonthDate)) continue;
      if (tx.type == 'Customer Payment' ||
          tx.type == 'Other Income' ||
          tx.type == 'Lent Repayment') {
        businessIncome += tx.amount;
      } else if (tx.type == 'Other Expense' ||
          tx.type == 'Money Lent' ||
          tx.type == 'Borrowed Repayment') {
        businessExpenses += tx.amount;
      }
    }

    return ReportSummary(
      monthKey: targetMonthKey,
      dailyReceived: dailyReceived,
      weeklyReceived: weeklyReceived,
      monthlyReceived: monthlyReceived,
      monthlyBilled: monthlyBilled,
      paymentMethodTotals: methodTotals,
      last7Days: last7Days,
      pendingCustomers: pendingCustomers,
      totalPendingDues: totalPendingDues,
      businessIncome: businessIncome,
      businessExpenses: businessExpenses,
    );
  }

  Future<Customer> addCustomer({
    required String name,
    required String mobile,
    required double monthlyFee,
    int billingDay = 1,
    String? startMonth,
    DateTime? now,
  }) async {
    final reference = now ?? DateTime.now();
    final effectiveStart =
        startMonth ?? BillingDateUtils.monthKeyFromDate(reference);
    final currentKey = BillingDateUtils.monthKeyFromDate(reference);
    final billKeys = BillingDateUtils.monthKeysBetween(effectiveStart, currentKey);
    final bills = (billKeys.isEmpty ? [currentKey] : billKeys)
        .map((key) => MonthlyBill(monthKey: key, amount: monthlyFee))
        .toList();

    final customer = Customer(
      id: _nextId('cust'),
      name: name.trim(),
      mobile: mobile.trim(),
      monthlyFee: monthlyFee,
      startMonth: effectiveStart,
      billingDay: billingDay.clamp(1, 28),
      monthlyBills: bills,
    );

    _customers.add(customer);
    await _saveCustomersV2();
    notifyListeners();
    return customer;
  }

  Future<void> updateCustomer({
    required String customerId,
    required String name,
    required String mobile,
    required double monthlyFee,
    required int billingDay,
    bool updateCurrentMonthBill = false,
    DateTime? now,
  }) async {
    final idx = _customers.indexWhere((c) => c.id == customerId);
    if (idx == -1) return;

    final existing = _customers[idx];
    final currentKey = BillingDateUtils.monthKeyFromDate(now ?? DateTime.now());
    var updatedBills = List<MonthlyBill>.from(existing.monthlyBills);

    if (updateCurrentMonthBill) {
      final billIdx = updatedBills.indexWhere((b) => b.monthKey == currentKey);
      if (billIdx != -1) {
        updatedBills[billIdx] = updatedBills[billIdx].copyWith(amount: monthlyFee);
      } else {
        updatedBills.add(MonthlyBill(monthKey: currentKey, amount: monthlyFee));
      }
      updatedBills.sort((a, b) => a.monthKey.compareTo(b.monthKey));
    }

    _customers[idx] = existing.copyWith(
      name: name.trim(),
      mobile: mobile.trim(),
      monthlyFee: monthlyFee,
      billingDay: billingDay.clamp(1, 28),
      monthlyBills: updatedBills,
    );

    await _saveCustomersV2();
    notifyListeners();
  }

  Future<void> addOrUpdateMonthlyBill({
    required String customerId,
    required String monthKey,
    required double amount,
  }) async {
    final idx = _customers.indexWhere((c) => c.id == customerId);
    if (idx == -1) return;

    final existing = _customers[idx];
    final updatedBills = List<MonthlyBill>.from(existing.monthlyBills);
    final billIdx = updatedBills.indexWhere((b) => b.monthKey == monthKey);

    if (billIdx != -1) {
      updatedBills[billIdx] = MonthlyBill(monthKey: monthKey, amount: amount);
    } else {
      updatedBills.add(MonthlyBill(monthKey: monthKey, amount: amount));
      updatedBills.sort((a, b) => a.monthKey.compareTo(b.monthKey));
    }

    final effectiveStart = monthKey.compareTo(existing.startMonth) < 0
        ? monthKey
        : existing.startMonth;

    _customers[idx] = existing.copyWith(
      startMonth: effectiveStart,
      monthlyBills: updatedBills,
    );

    await _saveCustomersV2();
    notifyListeners();
  }

  Future<void> deleteCustomer(String customerId) async {
    _customers.removeWhere((c) => c.id == customerId);
    _payments.removeWhere((p) => p.customerId == customerId);
    await _saveCustomersV2();
    await _savePaymentsV2();
    notifyListeners();
  }

  Future<CustomerPayment> addCustomerPayment({
    required String customerId,
    required double amount,
    PaymentMethod method = PaymentMethod.cash,
    String description = '',
    DateTime? date,
  }) async {
    final customer = customerById(customerId);
    final paymentDate = date ?? DateTime.now();
    final paymentId = _nextId('pay');
    final trimmedDescription = description.trim();

    final payment = CustomerPayment(
      id: paymentId,
      customerId: customerId,
      amount: amount,
      date: paymentDate,
      method: method,
      description: trimmedDescription,
    );
    _payments.add(payment);

    _transactions.add(
      AppTransaction(
        id: paymentId,
        name: customer?.name ?? 'Customer',
        amount: amount,
        type: 'Customer Payment',
        description: trimmedDescription.isEmpty
            ? 'Cable bill payment'
            : trimmedDescription,
        date: paymentDate,
        method: method.label,
        customerId: customerId,
      ),
    );

    await _savePaymentsV2();
    await _saveTransactions();
    notifyListeners();
    return payment;
  }

  bool isMonthEndReminderWindow(DateTime reference) {
    final lastDayOfMonth = DateTime(reference.year, reference.month + 1, 0).day;
    return reference.day >= lastDayOfMonth - 2;
  }

  List<PendingCustomerSummary> getDueRemindersForToday({DateTime? now}) {
    final reference = now ?? DateTime.now();
    if (!isMonthEndReminderWindow(reference)) {
      return const [];
    }

    final monthKey = BillingDateUtils.monthKeyFromDate(reference);
    if (_remindedDate != monthKey) {
      _remindedDate = monthKey;
      _remindedTodayIds.clear();
    }

    final list = <PendingCustomerSummary>[];
    for (final customer in _customers) {
      if (_remindedTodayIds.contains(customer.id)) continue;
      final ledger = ledgerFor(customer, now: reference);
      if (ledger.totalDue > 0.001) {
        list.add(PendingCustomerSummary(customer: customer, ledger: ledger));
      }
    }
    list.sort((a, b) => b.ledger.totalDue.compareTo(a.ledger.totalDue));
    return list;
  }

  Future<void> markRemindedToday(String customerId, {DateTime? now}) async {
    final monthKey = BillingDateUtils.monthKeyFromDate(now ?? DateTime.now());
    if (_remindedDate != monthKey) {
      _remindedDate = monthKey;
      _remindedTodayIds.clear();
    }
    _remindedTodayIds.add(customerId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_remindedDateKey, _remindedDate);
    await prefs.setStringList(_remindedIdsKey, _remindedTodayIds.toList());
    notifyListeners();
  }

  Future<void> deleteTransaction(String transactionId) async {
    _transactions.removeWhere((t) => t.id == transactionId);
    final hadPayment = _payments.any((p) => p.id == transactionId);
    if (hadPayment) {
      _payments.removeWhere((p) => p.id == transactionId);
      await _savePaymentsV2();
    }
    await _saveTransactions();
    notifyListeners();
  }

  Future<void> deleteCustomerPayment(String paymentId) async {
    _payments.removeWhere((p) => p.id == paymentId);
    _transactions.removeWhere((t) => t.id == paymentId);
    await _savePaymentsV2();
    await _saveTransactions();
    notifyListeners();
  }

  Future<LentBorrowedRecord> addLentBorrowed({
    required LentBorrowedType type,
    required String name,
    required double amount,
    String category = 'Personal',
    String description = '',
    DateTime? date,
  }) async {
    final recordDate = date ?? DateTime.now();
    final id = _nextId(type == LentBorrowedType.lent ? 'lent' : 'borrowed');
    final trimmedName = name.trim();
    final trimmedDesc = description.trim();

    final record = LentBorrowedRecord(
      id: id,
      type: type,
      name: trimmedName,
      amount: amount,
      repaidAmount: 0,
      category: category,
      description: trimmedDesc,
      date: recordDate,
    );

    if (type == LentBorrowedType.lent) {
      _lentRecords.add(record);
    } else {
      _borrowedRecords.add(record);
    }

    _transactions.add(
      AppTransaction(
        id: _nextId('tx'),
        name: trimmedName,
        amount: amount,
        type: type == LentBorrowedType.lent ? 'Money Lent' : 'Money Borrowed',
        description: trimmedDesc,
        date: recordDate,
        category: category,
      ),
    );

    await _saveLentBorrowed();
    await _saveTransactions();
    notifyListeners();
    return record;
  }

  Future<void> recordLentBorrowedRepayment({
    required String recordId,
    required LentBorrowedType type,
    required double amount,
    PaymentMethod method = PaymentMethod.cash,
    String description = '',
    DateTime? date,
  }) async {
    final list = type == LentBorrowedType.lent ? _lentRecords : _borrowedRecords;
    final idx = list.indexWhere((r) => r.id == recordId);
    if (idx == -1) return;

    final existing = list[idx];
    final applied = math.min(existing.remainingAmount, amount);
    if (applied <= 0) return;

    list[idx] = existing.copyWith(
      repaidAmount: existing.repaidAmount + applied,
    );

    final txDate = date ?? DateTime.now();
    _transactions.add(
      AppTransaction(
        id: _nextId('tx'),
        name: existing.name,
        amount: applied,
        type: type == LentBorrowedType.lent
            ? 'Lent Repayment'
            : 'Borrowed Repayment',
        description: description.trim().isEmpty
            ? '${existing.category} repayment'
            : description.trim(),
        date: txDate,
        method: method.label,
        category: existing.category,
      ),
    );

    await _saveLentBorrowed();
    await _saveTransactions();
    notifyListeners();
  }

  Future<void> deleteLentBorrowed({
    required String recordId,
    required LentBorrowedType type,
  }) async {
    final list = type == LentBorrowedType.lent ? _lentRecords : _borrowedRecords;
    list.removeWhere((r) => r.id == recordId);
    await _saveLentBorrowed();
    notifyListeners();
  }

  Future<AppTransaction> addOtherTransaction({
    required String name,
    required double amount,
    required bool isIncome,
    PaymentMethod method = PaymentMethod.cash,
    String category = 'Others',
    String description = '',
    DateTime? date,
  }) async {
    final tx = AppTransaction(
      id: _nextId('tx'),
      name: name.trim(),
      amount: amount,
      type: isIncome ? 'Other Income' : 'Other Expense',
      description: description.trim(),
      date: date ?? DateTime.now(),
      method: method.label,
      category: category,
    );

    _transactions.add(tx);
    await _saveTransactions();
    notifyListeners();
    return tx;
  }

  Future<void> updateSettings({
    String? businessName,
    double? defaultMonthlyFee,
    bool? autoRemindersEnabled,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (businessName != null && businessName.trim().isNotEmpty) {
      _businessName = businessName.trim();
      await prefs.setString(_businessNameKey, _businessName);
    }
    if (defaultMonthlyFee != null && defaultMonthlyFee > 0) {
      _defaultMonthlyFee = defaultMonthlyFee;
      await prefs.setDouble(_defaultFeeKey, _defaultMonthlyFee);
    }
    if (autoRemindersEnabled != null) {
      _autoRemindersEnabled = autoRemindersEnabled;
      await prefs.setBool(_autoRemindersKey, _autoRemindersEnabled);
    }
    notifyListeners();
  }

  Future<int> importVerifiedPdfEntries(
    List<ImportedPdfEntry> entries, {
    bool createMissingCustomers = true,
  }) async {
    final selectedEntries =
        entries.where((e) => e.selected && e.amount > 0).toList();
    if (selectedEntries.isEmpty) return 0;

    final createdCustomersByName = <String, Customer>{};
    var importedCount = 0;

    for (final entry in selectedEntries) {
      switch (entry.type) {
        case ImportedEntryType.customerPayment:
          Customer? customer = entry.matchedCustomerId != null
              ? customerById(entry.matchedCustomerId!)
              : null;

          if (customer == null) {
            final normalizedName = entry.name.trim().toLowerCase();
            customer = _customers
                .where((c) => c.name.trim().toLowerCase() == normalizedName)
                .firstOrNull;
          }

          if (customer == null && createMissingCustomers) {
            final normalizedName = entry.name.trim().toLowerCase();
            customer = createdCustomersByName[normalizedName];
            if (customer == null) {
              customer = await addCustomer(
                name: entry.name.trim(),
                mobile: entry.mobile.trim().isEmpty
                    ? 'Not provided'
                    : entry.mobile.trim(),
                monthlyFee: _defaultMonthlyFee,
                startMonth: BillingDateUtils.monthKeyFromDate(entry.date),
              );
              createdCustomersByName[normalizedName] = customer;
            }
          }

          if (customer != null) {
            await addCustomerPayment(
              customerId: customer.id,
              amount: entry.amount,
              method: entry.method,
              description: entry.description,
              date: entry.date,
            );
          } else {
            await addOtherTransaction(
              name: entry.name,
              amount: entry.amount,
              isIncome: true,
              method: entry.method,
              description: entry.description,
              date: entry.date,
            );
          }
          importedCount++;
          break;
        case ImportedEntryType.moneyLent:
          await addLentBorrowed(
            type: LentBorrowedType.lent,
            name: entry.name,
            amount: entry.amount,
            description: entry.description,
            date: entry.date,
          );
          importedCount++;
          break;
        case ImportedEntryType.moneyBorrowed:
          await addLentBorrowed(
            type: LentBorrowedType.borrowed,
            name: entry.name,
            amount: entry.amount,
            description: entry.description,
            date: entry.date,
          );
          importedCount++;
          break;
        case ImportedEntryType.otherIncome:
          await addOtherTransaction(
            name: entry.name,
            amount: entry.amount,
            isIncome: true,
            method: entry.method,
            description: entry.description,
            date: entry.date,
          );
          importedCount++;
          break;
        case ImportedEntryType.otherExpense:
          await addOtherTransaction(
            name: entry.name,
            amount: entry.amount,
            isIncome: false,
            method: entry.method,
            description: entry.description,
            date: entry.date,
          );
          importedCount++;
          break;
      }
    }

    return importedCount;
  }

  String exportBackupJson() {
    final payload = {
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': {
        'businessName': _businessName,
        'defaultMonthlyFee': _defaultMonthlyFee,
      },
      'customers': _customers.map((c) => c.toJson()).toList(),
      'payments': _payments.map((p) => p.toJson()).toList(),
      'transactions': _transactions.map((t) => t.toJson()).toList(),
      'lentRecords': _lentRecords.map((r) => r.toJson()).toList(),
      'borrowedRecords': _borrowedRecords.map((r) => r.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> importBackupJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid backup format');
    }

    final customersRaw = decoded['customers'] as List<dynamic>? ?? const [];
    final paymentsRaw = decoded['payments'] as List<dynamic>? ?? const [];
    final transactionsRaw =
        decoded['transactions'] as List<dynamic>? ?? const [];
    final lentRaw = decoded['lentRecords'] as List<dynamic>? ?? const [];
    final borrowedRaw =
        decoded['borrowedRecords'] as List<dynamic>? ?? const [];
    final settingsRaw = decoded['settings'] as Map<String, dynamic>?;

    _customers
      ..clear()
      ..addAll(
        customersRaw
            .whereType<Map>()
            .map((m) => Customer.fromJson(Map<String, dynamic>.from(m))),
      );
    _payments
      ..clear()
      ..addAll(
        paymentsRaw
            .whereType<Map>()
            .map((m) => CustomerPayment.fromJson(Map<String, dynamic>.from(m))),
      );
    _transactions
      ..clear()
      ..addAll([
        for (var i = 0; i < transactionsRaw.length; i++)
          if (transactionsRaw[i] is Map)
            AppTransaction.fromJson(
              Map<String, dynamic>.from(transactionsRaw[i] as Map),
              index: i,
            ),
      ]);
    _lentRecords
      ..clear()
      ..addAll(
        lentRaw.whereType<Map>().map(
              (m) => LentBorrowedRecord.fromJson(
                Map<String, dynamic>.from(m),
                defaultType: LentBorrowedType.lent,
              ),
            ),
      );
    _borrowedRecords
      ..clear()
      ..addAll(
        borrowedRaw.whereType<Map>().map(
              (m) => LentBorrowedRecord.fromJson(
                Map<String, dynamic>.from(m),
                defaultType: LentBorrowedType.borrowed,
              ),
            ),
      );

    final prefs = await SharedPreferences.getInstance();
    if (settingsRaw != null) {
      final name = settingsRaw['businessName']?.toString();
      final fee = (settingsRaw['defaultMonthlyFee'] as num?)?.toDouble();
      if (name != null && name.isNotEmpty) {
        _businessName = name;
        await prefs.setString(_businessNameKey, _businessName);
      }
      if (fee != null && fee > 0) {
        _defaultMonthlyFee = fee;
        await prefs.setDouble(_defaultFeeKey, _defaultMonthlyFee);
      }
    }

    _syncMonthlyBillsInMemory(DateTime.now());
    await _saveCustomersV2(prefs);
    await _savePaymentsV2(prefs);
    await _saveTransactions(prefs);
    await _saveLentBorrowed(prefs);
    await prefs.setBool(_migrationV2DoneKey, true);
    notifyListeners();
  }
}
