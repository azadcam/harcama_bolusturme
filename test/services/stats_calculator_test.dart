import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/services/stats_calculator.dart';

void main() {
  final date = DateTime(2026, 12, 26);
  final ali = SharedGroupMember(
    id: 'm1',
    groupId: 'g1',
    userId: 'u1',
    displayName: 'Ali',
    joinedAt: date,
  );
  final ayse = SharedGroupMember(
    id: 'm2',
    groupId: 'g1',
    userId: 'u2',
    displayName: 'Ayşe',
    joinedAt: date,
  );
  final mehmet = SharedGroupMember(
    id: 'm3',
    groupId: 'g1',
    userId: 'u3',
    displayName: 'Mehmet',
    joinedAt: date,
  );

  group('StatsCalculator', () {
    test('bos harcama listesinde sifir ozet ve uyeler icin 0 doner', () {
      final stats = StatsCalculator.calculate(
        members: [ali, ayse],
        expenses: const [],
        splits: const [],
        currentUserId: 'u1',
        now: date,
      );

      expect(stats.totalExpense, 0);
      expect(stats.expenseCount, 0);
      expect(stats.averageExpense, 0);
      expect(stats.currentUserMonthlyShare, 0);
      expect(stats.categoryStats, isEmpty);
      expect(stats.memberPaymentStats.map((s) => s.totalPaid), [0, 0]);
    });

    test('mahsuplasma kayitlarini istatistiklerden haric tutar', () {
      final expenses = [
        SharedExpense(
          id: 'e1',
          groupId: 'g1',
          payerMemberId: ali.id,
          title: 'Market',
          totalAmount: 300,
          category: 'Market',
          date: date,
          createdAt: date,
        ),
        SharedExpense(
          id: 'e2',
          groupId: 'g1',
          payerMemberId: ayse.id,
          title: 'Yemek',
          totalAmount: 100,
          category: 'Yemek',
          date: date,
          createdAt: date,
        ),
        SharedExpense(
          id: 'e3',
          groupId: 'g1',
          payerMemberId: ayse.id,
          title: 'Borç Ödemesi',
          totalAmount: 150,
          category: ExpenseCategories.settlement,
          date: date,
          isSettlement: true,
          createdAt: date,
        ),
      ];
      final splits = [
        SharedExpenseSplit(
          id: 's1',
          expenseId: 'e1',
          memberId: ali.id,
          shareAmount: 150,
        ),
        SharedExpenseSplit(
          id: 's2',
          expenseId: 'e1',
          memberId: ayse.id,
          shareAmount: 150,
        ),
        SharedExpenseSplit(
          id: 's3',
          expenseId: 'e2',
          memberId: ali.id,
          shareAmount: 50,
        ),
        SharedExpenseSplit(
          id: 's4',
          expenseId: 'e2',
          memberId: ayse.id,
          shareAmount: 50,
        ),
        SharedExpenseSplit(
          id: 's5',
          expenseId: 'e3',
          memberId: ali.id,
          shareAmount: 150,
        ),
      ];

      final stats = StatsCalculator.calculate(
        members: [ali, ayse, mehmet],
        expenses: expenses,
        splits: splits,
        currentUserId: 'u1',
        now: date,
      );

      expect(stats.totalExpense, 400.0);
      expect(stats.expenseCount, 2);
      expect(stats.averageExpense, 200.0);
      expect(stats.currentUserMonthlyShare, 200.0);

      expect(stats.categoryStats, hasLength(2));
      expect(stats.categoryStats.first.category, 'Market');
      expect(stats.categoryStats.first.amount, 300.0);
      expect(stats.categoryStats.first.percentage, closeTo(75.0, 0.01));
      expect(stats.categoryStats.last.category, 'Yemek');
      expect(stats.categoryStats.last.amount, 100.0);
      expect(stats.categoryStats.last.percentage, closeTo(25.0, 0.01));

      expect(stats.memberPaymentStats.map((s) => s.member.displayName), [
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
