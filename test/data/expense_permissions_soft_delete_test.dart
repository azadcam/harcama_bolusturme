import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Harcama yetkileri ve soft delete [D4]', () {
    test('yetkisiz ucuncu uye harcamayi iptal edemez', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1'); // createdBy: u1, expense payer: u2
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(userId: 'u3', displayName: 'Mehmet Kaya'),
      );

      repo.switchCurrentUser('u3');
      await expectLater(
        repo.deleteExpense(groupId: 'g1', expenseId: 'e1-g1'),
        throwsA(isA<OrtakException>()),
      );
      expect(repo.expenses.single.isActive, isTrue);
    });

    test(
      'soft-delete edilen harcama bakiyeden duser ve kayit korunur',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // payer u2, 200 TL

        repo.switchCurrentUser('u2');
        await repo.deleteExpense(groupId: 'g1', expenseId: 'e1-g1');

        expect(repo.expenses.single.isDeleted, isTrue);
        expect(repo.expenses.single.deletedBy, 'u2');

        final detail = await repo.getGroupDetail('g1');
        expect(detail.expenses, isEmpty);

        final summary = DebtSimplifier.simplify(
          members: detail.members,
          expenses: repo.expenses,
          splits: repo.splits,
        );
        expect(summary.netBalancesKurusByMemberId.values, everyElement(0));
      },
    );

    test(
      'SupabaseOrtakRepository deleteExpense cancel_expense RPC cagirir',
      () async {
        final calls = <({String fn, Map<String, dynamic>? params})>[];
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          currentUserId: 'u2',
          rpcInvoker: (fn, {params}) async {
            calls.add((fn: fn, params: params));
            return null;
          },
        );

        await repo.deleteExpense(groupId: 'g1', expenseId: 'exp-123');
        expect(calls, hasLength(1));
        expect(calls.single.fn, 'cancel_expense');
        expect(calls.single.params, {'p_expense_id': 'exp-123'});
      },
    );

    testWidgets(
      'yetkisiz uyede sil/iptal aksiyonu gorunmez, yetkili uyede gorunur ve iptal calisir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // group creator: u1, expense: u2
        await repo.addGroupMember(
          groupId: 'g1',
          draft: const GroupMemberDraft(
            userId: 'u3',
            displayName: 'Mehmet Kaya',
          ),
        );
        final initial = await repo.getGroupDetail('g1');

        // 1. Yetkisiz üye (u3): Dismissible ve iptal butonu yok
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

        expect(find.byType(Dismissible), findsNothing);
        await tester.tap(find.text('Market Alışverişi'));
        await tester.pumpAndSettle();
        expect(find.text('Harcamayı İptal Et'), findsNothing);
        Navigator.of(tester.element(find.text('Kategori: Market'))).pop();
        await tester.pumpAndSettle();

        // 2. Yetkili üye (u2 - ödeyen/ekleyen): Dismissible ve iptal butonu var
        repo.switchCurrentUser('u2');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('authorized-detail'),
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(Dismissible), findsOneWidget);
        await tester.tap(find.text('Market Alışverişi'));
        await tester.pumpAndSettle();
        expect(find.text('Harcamayı İptal Et'), findsOneWidget);

        await tester.tap(find.text('Harcamayı İptal Et'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('İptal Et'));
        await tester.pumpAndSettle();

        expect(find.text('Henüz harcama yok'), findsOneWidget);
      },
    );
  });
}
