import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Harcama duzenleme ve degisiklik gecmisi [F5]', () {
    test('yetkisiz ucuncu uye harcamayi duzenleyemez', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1'); // creator: u1, payer: u2
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(userId: 'u3', displayName: 'Mehmet Kaya'),
      );

      repo.switchCurrentUser('u3');
      await expectLater(
        repo.updateExpenseWithSplits(
          groupId: 'g1',
          expenseId: 'e1-g1',
          payerMemberId: 'm2-g1',
          title: 'Yetkisiz',
          totalAmount: 100,
          category: 'Market',
          splitType: SplitType.equal,
          date: DateTime(2026, 12, 26),
          splits: const [
            ExpenseSplitDraft(memberId: 'm1-g1', shareAmount: 50),
            ExpenseSplitDraft(memberId: 'm2-g1', shareAmount: 50),
          ],
        ),
        throwsA(isA<OrtakException>()),
      );
      expect(repo.expenseHistory, isEmpty);
    });

    test('duzenleme gecmis satirlari olusturur ve bakiyeleri guncel tutarla hesaplar', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1'); // payer u2, 200 TL (100/100)

      repo.switchCurrentUser('u2');
      await repo.updateExpenseWithSplits(
        groupId: 'g1',
        expenseId: 'e1-g1',
        payerMemberId: 'm2-g1',
        title: 'Haftalık Market',
        totalAmount: 300,
        category: 'Yemek',
        splitType: SplitType.equal,
        date: DateTime(2026, 12, 26),
        splits: const [
          ExpenseSplitDraft(memberId: 'm1-g1', shareAmount: 150),
          ExpenseSplitDraft(memberId: 'm2-g1', shareAmount: 150),
        ],
      );

      final detail = await repo.getGroupDetail('g1');
      expect(detail.expenses.single.isEdited, isTrue);
      expect(detail.expenses.single.title, 'Haftalık Market');

      final history = detail.historyForExpense('e1-g1');
      expect(
        history.map((h) => h.fieldName),
        containsAll(['title', 'total_amount', 'category']),
      );

      final summary = DebtSimplifier.simplify(
        members: detail.members,
        expenses: detail.expenses,
        splits: detail.splits,
      );
      expect(summary.netBalancesKurusByMemberId['m2-g1'], 15000);
      expect(summary.netBalancesKurusByMemberId['m1-g1'], -15000);
      expect(
        summary.netBalancesKurusByMemberId.values.fold<int>(0, (a, b) => a + b),
        0,
      );
    });

    test('SupabaseOrtakRepository updateExpenseWithSplits RPC cagirir ve uyumsuz payi reddeder', () async {
      final calls = <({String fn, Map<String, dynamic>? params})>[];
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u2',
        rpcInvoker: (fn, {params}) async {
          calls.add((fn: fn, params: params));
          return null;
        },
      );

      await expectLater(
        repo.updateExpenseWithSplits(
          groupId: 'g1',
          expenseId: 'e1',
          payerMemberId: 'm2',
          title: 'Bozuk',
          totalAmount: 100,
          category: 'Market',
          splitType: SplitType.custom,
          date: DateTime(2026, 12, 26),
          splits: const [
            ExpenseSplitDraft(memberId: 'm1', shareAmount: 50),
            ExpenseSplitDraft(memberId: 'm2', shareAmount: 49.99),
          ],
        ),
        throwsA(isA<OrtakException>()),
      );
      expect(calls, isEmpty);

      await repo.updateExpenseWithSplits(
        groupId: 'g1',
        expenseId: 'e1',
        payerMemberId: 'm2',
        title: 'Düzgün',
        totalAmount: 100,
        category: 'Market',
        splitType: SplitType.equal,
        date: DateTime(2026, 12, 26),
        splits: const [
          ExpenseSplitDraft(memberId: 'm1', shareAmount: 50),
          ExpenseSplitDraft(memberId: 'm2', shareAmount: 50),
        ],
      );
      expect(calls, hasLength(1));
      expect(calls.single.fn, 'update_expense_with_splits');
      expect(calls.single.params?['p_expense_id'], 'e1');
    });

    testWidgets(
      'yetkisiz uyede duzenle butonu gorunmez; yetkili duzenleyince Duzenlendi ve gecmis gorunur',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1');
        await repo.addGroupMember(
          groupId: 'g1',
          draft: const GroupMemberDraft(
            userId: 'u3',
            displayName: 'Mehmet Kaya',
          ),
        );
        final initial = await repo.getGroupDetail('g1');

        // Yetkisiz üye (u3): Düzenle butonu yok
        repo.switchCurrentUser('u3');
        await tester.pumpWidget(
          MaterialApp(
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Market Alışverişi'));
        await tester.pumpAndSettle();
        expect(find.text('Harcamayı Düzenle'), findsNothing);
        Navigator.of(tester.element(find.text('Kategori: Market'))).pop();
        await tester.pumpAndSettle();

        // Yetkili üye (u2): düzenle -> Düzenlendi ve Değişiklik Geçmişi görünür
        repo.switchCurrentUser('u2');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('edit-authorized'),
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Market Alışverişi'));
        await tester.pumpAndSettle();
        expect(find.text('Harcamayı Düzenle'), findsOneWidget);

        await tester.tap(find.text('Harcamayı Düzenle'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Başlık'),
          'Süpermarket',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Tutar (₺)'),
          '300,00',
        );
        final expenseListView = find
            .descendant(of: find.byType(Form), matching: find.byType(ListView))
            .first;
        // Dikey ListView'i sonuna kadar kaydır (Güncelle butonu en altta).
        await tester.fling(expenseListView, const Offset(0, -600), 1000);
        await tester.pumpAndSettle();
        final updateText = find.text('Güncelle');
        expect(updateText, findsOneWidget);
        await tester.tap(updateText);
        await tester.pumpAndSettle();

        expect(find.text('Süpermarket'), findsOneWidget);
        expect(find.text('Düzenlendi'), findsOneWidget);

        await tester.tap(find.text('Süpermarket'));
        await tester.pumpAndSettle();
        expect(find.text('Değişiklik Geçmişi'), findsOneWidget);
        expect(
          find.textContaining('Market Alışverişi → Süpermarket'),
          findsOneWidget,
        );
        expect(find.textContaining('200,00 ₺ → 300,00 ₺'), findsOneWidget);
      },
    );
  });
}
