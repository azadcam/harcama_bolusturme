class ExpenseSplit {
  const ExpenseSplit({
    this.id,
    required this.expenseId,
    required this.memberId,
    required this.shareAmount,
  });

  final int? id;
  final int expenseId;
  final int memberId;
  final double shareAmount;

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'expense_id': expenseId,
      'member_id': memberId,
      'share_amount': shareAmount,
    };
  }

  factory ExpenseSplit.fromMap(Map<String, Object?> map) {
    return ExpenseSplit(
      id: map['id'] as int?,
      expenseId: map['expense_id'] as int,
      memberId: map['member_id'] as int,
      shareAmount: (map['share_amount'] as num).toDouble(),
    );
  }

  ExpenseSplit copyWith({
    int? id,
    int? expenseId,
    int? memberId,
    double? shareAmount,
  }) {
    return ExpenseSplit(
      id: id ?? this.id,
      expenseId: expenseId ?? this.expenseId,
      memberId: memberId ?? this.memberId,
      shareAmount: shareAmount ?? this.shareAmount,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExpenseSplit &&
        other.id == id &&
        other.expenseId == expenseId &&
        other.memberId == memberId &&
        other.shareAmount == shareAmount;
  }

  @override
  int get hashCode => Object.hash(id, expenseId, memberId, shareAmount);

  @override
  String toString() {
    return 'ExpenseSplit(id: $id, expenseId: $expenseId, '
        'memberId: $memberId, shareAmount: $shareAmount)';
  }
}
