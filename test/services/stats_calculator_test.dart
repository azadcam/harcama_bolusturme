import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/member.dart';
import 'package:harcama_bolusturme/services/stats_calculator.dart';

void main() {
  const ali = Member(id: 1, groupId: 1, name: 'Ali');
  const ayse = Member(id: 2, groupId: 1, name: 'Ayşe');
  const mehmet = Member(id: 3, groupId: 1, name: 'Mehmet');
  final date = DateTime(2026, 12, 23);

  group('StatsCalculator', () {
    test('bos harcama listesinde sifir ozet ve uyeler icin 0 doner', () {
      final stats = StatsCalculator.calculate(
        members: [ali, ayse],
        expenses: const [],
      );

      expect(stats.totalExpense, 0);
      expect(stats.expenseCount, 0);
      expect(stats.averageExpense, 0);
      expect(stats.categoryStats, isEmpty);
      expect(stats.memberPaymentStats.map((s) => s.totalPaid), [0, 0]);
    });

    test('mahsuplasma kayitlarini istatistiklerden haric tutar', () {
      final expenses = [
        Expense(
          id: 1,
          groupId: 1,
          payerId: ali.id!,
          title: 'Market',
          totalAmount: 300,
          category: 'Market',
          date: date,
        ),
        Expense(
          id: 2,
          groupId: 1,
          payerId: ayse.id!,
          title: 'Yemek',
          totalAmount: 100,
          category: 'Yemek',
          date: date,
        ),
        Expense(
          id: 3,
          groupId: 1,
          payerId: ayse.id!,
          title: 'Borç Ödemesi',
          totalAmount: 150,
          category: ExpenseCategories.settlement,
          date: date,
          isSettlement: true,
        ),
      ];

      final stats = StatsCalculator.calculate(
        members: [ali, ayse, mehmet],
        expenses: expenses,
      );

      expect(stats.totalExpense, 400.0);
      expect(stats.expenseCount, 2);
      expect(stats.averageExpense, 200.0);

      expect(stats.categoryStats, hasLength(2));
      expect(stats.categoryStats.first.category, 'Market');
      expect(stats.categoryStats.first.amount, 300.0);
      expect(stats.categoryStats.first.percentage, closeTo(75.0, 0.01));
      expect(stats.categoryStats.last.category, 'Yemek');
      expect(stats.categoryStats.last.amount, 100.0);
      expect(stats.categoryStats.last.percentage, closeTo(25.0, 0.01));

      final percentageSum = stats.categoryStats.fold<double>(
        0,
        (sum, c) => sum + c.percentage,
      );
      expect(percentageSum, closeTo(100.0, 0.01));

      expect(stats.memberPaymentStats.map((s) => s.member.name), [
        'Ali',
        'Ayşe',
        'Mehmet',
      ]);
      expect(stats.memberPaymentStats.map((s) => s.totalPaid), [
        300.0,
        100.0,
        0.0,
      ]);
    });
  });
}
