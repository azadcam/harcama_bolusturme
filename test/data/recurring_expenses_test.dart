import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/recurring_expense.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/recurring_expenses_screen.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Tekrarlayan harcamalar [F2]', () {
    test('eksik aylik ve haftalik donemler uretilir, ikinci cagri cift kayit olusturmaz', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', withExpense: false);

      await repo.createRecurringExpense(
        groupId: 'g1',
        payerMemberId: 'm1-g1',
        title: 'Ev Kirası',
        totalAmount: 1000,
        category: 'Fatura',
        frequency: RecurringFrequency.monthly,
        dayOfPeriod: 5,
        splitType: SplitType.equal,
        splitConfig: const [
          RecurringSplitConfigItem(memberId: 'm1-g1'),
          RecurringSplitConfigItem(memberId: 'm2-g1'),
        ],
        startDate: DateTime(2026, 10, 1),
      );
      await repo.createRecurringExpense(
        groupId: 'g1',
        payerMemberId: 'm2-g1',
        title: 'Haftalık Temizlik',
        totalAmount: 100,
        category: 'Diğer',
        frequency: RecurringFrequency.weekly,
        dayOfPeriod: 1, // Pazartesi
        splitType: SplitType.equal,
        splitConfig: const [
          RecurringSplitConfigItem(memberId: 'm1-g1'),
          RecurringSplitConfigItem(memberId: 'm2-g1'),
        ],
        startDate: DateTime(2026, 12, 1),
      );

      final asOf = DateTime(2026, 12, 26);
      final firstCount = await repo.generateDueRecurringExpenses(
        'g1',
        asOfDate: asOf,
      );
      // Kira: 2026-10, 2026-11, 2026-12 (3 dönem)
      // Temizlik: 7, 14, 21 Aralık Pazartesi (3 dönem)
      expect(firstCount, 6);

      // Aynı dönemler için ikinci çağrı 0 üretmelidir (idempotent)
      final secondCount = await repo.generateDueRecurringExpenses(
        'g1',
        asOfDate: asOf,
      );
      expect(secondCount, 0);

      final detail = await repo.getGroupDetail('g1');
      expect(detail.expenses, hasLength(6));

      // Sıfır toplam değişmezi korunur
      final summary = DebtSimplifier.simplify(
        members: detail.members,
        expenses: detail.expenses,
        splits: detail.splits,
      );
      expect(
        summary.netBalancesKurusByMemberId.values.fold<int>(0, (a, b) => a + b),
        0,
      );
    });

    test('sablon duzenleme veya duraklatma gecmis uretilmis harcamalari degistirmez', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', withExpense: false);

      await repo.createRecurringExpense(
        groupId: 'g1',
        payerMemberId: 'm1-g1',
        title: 'İnternet',
        totalAmount: 300,
        category: 'Fatura',
        frequency: RecurringFrequency.monthly,
        dayOfPeriod: 1,
        splitType: SplitType.equal,
        splitConfig: const [
          RecurringSplitConfigItem(memberId: 'm1-g1'),
          RecurringSplitConfigItem(memberId: 'm2-g1'),
        ],
        startDate: DateTime(2026, 11, 1),
      );

      await repo.generateDueRecurringExpenses(
        'g1',
        asOfDate: DateTime(2026, 11, 15),
      );
      final recId = repo.recurringExpenses.single.id;

      // Şablonu 450 TL olarak güncelle -> Kasım harcaması 300 TL kalmalı, Aralık 450 TL olmalı
      await repo.updateRecurringExpense(
        groupId: 'g1',
        recurringId: recId,
        payerMemberId: 'm1-g1',
        title: 'Fiber İnternet',
        totalAmount: 450,
        category: 'Fatura',
        frequency: RecurringFrequency.monthly,
        dayOfPeriod: 1,
        splitType: SplitType.equal,
        splitConfig: const [
          RecurringSplitConfigItem(memberId: 'm1-g1'),
          RecurringSplitConfigItem(memberId: 'm2-g1'),
        ],
        startDate: DateTime(2026, 11, 1),
      );

      await repo.generateDueRecurringExpenses(
        'g1',
        asOfDate: DateTime(2026, 12, 15),
      );
      final detail = await repo.getGroupDetail('g1');
      final nov = detail.expenses.firstWhere(
        (e) => e.recurringPeriod == '2026-11',
      );
      final dec = detail.expenses.firstWhere(
        (e) => e.recurringPeriod == '2026-12',
      );
      expect(nov.title, 'İnternet');
      expect(nov.totalAmount, 300.0);
      expect(dec.title, 'Fiber İnternet');
      expect(dec.totalAmount, 450.0);

      // Duraklatıldığında Ocak 2027 üretilmez
      await repo.setRecurringExpenseActive(
        groupId: 'g1',
        recurringId: recId,
        isActive: false,
      );
      final afterPause = await repo.generateDueRecurringExpenses(
        'g1',
        asOfDate: DateTime(2027, 1, 15),
      );
      expect(afterPause, 0);
    });

    test(
      'SupabaseOrtakRepository generateDueRecurringExpenses RPC cagirir',
      () async {
        final calls = <({String fn, Map<String, dynamic>? params})>[];
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          currentUserId: 'u1',
          rpcInvoker: (fn, {params}) async {
            calls.add((fn: fn, params: params));
            return 2;
          },
        );

        final count = await repo.generateDueRecurringExpenses('g1');
        expect(count, 2);
        expect(calls, hasLength(1));
        expect(calls.single.fn, 'generate_due_recurring_expenses');
        expect(calls.single.params, {'target_group_id': 'g1'});
      },
    );

    testWidgets(
      'RecurringExpensesScreen sablon ekler, duraklatir ve grup acilisinda uretim tetiklenir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', withExpense: false);
        final initial = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            home: RecurringExpensesScreen(
              group: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Tekrarlayan gider yok'), findsOneWidget);

        await tester.tap(find.text('Şablon Ekle'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Başlık (örn. Ev Kirası)'),
          'Ev Kirası',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Tutar (₺)'),
          '12000',
        );
        await tester.tap(find.text('Kaydet'));
        await tester.pumpAndSettle();

        expect(find.text('Ev Kirası'), findsOneWidget);
        expect(find.text('Aktif'), findsOneWidget);

        // Duraklat
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(find.text('Duraklatıldı'), findsOneWidget);

        // Yeniden aktifleştirip başlangıç tarihini geçmişe çek -> grup açılışı otomatik üretsin
        await repo.setRecurringExpenseActive(
          groupId: 'g1',
          recurringId: repo.recurringExpenses.single.id,
          isActive: true,
        );
        repo.recurringExpenses[0] = repo.recurringExpenses[0].copyWith(
          startDate: DateTime(2026, 12, 1),
        );
        repo.expenses.clear();
        repo.splits.clear();

        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('group-auto-recurring'),
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ev Kirası'), findsOneWidget);
      },
    );
  });
}
