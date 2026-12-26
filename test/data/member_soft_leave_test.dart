import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/shared_add_expense_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Uye soft leave ve gecmis harcama korumasi [D1]', () {
    test(
      'bakiyesi sifir olmayan uye cikarilamaz, harcamalar korunur',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // Ali -100, Ayşe +100

        await expectLater(
          repo.removeGroupMember(groupId: 'g1', memberId: 'm1-g1'),
          throwsA(
            isA<OrtakException>().having(
              (e) => e.message,
              'message',
              contains('borcu'),
            ),
          ),
        );
        await expectLater(
          repo.removeGroupMember(groupId: 'g1', memberId: 'm2-g1'),
          throwsA(
            isA<OrtakException>().having(
              (e) => e.message,
              'message',
              contains('alacağı'),
            ),
          ),
        );

        final detail = await repo.getGroupDetail('g1');
        expect(detail.members.every((m) => m.isActive), isTrue);
        expect(detail.expenses, hasLength(1));
      },
    );

    test(
      'bakiye sifirlaninca soft leave yapilir ve gecmis harcamalar bozulmaz',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1');

        // Ödemeyi yap ve onayla -> bakiye 0 kuruş
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 100,
        );
        repo.switchCurrentUser('u2');
        await repo.approveSettlementRequest(repo.settlementRequests.single.id);

        // Kurucu (u1), başka aktif üye varken önce kuruculuğu devreder
        repo.switchCurrentUser('u1');
        await repo.transferGroupOwnership(groupId: 'g1', newOwnerUserId: 'u2');

        // Artık Ali (m1-g1) ayrılabilir
        await repo.removeGroupMember(groupId: 'g1', memberId: 'm1-g1');
        final detail = await repo.getGroupDetail('g1');

        final departed = detail.members.firstWhere((m) => m.id == 'm1-g1');
        expect(departed.hasLeft, isTrue);
        expect(departed.leftAt, isNotNull);
        expect(departed.displayName, 'Ali Yılmaz');

        // Eski harcamalar ve mahsuplaşma korunur
        expect(detail.expenses, hasLength(2));
        expect(detail.splits, hasLength(3));

        final summary = DebtSimplifier.simplify(
          members: detail.members,
          expenses: detail.expenses,
          splits: detail.splits,
        );
        expect(summary.netBalancesKurusByMemberId.values, everyElement(0));
      },
    );

    test('SupabaseOrtakRepository removeGroupMember RPC cagirir', () async {
      final calls = <({String fn, Map<String, dynamic>? params})>[];
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u2',
        rpcInvoker: (fn, {params}) async {
          calls.add((fn: fn, params: params));
          return null;
        },
      );

      await repo.removeGroupMember(groupId: 'g1', memberId: 'm1');
      expect(calls, hasLength(1));
      expect(calls.single.fn, 'leave_or_remove_group_member');
      expect(calls.single.params, {'p_group_id': 'g1', 'p_member_id': 'm1'});
    });

    testWidgets(
      'ayrilan uye yeni harcama ekraninda katilimci olarak secili gelmez',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        final now = DateTime(2026, 12, 26);
        final group = SharedGroup(
          id: 'g1',
          name: 'Ev Grubu',
          inviteCode: 'EV2026',
          createdBy: 'u1',
          createdAt: now,
        );
        final members = [
          SharedGroupMember(
            id: 'm1',
            groupId: 'g1',
            userId: 'u1',
            displayName: 'Ali Yılmaz',
            joinedAt: now,
          ),
          SharedGroupMember(
            id: 'm2',
            groupId: 'g1',
            userId: 'u2',
            displayName: 'Ayşe Demir',
            joinedAt: now,
          ),
          SharedGroupMember(
            id: 'm3',
            groupId: 'g1',
            userId: 'u3',
            displayName: 'Eski Üye',
            joinedAt: now,
            leftAt: now,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: SharedAddExpenseScreen(
              group: group,
              members: members,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ali Yılmaz (Ben)'), findsWidgets);
        expect(find.text('Ayşe Demir'), findsOneWidget);
        expect(find.text('Eski Üye'), findsNothing);
      },
    );
  });
}
