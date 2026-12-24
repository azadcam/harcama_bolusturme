class ActivityLog {
  const ActivityLog({
    required this.id,
    required this.groupId,
    required this.actorName,
    required this.actionType,
    required this.description,
    this.amount,
    required this.createdAt,
  });

  final String id;
  final String groupId;
  final String actorName;
  final String actionType;
  final String description;
  final double? amount;
  final DateTime createdAt;

  factory ActivityLog.fromMap(Map<String, dynamic> map) {
    return ActivityLog(
      id: map['id'] as String,
      groupId: map['group_id'] as String,
      actorName: (map['actor_name'] as String? ?? '').trim(),
      actionType: (map['action_type'] as String? ?? 'info').trim(),
      description: (map['description'] as String? ?? '').trim(),
      amount: (map['amount'] as num?)?.toDouble(),
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
