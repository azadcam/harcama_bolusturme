import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';

void main() {
  final sampleDate = DateTime(2026, 12, 26);
  final ali = SharedGroupMember(
    id: 'm1',
    groupId: 'g1',
    userId: 'u1',
    displayName: 'Ali',
    joinedAt: sampleDate,
  );
  final ayse = SharedGroupMember(
    id: 'm2',
    groupId: 'g1',
    userId: 'u2',
    displayName: 'Ayşe',
    joinedAt: sampleDate,
  );
  final mehmet = SharedGroupMember(
    id: 'm3',
    groupId: 'g1',
    userId: 'u3',
    displayName: 'Mehmet',
    joinedAt: sampleDate,
  );
  final zeynep = SharedGroupMember(
    id: 'm4',
    groupId: 'g1',
    userId: 'u4',
    displayName: 'Zeynep',
    joinedAt: sampleDate,
  );

  group('DebtSimplifier', () {
    test('3 kisilik esit harcamada dogru transferleri uretir', () {
      final expenses = [
        SharedExpense(
          id: 'e1',
          groupId: 'g1',
          payerMemberId: ali.id,
          title: 'Market',
          totalAmount: 300,
          category: 'Market',
          date: sampleDate,
          createdAt: sampleDate,
        ),
      ];
      final splits = [
        SharedExpenseSplit(
          id: 's1',
          expenseId: 'e1',
          memberId: ali.id,
          shareAmount: 100,
        ),
        SharedExpenseSplit(
          id: 's2',
          expenseId: 'e1',
          memberId: ayse.id,
          shareAmount: 100,
        ),
        SharedExpenseSplit(
          id: 's3',
          expenseId: 'e1',
          memberId: mehmet.id,
          shareAmount: 100,
        ),
      ];

      final summary = DebtSimplifier.simplify(
        members: [ali, ayse, mehmet],
        expenses: expenses,
        splits: splits,
      );

      expect(summary.netBalancesKurusByMemberId[ali.id], 20000);
      expect(summary.netBalancesKurusByMemberId[ayse.id], -10000);
      expect(summary.netBalancesKurusByMemberId[mehmet.id], -10000);
      expect(summary.transfers, [
        DebtTransfer(fromMember: ayse, toMember: ali, amount: 100.0),
        DebtTransfer(fromMember: mehmet, toMember: ali, amount: 100.0),
      ]);
    });

    test(
      '4 kisilik karmasik borc agini minimum transfer sayisina indirger',
      () {
        final members = [ali, ayse, mehmet, zeynep];
        final expenses = [
          SharedExpense(
            id: 'e1',
            groupId: 'g1',
            payerMemberId: ali.id,
            title: 'Otel',
            totalAmount: 400,
            category: 'Diğer',
            date: sampleDate,
            createdAt: sampleDate,
          ),
          SharedExpense(
            id: 'e2',
            groupId: 'g1',
            payerMemberId: ayse.id,
            title: 'Akşam Yemeği',
            totalAmount: 200,
            category: 'Yemek',
            date: sampleDate,
            createdAt: sampleDate,
          ),
          SharedExpense(
            id: 'e3',
            groupId: 'g1',
            payerMemberId: mehmet.id,
            title: 'Ulaşım',
            totalAmount: 120,
            category: 'Ulaşım',
            date: sampleDate,
            createdAt: sampleDate,
          ),
        ];
        final splits = [
          SharedExpenseSplit(
            id: 's1',
            expenseId: 'e1',
            memberId: ali.id,
            shareAmount: 100,
          ),
          SharedExpenseSplit(
            id: 's2',
            expenseId: 'e1',
            memberId: ayse.id,
            shareAmount: 100,
          ),
          SharedExpenseSplit(
            id: 's3',
            expenseId: 'e1',
            memberId: mehmet.id,
            shareAmount: 100,
          ),
          SharedExpenseSplit(
            id: 's4',
            expenseId: 'e1',
            memberId: zeynep.id,
            shareAmount: 100,
          ),
          SharedExpenseSplit(
            id: 's5',
            expenseId: 'e2',
            memberId: ali.id,
            shareAmount: 50,
          ),
          SharedExpenseSplit(
            id: 's6',
            expenseId: 'e2',
            memberId: ayse.id,
            shareAmount: 50,
          ),
          SharedExpenseSplit(
            id: 's7',
            expenseId: 'e2',
            memberId: mehmet.id,
            shareAmount: 50,
          ),
          SharedExpenseSplit(
            id: 's8',
            expenseId: 'e2',
            memberId: zeynep.id,
            shareAmount: 50,
          ),
          SharedExpenseSplit(
            id: 's9',
            expenseId: 'e3',
            memberId: ali.id,
            shareAmount: 30,
          ),
          SharedExpenseSplit(
            id: 's10',
            expenseId: 'e3',
            memberId: ayse.id,
            shareAmount: 30,
          ),
          SharedExpenseSplit(
            id: 's11',
            expenseId: 'e3',
            memberId: mehmet.id,
            shareAmount: 30,
          ),
          SharedExpenseSplit(
            id: 's12',
            expenseId: 'e3',
            memberId: zeynep.id,
            shareAmount: 30,
          ),
        ];

        final summary = DebtSimplifier.simplify(
          members: members,
          expenses: expenses,
          splits: splits,
        );

        expect(summary.netBalancesKurusByMemberId[ali.id], 22000);
        expect(summary.netBalancesKurusByMemberId[ayse.id], 2000);
        expect(summary.netBalancesKurusByMemberId[mehmet.id], -6000);
        expect(summary.netBalancesKurusByMemberId[zeynep.id], -18000);
        expect(summary.transfers.length, lessThanOrEqualTo(3));

        final adjusted = Map<String, int>.from(
          summary.netBalancesKurusByMemberId,
        );
        for (final t in summary.transfers) {
          final amtKurus = DebtSimplifier.toKurus(t.amount);
          adjusted[t.fromMember.id] = adjusted[t.fromMember.id]! + amtKurus;
          adjusted[t.toMember.id] = adjusted[t.toMember.id]! - amtKurus;
        }
        expect(adjusted.values, everyElement(0));
      },
    );

    test('dongusel borcu sifira indirger', () {
      final members = [ali, ayse, mehmet];
      final expenses = [
        SharedExpense(
          id: 'e1',
          groupId: 'g1',
          payerMemberId: ali.id,
          title: 'A->B',
          totalAmount: 100,
          category: 'Diğer',
          date: sampleDate,
          createdAt: sampleDate,
        ),
        SharedExpense(
          id: 'e2',
          groupId: 'g1',
          payerMemberId: ayse.id,
          title: 'B->C',
          totalAmount: 100,
          category: 'Diğer',
          date: sampleDate,
          createdAt: sampleDate,
        ),
        SharedExpense(
          id: 'e3',
          groupId: 'g1',
          payerMemberId: mehmet.id,
          title: 'C->A',
          totalAmount: 100,
          category: 'Diğer',
          date: sampleDate,
          createdAt: sampleDate,
        ),
      ];
      final splits = [
        SharedExpenseSplit(
          id: 's1',
          expenseId: 'e1',
          memberId: ayse.id,
          shareAmount: 100,
        ),
        SharedExpenseSplit(
          id: 's2',
          expenseId: 'e2',
          memberId: mehmet.id,
          shareAmount: 100,
        ),
        SharedExpenseSplit(
          id: 's3',
          expenseId: 'e3',
          memberId: ali.id,
          shareAmount: 100,
        ),
      ];

      final summary = DebtSimplifier.simplify(
        members: members,
        expenses: expenses,
        splits: splits,
      );

      expect(summary.netBalancesKurusByMemberId.values, everyElement(0));
      expect(summary.transfers, isEmpty);
    });

    test('100 TL / 3 kisi kurus yuvarlamasinda sonsuz donguye girmez', () {
      final shares = DebtSimplifier.splitEqually(100, 3);
      expect(shares, [33.34, 33.33, 33.33]);
      final sumKurus = shares.fold<int>(
        0,
        (sum, s) => sum + DebtSimplifier.toKurus(s),
      );
      expect(sumKurus, 10000);

      final expenses = [
        SharedExpense(
          id: 'e1',
          groupId: 'g1',
          payerMemberId: ali.id,
          title: 'Fatura',
          totalAmount: 100,
          category: 'Fatura',
          date: sampleDate,
          createdAt: sampleDate,
        ),
      ];

      final exactSummary = DebtSimplifier.simplify(
        members: [ali, ayse, mehmet],
        expenses: expenses,
        splits: [
          SharedExpenseSplit(
            id: 's1',
            expenseId: 'e1',
            memberId: ali.id,
            shareAmount: shares[0],
          ),
          SharedExpenseSplit(
            id: 's2',
            expenseId: 'e1',
            memberId: ayse.id,
            shareAmount: shares[1],
          ),
          SharedExpenseSplit(
            id: 's3',
            expenseId: 'e1',
            memberId: mehmet.id,
            shareAmount: shares[2],
          ),
        ],
      );
      expect(exactSummary.netBalancesKurusByMemberId[ali.id], 6666);
      expect(exactSummary.netBalancesKurusByMemberId[ayse.id], -3333);
      expect(exactSummary.netBalancesKurusByMemberId[mehmet.id], -3333);
      expect(exactSummary.transfers, hasLength(2));
    });

    test('kismi ve tam mahsuplasma bakiyeyi dogru gunceller', () {
      final baseExpense = SharedExpense(
        id: 'e1',
        groupId: 'g1',
        payerMemberId: ali.id,
        title: 'Market',
        totalAmount: 200,
        category: 'Market',
        date: sampleDate,
        createdAt: sampleDate,
      );
      final baseSplits = [
        SharedExpenseSplit(
          id: 's1',
          expenseId: 'e1',
          memberId: ali.id,
          shareAmount: 100,
        ),
        SharedExpenseSplit(
          id: 's2',
          expenseId: 'e1',
          memberId: ayse.id,
          shareAmount: 100,
        ),
      ];

      final partialSummary = DebtSimplifier.simplify(
        members: [ali, ayse],
        expenses: [
          baseExpense,
          SharedExpense(
            id: 'e2',
            groupId: 'g1',
            payerMemberId: ayse.id,
            title: 'Borç Ödemesi',
            totalAmount: 40,
            category: ExpenseCategories.settlement,
            date: sampleDate,
            isSettlement: true,
            createdAt: sampleDate,
          ),
        ],
        splits: [
          ...baseSplits,
          SharedExpenseSplit(
            id: 's3',
            expenseId: 'e2',
            memberId: ali.id,
            shareAmount: 40,
          ),
        ],
      );
      expect(partialSummary.netBalancesKurusByMemberId[ali.id], 6000);
      expect(partialSummary.netBalancesKurusByMemberId[ayse.id], -6000);
      expect(partialSummary.transfers, [
        DebtTransfer(fromMember: ayse, toMember: ali, amount: 60.0),
      ]);

      final fullSummary = DebtSimplifier.simplify(
        members: [ali, ayse],
        expenses: [
          baseExpense,
          SharedExpense(
            id: 'e2',
            groupId: 'g1',
            payerMemberId: ayse.id,
            title: 'Borç Ödemesi',
            totalAmount: 40,
            category: ExpenseCategories.settlement,
            date: sampleDate,
            isSettlement: true,
            createdAt: sampleDate,
          ),
          SharedExpense(
            id: 'e3',
            groupId: 'g1',
            payerMemberId: ayse.id,
            title: 'Borç Ödemesi',
            totalAmount: 60,
            category: ExpenseCategories.settlement,
            date: sampleDate,
            isSettlement: true,
            createdAt: sampleDate,
          ),
        ],
        splits: [
          ...baseSplits,
          SharedExpenseSplit(
            id: 's3',
            expenseId: 'e2',
            memberId: ali.id,
            shareAmount: 40,
          ),
          SharedExpenseSplit(
            id: 's4',
            expenseId: 'e3',
            memberId: ali.id,
            shareAmount: 60,
          ),
        ],
      );
      expect(fullSummary.netBalancesKurusByMemberId[ali.id], 0);
      expect(fullSummary.netBalancesKurusByMemberId[ayse.id], 0);
      expect(fullSummary.transfers, isEmpty);
    });

    test('bos harcama ve tek uye durumlarini sorunsuz yonetir', () {
      final emptySummary = DebtSimplifier.simplify(
        members: [ali, ayse],
        expenses: const [],
        splits: const [],
      );
      expect(emptySummary.netBalancesKurusByMemberId[ali.id], 0);
      expect(emptySummary.netBalancesKurusByMemberId[ayse.id], 0);
      expect(emptySummary.transfers, isEmpty);

      final singleSummary = DebtSimplifier.simplify(
        members: [ali],
        expenses: [
          SharedExpense(
            id: 'e1',
            groupId: 'g1',
            payerMemberId: ali.id,
            title: 'Kişisel',
            totalAmount: 50,
            category: 'Diğer',
            date: sampleDate,
            createdAt: sampleDate,
          ),
        ],
        splits: [
          SharedExpenseSplit(
            id: 's1',
            expenseId: 'e1',
            memberId: ali.id,
            shareAmount: 50,
          ),
        ],
      );
      expect(singleSummary.netBalancesKurusByMemberId[ali.id], 0);
      expect(singleSummary.transfers, isEmpty);
    });
  });
}
