import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Misafir uyeyi gercek kullaniciya baglama [F1]', () {
    test('ayni misafire ikinci talep reddedilir, onay yalnizca kurucuda ve bakiyeler degismez', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', withExpense: false);

      // Misafir üye ekle ve ona ait harcama oluştur
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(
          displayName: 'Misafir Mehmet',
          isGuest: true,
        ),
      );
      final guestId = repo.members.firstWhere((m) => m.isGuest).id;
      await repo.addExpenseWithSplits(
        groupId: 'g1',
        payerMemberId: 'm1-g1',
        title: 'Taksi',
        totalAmount: 150,
        category: 'Ulaşım',
        splitType: SplitType.equal,
        date: DateTime(2026, 12, 26),
        splits: [
          const ExpenseSplitDraft(memberId: 'm1-g1', shareAmount: 50),
          const ExpenseSplitDraft(memberId: 'm2-g1', shareAmount: 50),
          ExpenseSplitDraft(memberId: guestId, shareAmount: 50),
        ],
      );

      final beforeDetail = await repo.getGroupDetail('g1');
      final beforeSummary = DebtSimplifier.simplify(
        members: beforeDetail.members,
        expenses: beforeDetail.expenses,
        splits: beforeDetail.splits,
      );

      // Mehmet (u3) gruba boş olarak katılır ve "Bu Benim" talebi açar
      repo.switchCurrentUser('u3');
      await repo.joinGroupByInviteCode('EV2026');
      await repo.requestGuestClaim(groupId: 'g1', guestMemberId: guestId);

      // Aynı misafire ikinci pending talep reddedilir
      await expectLater(
        repo.requestGuestClaim(groupId: 'g1', guestMemberId: guestId),
        throwsA(isA<OrtakException>()),
      );

      final claimId = repo.guestClaimRequests.single.id;

      // Kurucu olmayan (u2 ve u3) onaylayamaz / reddedemez
      await expectLater(
        repo.approveGuestClaim(claimId),
        throwsA(isA<OrtakException>()),
      );
      repo.switchCurrentUser('u2');
      await expectLater(
        repo.rejectGuestClaim(claimId),
        throwsA(isA<OrtakException>()),
      );

      // Kurucu (u1) onaylar -> boş geçici üye temizlenir, misafir u3'e bağlanır
      repo.switchCurrentUser('u1');
      await repo.approveGuestClaim(claimId);

      final afterDetail = await repo.getGroupDetail('g1');
      final linked = afterDetail.members.firstWhere((m) => m.id == guestId);
      expect(linked.isGuest, isFalse);
      expect(linked.userId, 'u3');
      expect(afterDetail.members.where((m) => m.userId == 'u3'), hasLength(1));

      // Tüm bakiyeler kuruşuna kadar birebir korunur
      final afterSummary = DebtSimplifier.simplify(
        members: afterDetail.members,
        expenses: afterDetail.expenses,
        splits: afterDetail.splits,
      );
      expect(
        afterSummary.netBalancesKurusByMemberId,
        beforeSummary.netBalancesKurusByMemberId,
      );
    });

    test('SupabaseOrtakRepository misafir eslesme RPC cagirir', () async {
      final calls = <({String fn, Map<String, dynamic>? params})>[];
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u3',
        rpcInvoker: (fn, {params}) async {
          calls.add((fn: fn, params: params));
          return 'c1';
        },
      );

      await repo.requestGuestClaim(groupId: 'g1', guestMemberId: 'gm1');
      await repo.approveGuestClaim('c1');
      await repo.rejectGuestClaim('c2');

      expect(calls.map((c) => c.fn).toList(), [
        'request_guest_claim',
        'approve_guest_claim',
        'reject_guest_claim',
      ]);
      expect(calls[0].params, {
        'target_group_id': 'g1',
        'target_guest_member_id': 'gm1',
      });
      expect(calls[1].params, {'claim_id': 'c1'});
      expect(calls[2].params, {'claim_id': 'c2'});
    });

    testWidgets('uye Bu Benim talebi acar, kurucu onay kartindan onaylar', (
      tester,
    ) async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', withExpense: false);
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(
          displayName: 'Misafir Mehmet',
          isGuest: true,
        ),
      );
      repo.switchCurrentUser('u3');
      await repo.joinGroupByInviteCode('EV2026');
      final initial = await repo.getGroupDetail('g1');

      // u3 üyeler panelinden "Bu Benim" butonuna tıklar
      await tester.pumpWidget(
        MaterialApp(
          home: SharedGroupDetailScreen(
            initialGroup: initial.group,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Üyeleri yönet'));
      await tester.pumpAndSettle();
      expect(find.text('Bu Benim'), findsOneWidget);

      await tester.tap(find.text('Bu Benim'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Talep Bekliyor'), findsOneWidget);

      // Kurucu (u1) ekranında bekleyen eşleşme talebi kartını görür ve onaylar
      repo.switchCurrentUser('u1');
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('creator-claim-view'),
          home: SharedGroupDetailScreen(
            initialGroup: initial.group,
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Bekleyen Misafir Eşleşme Talepleri (1)'),
        findsOneWidget,
      );
      await tester.tap(find.text('Onayla'));
      await tester.pumpAndSettle();

      final after = await repo.getGroupDetail('g1');
      expect(after.members.where((m) => m.isGuest), isEmpty);
      expect(after.members.any((m) => m.userId == 'u3'), isTrue);
    });
  });
}
