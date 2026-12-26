import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/shared_add_expense_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Sifir toplam degismezi [D3]', () {
    test(
      'DebtSimplifier bakiyelerinin kurus toplami her senaryoda tam 0 olur',
      () {
        final now = DateTime(2026, 12, 26);
        final m1 = SharedGroupMember(
          id: 'm1',
          groupId: 'g1',
          userId: 'u1',
          displayName: 'Ali',
          joinedAt: now,
        );
        final m2 = SharedGroupMember(
          id: 'm2',
          groupId: 'g1',
          userId: 'u2',
          displayName: 'Ayşe',
          joinedAt: now,
        );
        final m3 = SharedGroupMember(
          id: 'm3',
          groupId: 'g1',
          userId: 'u3',
          displayName: 'Mehmet',
          joinedAt: now,
        );
        final members = [m1, m2, m3];

        final equalShares = DebtSimplifier.splitEqually(100, 3);
        final percentShares = DebtSimplifier.splitByPercentages(250, [
          33.34,
          33.33,
          33.33,
        ]);

        final expenses = [
          SharedExpense(
            id: 'e1',
            groupId: 'g1',
            payerMemberId: m1.id,
            title: 'Eşit 100/3',
            totalAmount: 100,
            category: 'Market',
            date: now,
            createdAt: now,
          ),
          SharedExpense(
            id: 'e2',
            groupId: 'g1',
            payerMemberId: m2.id,
            title: 'Yüzde 250',
            totalAmount: 250,
            category: 'Fatura',
            splitType: SplitType.percent,
            date: now,
            createdAt: now,
          ),
          SharedExpense(
            id: 'e3',
            groupId: 'g1',
            payerMemberId: m3.id,
            title: 'Özel 75,01',
            totalAmount: 75.01,
            category: 'Yemek',
            splitType: SplitType.custom,
            date: now,
            createdAt: now,
          ),
          SharedExpense(
            id: 'e4',
            groupId: 'g1',
            payerMemberId: m3.id,
            title: 'Borç Ödemesi',
            totalAmount: 20,
            category: ExpenseCategories.settlement,
            splitType: SplitType.custom,
            isSettlement: true,
            date: now,
            createdAt: now,
          ),
        ];

        final splits = [
          SharedExpenseSplit(
            id: 's1',
            expenseId: 'e1',
            memberId: m1.id,
            shareAmount: equalShares[0],
          ),
          SharedExpenseSplit(
            id: 's2',
            expenseId: 'e1',
            memberId: m2.id,
            shareAmount: equalShares[1],
          ),
          SharedExpenseSplit(
            id: 's3',
            expenseId: 'e1',
            memberId: m3.id,
            shareAmount: equalShares[2],
          ),
          SharedExpenseSplit(
            id: 's4',
            expenseId: 'e2',
            memberId: m1.id,
            shareAmount: percentShares[0],
          ),
          SharedExpenseSplit(
            id: 's5',
            expenseId: 'e2',
            memberId: m2.id,
            shareAmount: percentShares[1],
          ),
          SharedExpenseSplit(
            id: 's6',
            expenseId: 'e2',
            memberId: m3.id,
            shareAmount: percentShares[2],
          ),
          SharedExpenseSplit(
            id: 's7',
            expenseId: 'e3',
            memberId: m1.id,
            shareAmount: 25.01,
          ),
          SharedExpenseSplit(
            id: 's8',
            expenseId: 'e3',
            memberId: m2.id,
            shareAmount: 25.00,
          ),
          SharedExpenseSplit(
            id: 's9',
            expenseId: 'e3',
            memberId: m3.id,
            shareAmount: 25.00,
          ),
          SharedExpenseSplit(
            id: 's10',
            expenseId: 'e4',
            memberId: m1.id,
            shareAmount: 20.00,
          ),
        ];

        final summary = DebtSimplifier.simplify(
          members: members,
          expenses: expenses,
          splits: splits,
        );

        final totalNetKurus = summary.netBalancesKurusByMemberId.values
            .fold<int>(0, (sum, k) => sum + k);
        expect(totalNetKurus, 0);

        // Transferler uygulandığında her üyenin kuruş bakiyesi tam 0 olmalı
        final settled = Map<String, int>.from(
          summary.netBalancesKurusByMemberId,
        );
        for (final t in summary.transfers) {
          final amtKurus = DebtSimplifier.toKurus(t.amount);
          settled[t.fromMember.id] = settled[t.fromMember.id]! + amtKurus;
          settled[t.toMember.id] = settled[t.toMember.id]! - amtKurus;
        }
        expect(settled.values, everyElement(0));
      },
    );

    testWidgets(
      'Ozel tutar modunda 1 kurus fark varken Kaydet butonu pasiftir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', withExpense: false);
        final detail = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            home: SharedAddExpenseScreen(
              group: detail.group,
              members: detail.members,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Tutar (₺)'),
          '100',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Başlık'),
          'Kuruş Testi',
        );

        final listScrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('Özel Tutar'),
          200,
          scrollable: listScrollable,
        );
        await tester.tap(find.text('Özel Tutar'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.widgetWithText(TextFormField, 'Ayşe Demir tutarı (₺)'),
          200,
          scrollable: listScrollable,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Ali Yılmaz (Ben) tutarı (₺)'),
          '60',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Ayşe Demir tutarı (₺)'),
          '39,99',
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Kalan: 0,01 ₺'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Kaydet'),
          200,
          scrollable: listScrollable,
        );
        final disabledButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Kaydet'),
        );
        expect(disabledButton.onPressed, isNull);

        // Tam eşitle -> 60 + 40 = 100
        await tester.scrollUntilVisible(
          find.widgetWithText(TextFormField, 'Ayşe Demir tutarı (₺)'),
          -200,
          scrollable: listScrollable,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Ayşe Demir tutarı (₺)'),
          '40',
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Kalan: 0,00 ₺'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Kaydet'),
          200,
          scrollable: listScrollable,
        );
        final enabledButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Kaydet'),
        );
        expect(enabledButton.onPressed, isNotNull);
        await tester.tap(find.text('Kaydet'));
        await tester.pumpAndSettle();

        final saved = await repo.getGroupDetail('g1');
        expect(saved.expenses, hasLength(1));
        expect(saved.splits.map((s) => s.shareAmount), [60.0, 40.0]);
      },
    );
  });
}
