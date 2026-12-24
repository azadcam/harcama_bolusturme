import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:harcama_bolusturme/services/stats_calculator.dart';

void main() {
  group('DebtSimplifier.splitByPercentages', () {
    test('tam yuzde bolusturmeyi dogru hesaplar', () {
      expect(DebtSimplifier.splitByPercentages(200, [60, 40]), [120.0, 80.0]);
      expect(DebtSimplifier.splitByPercentages(100, [50, 25, 25]), [
        50.0,
        25.0,
        25.0,
      ]);
    });

    test('kurus yuvarlama artigini en yuksek paya ekler', () {
      final shares = DebtSimplifier.splitByPercentages(100, [
        33.34,
        33.33,
        33.33,
      ]);
      final totalKurus = shares.fold<int>(
        0,
        (sum, s) => sum + DebtSimplifier.toKurus(s),
      );
      expect(totalKurus, 10000);
    });

    test('yuzde toplami 100 degilse hata firlatir', () {
      expect(
        () => DebtSimplifier.splitByPercentages(100, [40, 40]),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => DebtSimplifier.splitByPercentages(100, [-10, 110]),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('StatsCalculator.calculateShared', () {
    test(
      'bu ay kendi toplam payini mahsuplasma ve eski aylar haric hesaplar',
      () {
        final now = DateTime(2026, 12, 24);
        final lastMonth = DateTime(2026, 11, 15);
        final ali = SharedGroupMember(
          id: 'm1',
          groupId: 'g1',
          userId: 'u1',
          displayName: 'Ali',
          joinedAt: now,
        );
        final ayse = SharedGroupMember(
          id: 'm2',
          groupId: 'g1',
          userId: 'u2',
          displayName: 'Ayşe',
          joinedAt: now,
        );

        final expenses = [
          SharedExpense(
            id: 'e1',
            groupId: 'g1',
            payerMemberId: ayse.id,
            title: 'Bu ay market',
            totalAmount: 300,
            category: 'Market',
            date: now,
            createdAt: now,
          ),
          SharedExpense(
            id: 'e2',
            groupId: 'g1',
            payerMemberId: ali.id,
            title: 'Geçen ay fatura',
            totalAmount: 200,
            category: 'Fatura',
            date: lastMonth,
            createdAt: lastMonth,
          ),
          SharedExpense(
            id: 'e3',
            groupId: 'g1',
            payerMemberId: ali.id,
            title: 'Borç Ödemesi',
            totalAmount: 150,
            category: ExpenseCategories.settlement,
            date: now,
            isSettlement: true,
            createdAt: now,
          ),
        ];

        final splits = [
          const SharedExpenseSplit(
            id: 's1',
            expenseId: 'e1',
            memberId: 'm1',
            shareAmount: 150,
          ),
          const SharedExpenseSplit(
            id: 's2',
            expenseId: 'e1',
            memberId: 'm2',
            shareAmount: 150,
          ),
          const SharedExpenseSplit(
            id: 's3',
            expenseId: 'e2',
            memberId: 'm1',
            shareAmount: 100,
          ),
          const SharedExpenseSplit(
            id: 's4',
            expenseId: 'e3',
            memberId: 'm2',
            shareAmount: 150,
          ),
        ];

        final stats = StatsCalculator.calculateShared(
          members: [ali, ayse],
          expenses: expenses,
          splits: splits,
          currentUserId: 'u1',
          now: now,
        );

        expect(stats.totalExpense, 500.0);
        expect(stats.expenseCount, 2);
        expect(stats.currentUserMonthlyShare, 150.0);
      },
    );
  });
}
