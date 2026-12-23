import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/expense_split.dart';
import 'package:harcama_bolusturme/models/member.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';

void main() {
  const ali = Member(id: 1, groupId: 1, name: 'Ali');
  const ayse = Member(id: 2, groupId: 1, name: 'Ayşe');
  const mehmet = Member(id: 3, groupId: 1, name: 'Mehmet');
  const zeynep = Member(id: 4, groupId: 1, name: 'Zeynep');
  final sampleDate = DateTime(2026, 12, 23);

  group('DebtSimplifier', () {
    test('3 kisilik esit harcamada dogru transferleri uretir', () {
      final expenses = [
        Expense(
          id: 1,
          groupId: 1,
          payerId: ali.id!,
          title: 'Market',
          totalAmount: 300,
          category: 'Market',
          date: sampleDate,
        ),
      ];
      final splits = [
        ExpenseSplit(id: 1, expenseId: 1, memberId: ali.id!, shareAmount: 100),
        ExpenseSplit(id: 2, expenseId: 1, memberId: ayse.id!, shareAmount: 100),
        ExpenseSplit(
          id: 3,
          expenseId: 1,
          memberId: mehmet.id!,
          shareAmount: 100,
        ),
      ];

      final summary = DebtSimplifier.simplify(
        members: [ali, ayse, mehmet],
        expenses: expenses,
        splits: splits,
      );

      expect(summary.netBalances[ali], 200.0);
      expect(summary.netBalances[ayse], -100.0);
      expect(summary.netBalances[mehmet], -100.0);
      expect(summary.transfers, [
        const DebtTransfer(fromMember: ayse, toMember: ali, amount: 100.0),
        const DebtTransfer(fromMember: mehmet, toMember: ali, amount: 100.0),
      ]);
    });

    test(
      '4 kisilik karmasik borc agini minimum transfer sayisina indirger',
      () {
        final members = [ali, ayse, mehmet, zeynep];
        final expenses = [
          Expense(
            id: 1,
            groupId: 1,
            payerId: ali.id!,
            title: 'Otel',
            totalAmount: 400,
            category: 'Diğer',
            date: sampleDate,
          ),
          Expense(
            id: 2,
            groupId: 1,
            payerId: ayse.id!,
            title: 'Akşam Yemeği',
            totalAmount: 200,
            category: 'Yemek',
            date: sampleDate,
          ),
          Expense(
            id: 3,
            groupId: 1,
            payerId: mehmet.id!,
            title: 'Ulaşım',
            totalAmount: 120,
            category: 'Ulaşım',
            date: sampleDate,
          ),
        ];
        final splits = [
          // Otel: herkes 100
          ExpenseSplit(expenseId: 1, memberId: ali.id!, shareAmount: 100),
          ExpenseSplit(expenseId: 1, memberId: ayse.id!, shareAmount: 100),
          ExpenseSplit(expenseId: 1, memberId: mehmet.id!, shareAmount: 100),
          ExpenseSplit(expenseId: 1, memberId: zeynep.id!, shareAmount: 100),
          // Yemek: herkes 50
          ExpenseSplit(expenseId: 2, memberId: ali.id!, shareAmount: 50),
          ExpenseSplit(expenseId: 2, memberId: ayse.id!, shareAmount: 50),
          ExpenseSplit(expenseId: 2, memberId: mehmet.id!, shareAmount: 50),
          ExpenseSplit(expenseId: 2, memberId: zeynep.id!, shareAmount: 50),
          // Ulaşım: herkes 30
          ExpenseSplit(expenseId: 3, memberId: ali.id!, shareAmount: 30),
          ExpenseSplit(expenseId: 3, memberId: ayse.id!, shareAmount: 30),
          ExpenseSplit(expenseId: 3, memberId: mehmet.id!, shareAmount: 30),
          ExpenseSplit(expenseId: 3, memberId: zeynep.id!, shareAmount: 30),
        ];

        final summary = DebtSimplifier.simplify(
          members: members,
          expenses: expenses,
          splits: splits,
        );

        // Kişi başı toplam pay: 180
        expect(summary.netBalances[ali], 220.0);
        expect(summary.netBalances[ayse], 20.0);
        expect(summary.netBalances[mehmet], -60.0);
        expect(summary.netBalances[zeynep], -180.0);

        // En fazla N-1 = 3 transfer
        expect(summary.transfers.length, lessThanOrEqualTo(3));

        // Transferler uygulandığında tüm bakiyeler sıfırlanmalı
        final adjusted = Map<int, double>.from(summary.netBalancesByMemberId);
        for (final t in summary.transfers) {
          adjusted[t.fromMember.id!] = adjusted[t.fromMember.id!]! + t.amount;
          adjusted[t.toMember.id!] = adjusted[t.toMember.id!]! - t.amount;
        }
        for (final balance in adjusted.values) {
          expect(balance.abs(), lessThan(0.001));
        }
      },
    );

    test('dongusel borcu sifira indirger', () {
      final members = [ali, ayse, mehmet];
      final expenses = [
        Expense(
          id: 1,
          groupId: 1,
          payerId: ali.id!,
          title: 'A->B',
          totalAmount: 100,
          category: 'Diğer',
          date: sampleDate,
        ),
        Expense(
          id: 2,
          groupId: 1,
          payerId: ayse.id!,
          title: 'B->C',
          totalAmount: 100,
          category: 'Diğer',
          date: sampleDate,
        ),
        Expense(
          id: 3,
          groupId: 1,
          payerId: mehmet.id!,
          title: 'C->A',
          totalAmount: 100,
          category: 'Diğer',
          date: sampleDate,
        ),
      ];
      final splits = [
        ExpenseSplit(expenseId: 1, memberId: ayse.id!, shareAmount: 100),
        ExpenseSplit(expenseId: 2, memberId: mehmet.id!, shareAmount: 100),
        ExpenseSplit(expenseId: 3, memberId: ali.id!, shareAmount: 100),
      ];

      final summary = DebtSimplifier.simplify(
        members: members,
        expenses: expenses,
        splits: splits,
      );

      expect(summary.netBalances.values, everyElement(0.0));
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
        Expense(
          id: 1,
          groupId: 1,
          payerId: ali.id!,
          title: 'Fatura',
          totalAmount: 100,
          category: 'Fatura',
          date: sampleDate,
        ),
      ];

      // Tam dağıtım ile kontrol
      final exactSummary = DebtSimplifier.simplify(
        members: [ali, ayse, mehmet],
        expenses: expenses,
        splits: [
          ExpenseSplit(expenseId: 1, memberId: ali.id!, shareAmount: shares[0]),
          ExpenseSplit(
            expenseId: 1,
            memberId: ayse.id!,
            shareAmount: shares[1],
          ),
          ExpenseSplit(
            expenseId: 1,
            memberId: mehmet.id!,
            shareAmount: shares[2],
          ),
        ],
      );
      expect(exactSummary.netBalances[ali], 66.66);
      expect(exactSummary.netBalances[ayse], -33.33);
      expect(exactSummary.netBalances[mehmet], -33.33);
      expect(exactSummary.transfers, hasLength(2));

      // Dışarıdan 1 kuruş eksik gelen (33.33 x 3 = 99.99) paylarda da temiz sonlanır
      final truncatedSummary = DebtSimplifier.simplify(
        members: [ali, ayse, mehmet],
        expenses: expenses,
        splits: [
          ExpenseSplit(expenseId: 1, memberId: ali.id!, shareAmount: 33.33),
          ExpenseSplit(expenseId: 1, memberId: ayse.id!, shareAmount: 33.33),
          ExpenseSplit(expenseId: 1, memberId: mehmet.id!, shareAmount: 33.33),
        ],
      );
      expect(truncatedSummary.transfers, [
        const DebtTransfer(fromMember: ayse, toMember: ali, amount: 33.33),
        const DebtTransfer(fromMember: mehmet, toMember: ali, amount: 33.33),
      ]);
    });

    test('kismi ve tam mahsuplasma bakiyeyi dogru gunceller', () {
      final baseExpense = Expense(
        id: 1,
        groupId: 1,
        payerId: ali.id!,
        title: 'Market',
        totalAmount: 200,
        category: 'Market',
        date: sampleDate,
      );
      final baseSplits = [
        ExpenseSplit(expenseId: 1, memberId: ali.id!, shareAmount: 100),
        ExpenseSplit(expenseId: 1, memberId: ayse.id!, shareAmount: 100),
      ];

      // Kısmi mahsuplaşma: Ayşe -> Ali 40 TL ödedi
      final partialSummary = DebtSimplifier.simplify(
        members: [ali, ayse],
        expenses: [
          baseExpense,
          Expense(
            id: 2,
            groupId: 1,
            payerId: ayse.id!,
            title: 'Borç Ödemesi',
            totalAmount: 40,
            category: ExpenseCategories.settlement,
            date: sampleDate,
            isSettlement: true,
          ),
        ],
        splits: [
          ...baseSplits,
          ExpenseSplit(expenseId: 2, memberId: ali.id!, shareAmount: 40),
        ],
      );
      expect(partialSummary.netBalances[ali], 60.0);
      expect(partialSummary.netBalances[ayse], -60.0);
      expect(partialSummary.transfers, [
        const DebtTransfer(fromMember: ayse, toMember: ali, amount: 60.0),
      ]);

      // Kalan 60 TL ödendiğinde borç sıfırlanır
      final fullSummary = DebtSimplifier.simplify(
        members: [ali, ayse],
        expenses: [
          baseExpense,
          Expense(
            id: 2,
            groupId: 1,
            payerId: ayse.id!,
            title: 'Borç Ödemesi',
            totalAmount: 40,
            category: ExpenseCategories.settlement,
            date: sampleDate,
            isSettlement: true,
          ),
          Expense(
            id: 3,
            groupId: 1,
            payerId: ayse.id!,
            title: 'Borç Ödemesi',
            totalAmount: 60,
            category: ExpenseCategories.settlement,
            date: sampleDate,
            isSettlement: true,
          ),
        ],
        splits: [
          ...baseSplits,
          ExpenseSplit(expenseId: 2, memberId: ali.id!, shareAmount: 40),
          ExpenseSplit(expenseId: 3, memberId: ali.id!, shareAmount: 60),
        ],
      );
      expect(fullSummary.netBalances[ali], 0.0);
      expect(fullSummary.netBalances[ayse], 0.0);
      expect(fullSummary.transfers, isEmpty);
    });

    test('bos harcama ve tek uye durumlarini sorunsuz yonetir', () {
      final emptySummary = DebtSimplifier.simplify(
        members: [ali, ayse],
        expenses: const [],
        splits: const [],
      );
      expect(emptySummary.netBalances[ali], 0.0);
      expect(emptySummary.netBalances[ayse], 0.0);
      expect(emptySummary.transfers, isEmpty);

      final singleSummary = DebtSimplifier.simplify(
        members: [ali],
        expenses: [
          Expense(
            id: 1,
            groupId: 1,
            payerId: ali.id!,
            title: 'Kişisel',
            totalAmount: 50,
            category: 'Diğer',
            date: sampleDate,
          ),
        ],
        splits: [
          ExpenseSplit(expenseId: 1, memberId: ali.id!, shareAmount: 50),
        ],
      );
      expect(singleSummary.netBalances[ali], 0.0);
      expect(singleSummary.transfers, isEmpty);
    });
  });
}
