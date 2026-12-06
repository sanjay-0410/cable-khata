import 'dart:math' as math;

enum LentBorrowedType { lent, borrowed }

class LentBorrowedRecord {
  final String id;
  final LentBorrowedType type;
  final String name;
  final double amount;
  final double repaidAmount;
  final String category;
  final String description;
  final DateTime date;

  const LentBorrowedRecord({
    required this.id,
    required this.type,
    required this.name,
    required this.amount,
    this.repaidAmount = 0,
    this.category = 'Personal',
    this.description = '',
    required this.date,
  });

  double get remainingAmount => math.max(0, amount - repaidAmount);
  bool get isSettled => remainingAmount <= 0.001;

  LentBorrowedRecord copyWith({
    String? id,
    LentBorrowedType? type,
    String? name,
    double? amount,
    double? repaidAmount,
    String? category,
    String? description,
    DateTime? date,
  }) {
    return LentBorrowedRecord(
      id: id ?? this.id,
      type: type ?? this.type,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      repaidAmount: repaidAmount ?? this.repaidAmount,
      category: category ?? this.category,
      description: description ?? this.description,
      date: date ?? this.date,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'name': name,
        'amount': amount,
        'repaidAmount': repaidAmount,
        'category': category,
        'description': description,
        'date': date.toIso8601String(),
      };

  factory LentBorrowedRecord.fromJson(
    Map<String, dynamic> json, {
    required LentBorrowedType defaultType,
  }) {
    final typeStr = json['type']?.toString();
    final resolvedType = typeStr == LentBorrowedType.borrowed.name
        ? LentBorrowedType.borrowed
        : typeStr == LentBorrowedType.lent.name
            ? LentBorrowedType.lent
            : defaultType;

    return LentBorrowedRecord(
      id: json['id']?.toString() ?? '',
      type: resolvedType,
      name: json['name']?.toString() ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      repaidAmount: (json['repaidAmount'] as num?)?.toDouble() ?? 0,
      category: (json['category']?.toString().isNotEmpty ?? false)
          ? json['category'].toString()
          : 'Personal',
      description: json['description']?.toString() ?? '',
      date: DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class AppTransaction {
  final String id;
  final String name;
  final double amount;
  final String type;
  final String description;
  final DateTime date;
  final String? method;
  final String? category;
  final String? customerId;

  const AppTransaction({
    required this.id,
    required this.name,
    required this.amount,
    required this.type,
    this.description = '',
    required this.date,
    this.method,
    this.category,
    this.customerId,
  });

  bool get isIncoming =>
      type == 'Customer Payment' ||
      type == 'Money Borrowed' ||
      type == 'Lent Repayment' ||
      type == 'Other Income';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'amount': amount,
        'type': type,
        'description': description,
        'date': date.toIso8601String(),
        if (method != null) 'method': method,
        if (category != null) 'category': category,
        if (customerId != null) 'customerId': customerId,
      };

  factory AppTransaction.fromJson(Map<String, dynamic> json, {int index = 0}) {
    final rawAmount = json['amount'];
    final parsedAmount = rawAmount is num
        ? rawAmount.toDouble()
        : double.tryParse(rawAmount?.toString() ?? '') ?? 0.0;

    return AppTransaction(
      id: json['id']?.toString() ?? 'legacy_tx_$index',
      name: json['name']?.toString() ?? '',
      amount: parsedAmount,
      type: json['type']?.toString() ?? 'Customer Payment',
      description: json['description']?.toString() ?? '',
      date: DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime.now(),
      method: json['method']?.toString(),
      category: json['category']?.toString(),
      customerId: json['customerId']?.toString(),
    );
  }
}
