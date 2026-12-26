class ExpenseHistoryEntry {
  const ExpenseHistoryEntry({
    required this.id,
    required this.expenseId,
    required this.groupId,
    this.changedBy,
    required this.changerName,
    required this.fieldName,
    this.oldValue,
    this.newValue,
    required this.changedAt,
  });

  final String id;
  final String expenseId;
  final String groupId;
  final String? changedBy;
  final String changerName;
  final String fieldName;
  final String? oldValue;
  final String? newValue;
  final DateTime changedAt;

  String get fieldLabel => switch (fieldName) {
    'title' => 'Başlık',
    'total_amount' => 'Tutar',
    'category' => 'Kategori',
    'payer_member_id' => 'Ödeyen',
    'split_type' => 'Bölüştürme Tipi',
    'date' => 'Tarih',
    'splits' => 'Pay Dağılımı',
    _ => fieldName,
  };

  String formatValue(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '-';
    if (fieldName == 'split_type') {
      return switch (raw) {
        'equal' => 'Eşit',
        'custom' => 'Özel Tutar',
        'percent' => 'Yüzde (%)',
        _ => raw,
      };
    }
    if (fieldName == 'total_amount') {
      return '${raw.replaceAll('.', ',')} ₺';
    }
    return raw;
  }

  factory ExpenseHistoryEntry.fromMap(Map<String, dynamic> map) {
    return ExpenseHistoryEntry(
      id: map['id'] as String,
      expenseId: map['expense_id'] as String,
      groupId: map['group_id'] as String,
      changedBy: map['changed_by'] as String?,
      changerName: (map['changer_name'] as String? ?? 'Üye').trim(),
      fieldName: (map['field_name'] as String? ?? '').trim(),
      oldValue: map['old_value'] as String?,
      newValue: map['new_value'] as String?,
      changedAt:
          DateTime.tryParse(map['changed_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
