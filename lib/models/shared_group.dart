import 'expense_history.dart';
import 'guest_claim_request.dart';
import 'payment_method.dart';
import 'recurring_expense.dart';
import 'user_profile.dart';

enum SplitType {
  equal('equal', 'Eşit'),
  custom('custom', 'Özel Tutar'),
  percent('percent', 'Yüzde (%)');

  const SplitType(this.value, this.label);

  final String value;
  final String label;

  static SplitType fromValue(String? raw) {
    return switch (raw) {
      'custom' => SplitType.custom,
      'percent' => SplitType.percent,
      _ => SplitType.equal,
    };
  }
}

class SharedGroup {
  const SharedGroup({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.createdBy,
    this.isArchived = false,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String inviteCode;
  final String createdBy;
  final bool isArchived;
  final DateTime createdAt;

  factory SharedGroup.fromMap(Map<String, dynamic> map) {
    return SharedGroup(
      id: map['id'] as String,
      name: (map['name'] as String? ?? '').trim(),
      inviteCode: (map['invite_code'] as String? ?? '').trim(),
      createdBy: map['created_by'] as String,
      isArchived: map['is_archived'] as bool? ?? false,
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  SharedGroup copyWith({String? name, String? inviteCode, bool? isArchived}) {
    return SharedGroup(
      id: id,
      name: name ?? this.name,
      inviteCode: inviteCode ?? this.inviteCode,
      createdBy: createdBy,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt,
    );
  }
}

class SharedGroupMember {
  const SharedGroupMember({
    required this.id,
    required this.groupId,
    this.userId,
    required this.displayName,
    this.isGuest = false,
    required this.joinedAt,
    this.leftAt,
  });

  final String id;
  final String groupId;
  final String? userId;
  final String displayName;
  final bool isGuest;
  final DateTime joinedAt;
  final DateTime? leftAt;

  bool get isActive => leftAt == null;
  bool get hasLeft => leftAt != null;

  factory SharedGroupMember.fromMap(Map<String, dynamic> map) {
    return SharedGroupMember(
      id: map['id'] as String,
      groupId: map['group_id'] as String,
      userId: map['user_id'] as String?,
      displayName: (map['display_name'] as String? ?? '').trim(),
      isGuest: map['is_guest'] as bool? ?? false,
      joinedAt:
          DateTime.tryParse(map['joined_at'] as String? ?? '') ??
          DateTime.now(),
      leftAt: map['left_at'] == null
          ? null
          : DateTime.tryParse(map['left_at'] as String),
    );
  }

  SharedGroupMember copyWith({
    String? displayName,
    DateTime? leftAt,
    bool clearLeftAt = false,
  }) {
    return SharedGroupMember(
      id: id,
      groupId: groupId,
      userId: userId,
      displayName: displayName ?? this.displayName,
      isGuest: isGuest,
      joinedAt: joinedAt,
      leftAt: clearLeftAt ? null : (leftAt ?? this.leftAt),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SharedGroupMember && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

class SharedExpense {
  const SharedExpense({
    required this.id,
    required this.groupId,
    required this.payerMemberId,
    required this.title,
    required this.totalAmount,
    required this.category,
    this.splitType = SplitType.equal,
    required this.date,
    this.receiptImageUrl,
    this.isSettlement = false,
    this.createdBy,
    required this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.deletedBy,
    this.recurringId,
    this.recurringPeriod,
    this.paymentMethod = PaymentMethod.transfer,
    this.paymentNote,
    this.paymentReceiptPath,
  });

  final String id;
  final String groupId;
  final String payerMemberId;
  final String title;
  final double totalAmount;
  final String category;
  final SplitType splitType;
  final DateTime date;
  final String? receiptImageUrl;
  final bool isSettlement;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final String? deletedBy;
  final String? recurringId;
  final String? recurringPeriod;
  final PaymentMethod paymentMethod;
  final String? paymentNote;
  final String? paymentReceiptPath;

  bool get isEdited => updatedAt != null;
  bool get isDeleted => deletedAt != null;
  bool get isActive => deletedAt == null;
  bool get isRecurring => recurringId != null;

  factory SharedExpense.fromMap(Map<String, dynamic> map) {
    return SharedExpense(
      id: map['id'] as String,
      groupId: map['group_id'] as String,
      payerMemberId: map['payer_member_id'] as String,
      title: (map['title'] as String? ?? '').trim(),
      totalAmount: (map['total_amount'] as num).toDouble(),
      category: (map['category'] as String? ?? 'Diğer').trim(),
      splitType: SplitType.fromValue(map['split_type'] as String?),
      date: DateTime.tryParse(map['date'] as String? ?? '') ?? DateTime.now(),
      receiptImageUrl: map['receipt_image_url'] as String?,
      isSettlement: map['is_settlement'] as bool? ?? false,
      createdBy: map['created_by'] as String?,
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
      updatedAt: map['updated_at'] == null
          ? null
          : DateTime.tryParse(map['updated_at'] as String),
      deletedAt: map['deleted_at'] == null
          ? null
          : DateTime.tryParse(map['deleted_at'] as String),
      deletedBy: map['deleted_by'] as String?,
      recurringId: map['recurring_id'] as String?,
      recurringPeriod: map['recurring_period'] as String?,
      paymentMethod: PaymentMethod.fromValue(map['payment_method'] as String?),
      paymentNote: (map['payment_note'] as String?)?.trim().isEmpty == true
          ? null
          : (map['payment_note'] as String?)?.trim(),
      paymentReceiptPath:
          (map['payment_receipt_path'] as String?)?.trim().isEmpty == true
          ? null
          : (map['payment_receipt_path'] as String?)?.trim(),
    );
  }

  SharedExpense copyWith({
    String? payerMemberId,
    String? title,
    double? totalAmount,
    String? category,
    SplitType? splitType,
    DateTime? date,
    String? receiptImageUrl,
    bool clearReceiptImageUrl = false,
    DateTime? updatedAt,
    DateTime? deletedAt,
    String? deletedBy,
    bool clearDeleted = false,
    PaymentMethod? paymentMethod,
    String? paymentNote,
    String? paymentReceiptPath,
  }) {
    return SharedExpense(
      id: id,
      groupId: groupId,
      payerMemberId: payerMemberId ?? this.payerMemberId,
      title: title ?? this.title,
      totalAmount: totalAmount ?? this.totalAmount,
      category: category ?? this.category,
      splitType: splitType ?? this.splitType,
      date: date ?? this.date,
      receiptImageUrl: clearReceiptImageUrl
          ? null
          : (receiptImageUrl ?? this.receiptImageUrl),
      isSettlement: isSettlement,
      createdBy: createdBy,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeleted ? null : (deletedAt ?? this.deletedAt),
      deletedBy: clearDeleted ? null : (deletedBy ?? this.deletedBy),
      recurringId: recurringId,
      recurringPeriod: recurringPeriod,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentNote: paymentNote ?? this.paymentNote,
      paymentReceiptPath: paymentReceiptPath ?? this.paymentReceiptPath,
    );
  }
}

class SharedExpenseSplit {
  const SharedExpenseSplit({
    required this.id,
    required this.expenseId,
    required this.memberId,
    required this.shareAmount,
    this.sharePercent,
  });

  final String id;
  final String expenseId;
  final String memberId;
  final double shareAmount;
  final double? sharePercent;

  factory SharedExpenseSplit.fromMap(Map<String, dynamic> map) {
    return SharedExpenseSplit(
      id: map['id'] as String,
      expenseId: map['expense_id'] as String,
      memberId: map['member_id'] as String,
      shareAmount: (map['share_amount'] as num).toDouble(),
      sharePercent: (map['share_percent'] as num?)?.toDouble(),
    );
  }
}

class SharedGroupDetailData {
  const SharedGroupDetailData({
    required this.group,
    required this.members,
    required this.expenses,
    required this.splits,
    required this.settlementRequests,
    required this.memberProfiles,
    this.expenseHistory = const [],
    this.guestClaimRequests = const [],
    this.recurringExpenses = const [],
  });

  final SharedGroup group;
  final List<SharedGroupMember> members;
  final List<SharedExpense> expenses;
  final List<SharedExpenseSplit> splits;
  final List<SettlementRequestInfo> settlementRequests;
  final Map<String, UserProfile> memberProfiles;
  final List<ExpenseHistoryEntry> expenseHistory;
  final List<GuestClaimRequest> guestClaimRequests;
  final List<RecurringExpense> recurringExpenses;

  List<ExpenseHistoryEntry> historyForExpense(String expenseId) {
    final entries =
        expenseHistory.where((h) => h.expenseId == expenseId).toList()
          ..sort((a, b) => b.changedAt.compareTo(a.changedAt));
    return entries;
  }

  bool isExpenseEdited(SharedExpense expense) =>
      expense.isEdited || expenseHistory.any((h) => h.expenseId == expense.id);

  /// Bir harcamayı yalnızca oluşturan (`createdBy`), ödeyen üye veya grup
  /// kurucusu düzenleyebilir / iptal edebilir. Mahsuplaşma kayıtları
  /// [canCancelSettlement] üzerinden yönetilir.
  bool canManageExpense(SharedExpense expense, String? userId) {
    if (userId == null || expense.isDeleted || expense.isSettlement) {
      return false;
    }
    if (expense.createdBy == userId || group.createdBy == userId) {
      return true;
    }
    return members.any(
      (m) => m.id == expense.payerMemberId && m.userId == userId,
    );
  }

  /// Kaydedilen bir ödeme (mahsuplaşma) kaydını yalnızca ödemeyi kaydeden
  /// (`createdBy`) veya ilgili alacaklı üyenin kullanıcısı iptal edebilir.
  bool canCancelSettlement(SharedExpense expense, String? userId) {
    if (userId == null || expense.isDeleted || !expense.isSettlement) {
      return false;
    }
    if (expense.createdBy == userId) {
      return true;
    }
    return splits
        .where((s) => s.expenseId == expense.id)
        .any(
          (s) => members.any((m) => m.id == s.memberId && m.userId == userId),
        );
  }

  /// Misafir borçlunun ödemesini yalnızca ilgili alacaklı üye (alacaklı da
  /// misafirse grup kurucusu) kaydedebilir.
  bool canRecordGuestSettlement({
    required SharedGroupMember fromMember,
    required SharedGroupMember toMember,
    required String? userId,
  }) {
    if (userId == null) return false;
    if (!fromMember.isActive || !toMember.isActive) return false;
    if (!fromMember.isGuest || fromMember.userId != null) return false;
    if (toMember.userId != null) {
      return toMember.userId == userId;
    }
    return group.createdBy == userId;
  }
}

class SettlementRequestInfo {
  const SettlementRequestInfo({
    required this.id,
    required this.groupId,
    required this.fromMemberId,
    required this.toMemberId,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.resolvedAt,
    this.paymentMethod = PaymentMethod.transfer,
    this.paymentNote,
    this.paymentReceiptPath,
  });

  final String id;
  final String groupId;
  final String fromMemberId;
  final String toMemberId;
  final double amount;
  final String status;
  final DateTime createdAt;
  final DateTime? resolvedAt;
  final PaymentMethod paymentMethod;
  final String? paymentNote;
  final String? paymentReceiptPath;

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
  bool get hasReceipt =>
      paymentReceiptPath != null && paymentReceiptPath!.trim().isNotEmpty;
}

class GroupMemberDraft {
  const GroupMemberDraft({
    this.userId,
    required this.displayName,
    this.isGuest = false,
  });

  final String? userId;
  final String displayName;
  final bool isGuest;
}

class ExpenseSplitDraft {
  const ExpenseSplitDraft({
    required this.memberId,
    required this.shareAmount,
    this.sharePercent,
  });

  final String memberId;
  final double shareAmount;
  final double? sharePercent;
}
