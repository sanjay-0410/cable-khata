import 'dart:math' as math;

enum PaymentMethod {
  cash('Cash'),
  upi('UPI'),
  bankTransfer('Bank Transfer'),
  others('Others');

  final String label;
  const PaymentMethod(this.label);

  static PaymentMethod fromString(String? value) {
    for (final method in PaymentMethod.values) {
      if (method.name == value || method.label == value) {
        return method;
      }
    }
    return PaymentMethod.cash;
  }
}

class BillingDateUtils {
  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String monthKeyFromDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$year-$month';
  }

  static DateTime parseMonthKey(String key) {
    final parts = key.split('-');
    if (parts.length == 2) {
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      if (year != null && month != null && month >= 1 && month <= 12) {
        return DateTime(year, month);
      }
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  static String formatMonthLabel(String key) {
    final date = parseMonthKey(key);
    return '${_monthNames[date.month - 1]} ${date.year}';
  }

  static List<String> monthKeysBetween(String startKey, String endKey) {
    final start = parseMonthKey(startKey);
    final end = parseMonthKey(endKey);
    if (start.isAfter(end)) return const [];

    final keys = <String>[];
    var year = start.year;
    var month = start.month;
    while (year < end.year || (year == end.year && month <= end.month)) {
      keys.add(monthKeyFromDate(DateTime(year, month)));
      month++;
      if (month > 12) {
        month = 1;
        year++;
      }
    }
    return keys;
  }

  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  static bool isSameMonth(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month;
  }
}

class MonthlyBill {
  final String monthKey;
  final double amount;

  const MonthlyBill({
    required this.monthKey,
    required this.amount,
  });

  MonthlyBill copyWith({
    String? monthKey,
    double? amount,
  }) {
    return MonthlyBill(
      monthKey: monthKey ?? this.monthKey,
      amount: amount ?? this.amount,
    );
  }

  Map<String, dynamic> toJson() => {
        'monthKey': monthKey,
        'amount': amount,
      };

  factory MonthlyBill.fromJson(Map<String, dynamic> json) {
    return MonthlyBill(
      monthKey: json['monthKey']?.toString() ??
          BillingDateUtils.monthKeyFromDate(DateTime.now()),
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
    );
  }
}

class Customer {
  final String id;
  final String name;
  final String mobile;
  final double monthlyFee;
  final String startMonth;
  final int billingDay;
  final List<MonthlyBill> monthlyBills;

  const Customer({
    required this.id,
    required this.name,
    required this.mobile,
    required this.monthlyFee,
    required this.startMonth,
    this.billingDay = 1,
    this.monthlyBills = const [],
  });

  Customer copyWith({
    String? id,
    String? name,
    String? mobile,
    double? monthlyFee,
    String? startMonth,
    int? billingDay,
    List<MonthlyBill>? monthlyBills,
  }) {
    return Customer(
      id: id ?? this.id,
      name: name ?? this.name,
      mobile: mobile ?? this.mobile,
      monthlyFee: monthlyFee ?? this.monthlyFee,
      startMonth: startMonth ?? this.startMonth,
      billingDay: billingDay ?? this.billingDay,
      monthlyBills: monthlyBills ?? this.monthlyBills,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'mobile': mobile,
        'monthlyFee': monthlyFee,
        'startMonth': startMonth,
        'billingDay': billingDay,
        'monthlyBills': monthlyBills.map((b) => b.toJson()).toList(),
      };

  factory Customer.fromJson(Map<String, dynamic> json) {
    final billsRaw = json['monthlyBills'] as List<dynamic>? ?? const [];
    final bills = billsRaw
        .whereType<Map>()
        .map((m) => MonthlyBill.fromJson(Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => a.monthKey.compareTo(b.monthKey));

    return Customer(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      mobile: json['mobile']?.toString() ?? '',
      monthlyFee: (json['monthlyFee'] as num?)?.toDouble() ?? 300,
      startMonth: json['startMonth']?.toString() ??
          BillingDateUtils.monthKeyFromDate(DateTime.now()),
      billingDay: ((json['billingDay'] as num?)?.toInt() ?? 1).clamp(1, 28),
      monthlyBills: bills,
    );
  }
}

class CustomerPayment {
  final String id;
  final String customerId;
  final double amount;
  final DateTime date;
  final PaymentMethod method;
  final String description;

  const CustomerPayment({
    required this.id,
    required this.customerId,
    required this.amount,
    required this.date,
    this.method = PaymentMethod.cash,
    this.description = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerId': customerId,
        'amount': amount,
        'date': date.toIso8601String(),
        'method': method.label,
        'description': description,
      };

  factory CustomerPayment.fromJson(Map<String, dynamic> json) {
    return CustomerPayment(
      id: json['id']?.toString() ?? '',
      customerId: json['customerId']?.toString() ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      date: DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime.now(),
      method: PaymentMethod.fromString(json['method']?.toString()),
      description: json['description']?.toString() ?? '',
    );
  }
}

enum BillMonthState { paid, partial, unpaid }

class MonthBillStatus {
  final MonthlyBill bill;
  final double paidAmount;

  const MonthBillStatus({
    required this.bill,
    required this.paidAmount,
  });

  double get remaining => math.max(0, bill.amount - paidAmount);

  BillMonthState get state {
    if (remaining <= 0.001) return BillMonthState.paid;
    if (paidAmount > 0.001) return BillMonthState.partial;
    return BillMonthState.unpaid;
  }
}

class CustomerLedger {
  final double totalBilled;
  final double totalPaid;
  final double totalDue;
  final double advanceCredit;
  final double currentMonthDue;
  final int unpaidMonthsCount;
  final List<MonthBillStatus> monthStatuses;

  const CustomerLedger({
    required this.totalBilled,
    required this.totalPaid,
    required this.totalDue,
    required this.advanceCredit,
    required this.currentMonthDue,
    required this.unpaidMonthsCount,
    required this.monthStatuses,
  });

  /// Allocates all customer payments FIFO across chronologically ordered bills.
  static CustomerLedger compute(
    Customer customer,
    List<CustomerPayment> payments, {
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final currentKey = BillingDateUtils.monthKeyFromDate(reference);

    final sortedBills = List<MonthlyBill>.from(customer.monthlyBills)
      ..sort((a, b) => a.monthKey.compareTo(b.monthKey));

    final totalPaid = payments.fold<double>(0, (sum, p) => sum + p.amount);
    var remainingToAllocate = totalPaid;
    var totalBilled = 0.0;
    var currentMonthDue = 0.0;
    var unpaidMonthsCount = 0;

    final statuses = <MonthBillStatus>[];
    for (final bill in sortedBills) {
      totalBilled += bill.amount;
      final allocated = math.min(bill.amount, math.max(0.0, remainingToAllocate));
      remainingToAllocate = math.max(0.0, remainingToAllocate - allocated);
      final status = MonthBillStatus(bill: bill, paidAmount: allocated);
      statuses.add(status);

      if (status.remaining > 0.001) {
        unpaidMonthsCount++;
      }
      if (bill.monthKey == currentKey) {
        currentMonthDue = status.remaining;
      }
    }

    final totalDue = math.max(0.0, totalBilled - totalPaid);
    final advanceCredit = math.max(0.0, totalPaid - totalBilled);

    return CustomerLedger(
      totalBilled: totalBilled,
      totalPaid: totalPaid,
      totalDue: totalDue,
      advanceCredit: advanceCredit,
      currentMonthDue: currentMonthDue,
      unpaidMonthsCount: unpaidMonthsCount,
      monthStatuses: statuses,
    );
  }
}
