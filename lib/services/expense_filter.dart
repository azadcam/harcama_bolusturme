import '../models/shared_group.dart';
import 'debt_simplifier.dart';

class ExpenseFilterCriteria {
  const ExpenseFilterCriteria({
    this.query = '',
    this.memberId,
    this.category,
    this.startDate,
    this.endDate,
    this.minAmountKurus,
    this.maxAmountKurus,
  });

  static const ExpenseFilterCriteria empty = ExpenseFilterCriteria();

  final String query;
  final String? memberId;
  final String? category;
  final DateTime? startDate;
  final DateTime? endDate;
  final int? minAmountKurus;
  final int? maxAmountKurus;

  bool get hasQuery => query.trim().isNotEmpty;
  bool get hasMember => memberId != null && memberId!.trim().isNotEmpty;
  bool get hasCategory => category != null && category!.trim().isNotEmpty;
  bool get hasDateRange => startDate != null || endDate != null;
  bool get hasAmountRange => minAmountKurus != null || maxAmountKurus != null;

  int get activePanelFilterCount =>
      (hasMember ? 1 : 0) +
      (hasCategory ? 1 : 0) +
      (hasDateRange ? 1 : 0) +
      (hasAmountRange ? 1 : 0);

  int get activeFilterCount => (hasQuery ? 1 : 0) + activePanelFilterCount;

  bool get isEmpty => activeFilterCount == 0;
  bool get hasActiveFilters => activeFilterCount > 0;

  ExpenseFilterCriteria copyWith({
    String? query,
    String? memberId,
    bool clearMember = false,
    String? category,
    bool clearCategory = false,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
    bool clearDateRange = false,
    int? minAmountKurus,
    bool clearMinAmount = false,
    int? maxAmountKurus,
    bool clearMaxAmount = false,
    bool clearAmountRange = false,
  }) {
    return ExpenseFilterCriteria(
      query: query ?? this.query,
      memberId: clearMember ? null : (memberId ?? this.memberId),
      category: clearCategory ? null : (category ?? this.category),
      startDate: (clearDateRange || clearStartDate)
          ? null
          : (startDate ?? this.startDate),
      endDate: (clearDateRange || clearEndDate)
          ? null
          : (endDate ?? this.endDate),
      minAmountKurus: (clearAmountRange || clearMinAmount)
          ? null
          : (minAmountKurus ?? this.minAmountKurus),
      maxAmountKurus: (clearAmountRange || clearMaxAmount)
          ? null
          : (maxAmountKurus ?? this.maxAmountKurus),
    );
  }
}

/// Harcama arama ve çoklu kriter filtreleme servisi.
/// Türkçe büyük/küçük harf duyarsız metin eşleştirmesi ve kuruş bazlı
/// tutar aralığı karşılaştırması yapar.
abstract final class ExpenseFilter {
  static String normalizeTurkish(String input) {
    return input
        .replaceAll('I\u0307', 'i')
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .replaceAll('Ş', 'ş')
        .replaceAll('Ğ', 'ğ')
        .replaceAll('Ü', 'ü')
        .replaceAll('Ö', 'ö')
        .replaceAll('Ç', 'ç')
        .toLowerCase();
  }

  static DateTime _dayOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static List<SharedExpense> apply({
    required List<SharedExpense> expenses,
    required List<SharedExpenseSplit> splits,
    required ExpenseFilterCriteria criteria,
  }) {
    if (criteria.isEmpty) {
      return List<SharedExpense>.from(expenses);
    }

    final normalizedQuery = normalizeTurkish(criteria.query.trim());
    final hasQuery = normalizedQuery.isNotEmpty;
    final memberId = criteria.hasMember ? criteria.memberId!.trim() : null;
    final category = criteria.hasCategory ? criteria.category!.trim() : null;
    final startDay = criteria.startDate == null
        ? null
        : _dayOnly(criteria.startDate!);
    final endDay = criteria.endDate == null
        ? null
        : _dayOnly(criteria.endDate!);
    final minKurus = criteria.minAmountKurus;
    final maxKurus = criteria.maxAmountKurus;

    final participantsByExpenseId = <String, Set<String>>{};
    if (memberId != null) {
      for (final split in splits) {
        participantsByExpenseId
            .putIfAbsent(split.expenseId, () => <String>{})
            .add(split.memberId);
      }
    }

    return expenses.where((expense) {
      if (hasQuery) {
        final title = normalizeTurkish(expense.title);
        final note = normalizeTurkish(expense.paymentNote ?? '');
        if (!title.contains(normalizedQuery) &&
            !note.contains(normalizedQuery)) {
          return false;
        }
      }

      if (memberId != null) {
        final isPayer = expense.payerMemberId == memberId;
        final isParticipant =
            participantsByExpenseId[expense.id]?.contains(memberId) ?? false;
        if (!isPayer && !isParticipant) {
          return false;
        }
      }

      if (category != null && expense.category != category) {
        return false;
      }

      if (startDay != null || endDay != null) {
        final expenseDay = _dayOnly(expense.date);
        if (startDay != null && expenseDay.isBefore(startDay)) {
          return false;
        }
        if (endDay != null && expenseDay.isAfter(endDay)) {
          return false;
        }
      }

      if (minKurus != null || maxKurus != null) {
        final amountKurus = DebtSimplifier.toKurus(expense.totalAmount);
        if (minKurus != null && amountKurus < minKurus) {
          return false;
        }
        if (maxKurus != null && amountKurus > maxKurus) {
          return false;
        }
      }

      return true;
    }).toList();
  }
}
