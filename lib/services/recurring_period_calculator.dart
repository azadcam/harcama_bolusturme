import '../models/recurring_expense.dart';
import '../models/shared_group.dart';
import 'debt_simplifier.dart';

class DueRecurringPeriod {
  const DueRecurringPeriod({required this.periodKey, required this.dueDate});

  final String periodKey;
  final DateTime dueDate;
}

class RecurringPeriodCalculator {
  const RecurringPeriodCalculator._();

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static int _daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  static String isoWeekKey(DateTime date) {
    final normalized = _dateOnly(date);
    // ISO 8601: Perşembe günü ait olduğu yıl belirleyicidir.
    final thursday = normalized.add(
      Duration(days: DateTime.thursday - normalized.weekday),
    );
    final firstJan = DateTime(thursday.year, 1, 1);
    final weekNumber = ((thursday.difference(firstJan).inDays) ~/ 7) + 1;
    return '${thursday.year}-W${weekNumber.toString().padLeft(2, '0')}';
  }

  static List<DueRecurringPeriod> duePeriods(
    RecurringExpense template, {
    required DateTime asOfDate,
  }) {
    if (!template.isActive) return const [];
    final start = _dateOnly(template.startDate);
    final today = _dateOnly(asOfDate);
    if (start.isAfter(today)) return const [];

    final periods = <DueRecurringPeriod>[];
    if (template.frequency == RecurringFrequency.monthly) {
      var year = start.year;
      var month = start.month;
      while (year < today.year ||
          (year == today.year && month <= today.month)) {
        final maxDay = _daysInMonth(year, month);
        final dueDay = template.dayOfPeriod.clamp(1, maxDay);
        final due = DateTime(year, month, dueDay);
        if (!due.isBefore(start) && !due.isAfter(today)) {
          final key =
              '${due.year.toString().padLeft(4, '0')}-${due.month.toString().padLeft(2, '0')}';
          periods.add(DueRecurringPeriod(periodKey: key, dueDate: due));
        }
        if (month == 12) {
          year++;
          month = 1;
        } else {
          month++;
        }
      }
    } else {
      final startMonday = start.subtract(Duration(days: start.weekday - 1));
      final todayMonday = today.subtract(Duration(days: today.weekday - 1));
      final dayOffset = template.dayOfPeriod.clamp(1, 7) - 1;
      var cursor = startMonday;
      while (!cursor.isAfter(todayMonday)) {
        final due = cursor.add(Duration(days: dayOffset));
        if (!due.isBefore(start) && !due.isAfter(today)) {
          periods.add(
            DueRecurringPeriod(periodKey: isoWeekKey(due), dueDate: due),
          );
        }
        cursor = cursor.add(const Duration(days: 7));
      }
    }
    return periods;
  }

  static List<ExpenseSplitDraft> computeSplits(RecurringExpense template) {
    final config = template.splitConfig;
    if (config.isEmpty) {
      throw ArgumentError(
        'Tekrarlayan gider için en az bir katılımcı gerekli.',
      );
    }
    final totalKurus = DebtSimplifier.toKurus(template.totalAmount);
    final totalAmount = DebtSimplifier.fromKurus(totalKurus);

    if (template.splitType == SplitType.equal) {
      final shares = DebtSimplifier.splitEqually(totalAmount, config.length);
      return [
        for (var i = 0; i < config.length; i++)
          ExpenseSplitDraft(
            memberId: config[i].memberId,
            shareAmount: shares[i],
          ),
      ];
    }

    if (template.splitType == SplitType.custom) {
      var sumKurus = 0;
      final drafts = <ExpenseSplitDraft>[];
      for (final item in config) {
        final shareKurus = DebtSimplifier.toKurus(item.shareAmount ?? 0);
        if (shareKurus < 0) {
          throw ArgumentError('Pay tutarları negatif olamaz.');
        }
        sumKurus += shareKurus;
        drafts.add(
          ExpenseSplitDraft(
            memberId: item.memberId,
            shareAmount: DebtSimplifier.fromKurus(shareKurus),
          ),
        );
      }
      if (sumKurus != totalKurus) {
        throw ArgumentError(
          'Pay toplamı harcama tutarına tam eşit olmalıdır (fark: ${totalKurus - sumKurus} kuruş).',
        );
      }
      return drafts;
    }

    final percents = config.map((c) => c.sharePercent ?? 0).toList();
    final shares = DebtSimplifier.splitByPercentages(totalAmount, percents);
    return [
      for (var i = 0; i < config.length; i++)
        ExpenseSplitDraft(
          memberId: config[i].memberId,
          shareAmount: shares[i],
          sharePercent: DebtSimplifier.toBasisPoints(percents[i]) / 100.0,
        ),
    ];
  }
}
