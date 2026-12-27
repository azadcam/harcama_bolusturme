import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Kaydedilen odemeyi geri alma [F19]', () {
    test(
      'kismi ve tam odeme iptali bakiyeyi kurusuna kadar eski haline dondurur',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // Ali (u1) -> Ayşe (u2): 100 TL
        await repo.addGroupMember(
          groupId: 'g1',
          draft: const GroupMemberDraft(
            displayName: 'Can Misafir',
            isGuest: true,
          ),
        );
        final guest = repo.members.firstWhere((m) => m.isGuest);
        final ayse = repo.members.firstWhere((m) => m.userId == 'u2');

        repo.switchCurrentUser('u2');
        await repo.addExpenseWithSplits(
          groupId: 'g1',
          payerMemberId: ayse.id,
          title: 'Sinema',
          totalAmount: 150,
          category: 'Diğer',
          splitType: SplitType.equal,
          date: DateTime(2026, 12, 2),
          splits: [
            ExpenseSplitDraft(memberId: ayse.id, shareAmount: 75),
            ExpenseSplitDraft(memberId: guest.id, shareAmount: 75),
          ],
        );

        final settlementId = await repo.recordGuestSettlement(
          groupId: 'g1',
          fromMemberId: guest.id,
          toMemberId: ayse.id,
          amount: 42.35,
        );

        var detail = await repo.getGroupDetail('g1');
        var summary = DebtSimplifier.simplify(
          members: detail.members,
          expenses: detail.expenses,
          splits: detail.splits,
        );
        expect(summary.netBalancesKurusByMemberId[guest.id], -3265);
        expect(summary.netBalancesKurusByMemberId[ayse.id], 13265);

        await repo.cancelSettlement(groupId: 'g1', expenseId: settlementId);

        final cancelled = repo.expenses.firstWhere((e) => e.id == settlementId);
        expect(cancelled.isDeleted, isTrue);
        expect(cancelled.deletedBy, 'u2');

        detail = await repo.getGroupDetail('g1');
        summary = DebtSimplifier.simplify(
          members: detail.members,
          expenses: detail.expenses,
          splits: detail.splits,
        );
        expect(summary.netBalancesKurusByMemberId[guest.id], -7500);
        expect(summary.netBalancesKurusByMemberId[ayse.id], 17500);
        expect(
          repo.activityLogs.any((l) => l.actionType == 'settlement_cancelled'),
          isTrue,
        );
      },
    );

    test(
      'yetkisiz kullanici ve normal harcama iptal talebi reddedilir',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // Ali (u1) -> Ayşe (u2): 100 TL
        await repo.addGroupMember(
          groupId: 'g1',
          draft: const GroupMemberDraft(
            userId: 'u3',
            displayName: 'Mehmet Kaya',
          ),
        );

        // Ali ödeme bildirir, Ayşe onaylar
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 60,
        );
        final reqId = repo.settlementRequests.single.id;
        repo.switchCurrentUser('u2');
        await repo.approveSettlementRequest(reqId);
        final settlementId = repo.expenses.firstWhere((e) => e.isSettlement).id;

        // Borçlu (u1) iptal edemez
        repo.switchCurrentUser('u1');
        await expectLater(
          repo.cancelSettlement(groupId: 'g1', expenseId: settlementId),
          throwsA(isA<OrtakException>()),
        );

        // 3. üye (u3) iptal edemez
        repo.switchCurrentUser('u3');
        await expectLater(
          repo.cancelSettlement(groupId: 'g1', expenseId: settlementId),
          throwsA(isA<OrtakException>()),
        );

        // Normal harcamada cancelSettlement reddedilir
        repo.switchCurrentUser('u2');
        await expectLater(
          repo.cancelSettlement(groupId: 'g1', expenseId: 'e1-g1'),
          throwsA(isA<OrtakException>()),
        );

        expect(
          repo.expenses.firstWhere((e) => e.id == settlementId).isActive,
          isTrue,
        );
      },
    );

    test('SupabaseOrtakRepository cancelSettlement RPC cagirir', () async {
      final calls = <({String fn, Map<String, dynamic>? params})>[];
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u2',
        rpcInvoker: (fn, {params}) async {
          calls.add((fn: fn, params: params));
          return null;
        },
      );

      await repo.cancelSettlement(groupId: 'g1', expenseId: 'set-99');
      expect(calls, hasLength(1));
      expect(calls.single.fn, 'cancel_recorded_settlement');
      expect(calls.single.params, {'p_expense_id': 'set-99'});
    });

    testWidgets(
      'Odemeyi iptal et yalnizca yetkili alacakliya gorunur ve onay sonrasi bakiyeyi geri alir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // Ali (u1) -> Ayşe (u2): 100 TL
        await repo.addGroupMember(
          groupId: 'g1',
          draft: const GroupMemberDraft(
            userId: 'u3',
            displayName: 'Mehmet Kaya',
          ),
        );
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 100,
        );
        final reqId = repo.settlementRequests.single.id;
        repo.switchCurrentUser('u2');
        await repo.approveSettlementRequest(reqId);
        final initial = await repo.getGroupDetail('g1');

        // 1. Borçlu (u1) -> buton görünmez
        repo.switchCurrentUser('u1');
        await tester.pumpWidget(
          MaterialApp(
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hesaplaşma'));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.cancelSettlement), findsNothing);

        // 2. 3. üye (u3) -> buton görünmez
        repo.switchCurrentUser('u3');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('third-member-view'),
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hesaplaşma'));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.cancelSettlement), findsNothing);

        // 3. Alacaklı (u2) -> buton görünür ve onay sonrası 100 TL borç geri döner
        repo.switchCurrentUser('u2');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('creditor-cancel-view'),
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hesaplaşma'));
        await tester.pumpAndSettle();

        final cancelBtn = find.widgetWithText(
          OutlinedButton,
          AppStrings.cancelSettlement,
        );
        expect(cancelBtn, findsOneWidget);
        expect(tester.getSize(cancelBtn).height, greaterThanOrEqualTo(48));

        await tester.ensureVisible(cancelBtn);
        await tester.pumpAndSettle();
        await tester.tap(cancelBtn);
        await tester.pumpAndSettle();

        await tester.tap(
          find.widgetWithText(FilledButton, AppStrings.cancelSettlement),
        );
        await tester.pumpAndSettle();

        final after = await repo.getGroupDetail('g1');
        final summary = DebtSimplifier.simplify(
          members: after.members,
          expenses: after.expenses,
          splits: after.splits,
        );
        expect(summary.netBalancesKurusByMemberId['m1-g1'], -10000);
        expect(summary.netBalancesKurusByMemberId['m2-g1'], 10000);
        expect(find.text(AppStrings.cancelSettlement), findsNothing);
      },
    );
  });
}
