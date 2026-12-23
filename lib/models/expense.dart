abstract final class ExpenseCategories {
  static const List<String> all = [
    'Market',
    'Fatura',
    'Yemek',
    'Ulaşım',
    'Diğer',
  ];

  static const String settlement = 'Mahsuplaşma';
}

class Expense {
  const Expense({
    this.id,
    required this.groupId,
    required this.payerId,
    required this.title,
    required this.totalAmount,
    required this.category,
    required this.date,
    this.receiptImagePath,
    this.isSettlement = false,
  });

  final int? id;
  final int groupId;
  final int payerId;
  final String title;
  final double totalAmount;
  final String category;
  final DateTime date;
  final String? receiptImagePath;
  final bool isSettlement;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'group_id': groupId,
      'payer_id': payerId,
      'title': title,
      'total_amount': totalAmount,
      'category': category,
      'date': date.toIso8601String(),
      'receipt_image_path': receiptImagePath,
      'is_settlement': isSettlement ? 1 : 0,
    };
  }

  factory Expense.fromMap(Map<String, Object?> map) {
    return Expense(
      id: map['id'] as int?,
      groupId: map['group_id'] as int,
      payerId: map['payer_id'] as int,
      title: map['title'] as String,
      totalAmount: (map['total_amount'] as num).toDouble(),
      category: map['category'] as String,
      date: DateTime.parse(map['date'] as String),
      receiptImagePath: map['receipt_image_path'] as String?,
      isSettlement: (map['is_settlement'] as int? ?? 0) == 1,
    );
  }

  Expense copyWith({
    int? id,
    int? groupId,
    int? payerId,
    String? title,
    double? totalAmount,
    String? category,
    DateTime? date,
    String? receiptImagePath,
    bool clearReceiptImagePath = false,
    bool? isSettlement,
  }) {
    return Expense(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      payerId: payerId ?? this.payerId,
      title: title ?? this.title,
      totalAmount: totalAmount ?? this.totalAmount,
      category: category ?? this.category,
      date: date ?? this.date,
      receiptImagePath: clearReceiptImagePath
          ? null
          : (receiptImagePath ?? this.receiptImagePath),
      isSettlement: isSettlement ?? this.isSettlement,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Expense &&
        other.id == id &&
        other.groupId == groupId &&
        other.payerId == payerId &&
        other.title == title &&
        other.totalAmount == totalAmount &&
        other.category == category &&
        other.date == date &&
        other.receiptImagePath == receiptImagePath &&
        other.isSettlement == isSettlement;
  }

  @override
  int get hashCode => Object.hash(
    id,
    groupId,
    payerId,
    title,
    totalAmount,
    category,
    date,
    receiptImagePath,
    isSettlement,
  );

  @override
  String toString() {
    return 'Expense(id: $id, groupId: $groupId, payerId: $payerId, '
        'title: $title, totalAmount: $totalAmount, category: $category, '
        'date: $date, receiptImagePath: $receiptImagePath, '
        'isSettlement: $isSettlement)';
  }
}
