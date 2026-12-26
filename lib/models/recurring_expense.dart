import 'shared_group.dart';

enum RecurringFrequency {
  monthly('monthly', 'Aylık'),
  weekly('weekly', 'Haftalık');

  const RecurringFrequency(this.value, this.label);

  final String value;
  final String label;

  static RecurringFrequency fromValue(String? raw) {
    return raw == 'weekly'
        ? RecurringFrequency.weekly
        : RecurringFrequency.monthly;
  }
}

class RecurringSplitConfigItem {
  const RecurringSplitConfigItem({
    required this.memberId,
    this.shareAmount,
    this.sharePercent,
  });

  final String memberId;
  final double? shareAmount;
  final double? sharePercent;

  Map<String, dynamic> toMap() => {
    'member_id': memberId,
    if (shareAmount != null) 'share_amount': shareAmount,
    if (sharePercent != null) 'share_percent': sharePercent,
  };

  factory RecurringSplitConfigItem.fromMap(Map<String, dynamic> map) {
    return RecurringSplitConfigItem(
      memberId: map['member_id'] as String,
      shareAmount: (map['share_amount'] as num?)?.toDouble(),
      sharePercent: (map['share_percent'] as num?)?.toDouble(),
    );
  }
}

class RecurringExpense {
  const RecurringExpense({
    required this.id,
    required this.groupId,
    required this.payerMemberId,
    required this.title,
    required this.totalAmount,
    required this.category,
    required this.frequency,
    required this.dayOfPeriod,
    required this.splitType,
    required this.splitConfig,
    required this.startDate,
    this.isActive = true,
    this.createdBy,
    required this.createdAt,
  });

  final String id;
  final String groupId;
  final String payerMemberId;
  final String title;
  final double totalAmount;
  final String category;
  final RecurringFrequency frequency;
  final int dayOfPeriod;
  final SplitType splitType;
  final List<RecurringSplitConfigItem> splitConfig;
  final DateTime startDate;
  final bool isActive;
  final String? createdBy;
  final DateTime createdAt;

  static const List<String> weekdayLabels = [
    'Pazartesi',
    'Salı',
    'Çarşamba',
    'Perşembe',
    'Cuma',
    'Cumartesi',
    'Pazar',
  ];

  String get scheduleLabel {
    if (frequency == RecurringFrequency.monthly) {
      return 'Her ayın $dayOfPeriod. günü';
    }
    final safeIdx = (dayOfPeriod - 1).clamp(0, 6);
    return 'Her hafta ${weekdayLabels[safeIdx]}';
  }

  factory RecurringExpense.fromMap(Map<String, dynamic> map) {
    final rawConfig = map['split_config'];
    final config = <RecurringSplitConfigItem>[];
    if (rawConfig is List) {
      for (final item in rawConfig) {
        if (item is Map) {
          config.add(
            RecurringSplitConfigItem.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return RecurringExpense(
      id: map['id'] as String,
      groupId: map['group_id'] as String,
      payerMemberId: map['payer_member_id'] as String,
      title: (map['title'] as String? ?? '').trim(),
      totalAmount: (map['total_amount'] as num).toDouble(),
      category: (map['category'] as String? ?? 'Fatura').trim(),
      frequency: RecurringFrequency.fromValue(map['frequency'] as String?),
      dayOfPeriod: (map['day_of_period'] as num?)?.toInt() ?? 1,
      splitType: SplitType.fromValue(map['split_type'] as String?),
      splitConfig: config,
      startDate:
          DateTime.tryParse(map['start_date'] as String? ?? '') ??
          DateTime.now(),
      isActive: map['is_active'] as bool? ?? true,
      createdBy: map['created_by'] as String?,
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  RecurringExpense copyWith({
    String? payerMemberId,
    String? title,
    double? totalAmount,
    String? category,
    RecurringFrequency? frequency,
    int? dayOfPeriod,
    SplitType? splitType,
    List<RecurringSplitConfigItem>? splitConfig,
    DateTime? startDate,
    bool? isActive,
  }) {
    return RecurringExpense(
      id: id,
      groupId: groupId,
      payerMemberId: payerMemberId ?? this.payerMemberId,
      title: title ?? this.title,
      totalAmount: totalAmount ?? this.totalAmount,
      category: category ?? this.category,
      frequency: frequency ?? this.frequency,
      dayOfPeriod: dayOfPeriod ?? this.dayOfPeriod,
      splitType: splitType ?? this.splitType,
      splitConfig: splitConfig ?? this.splitConfig,
      startDate: startDate ?? this.startDate,
      isActive: isActive ?? this.isActive,
      createdBy: createdBy,
      createdAt: createdAt,
    );
  }
}
