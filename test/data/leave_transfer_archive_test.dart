import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Gruptan ayrilma, kurucu devri ve arsivleme [F6]', () {
    test(
      'bakiyesi sifir olmayan grup arsivlenemez, sifirlaninca arsivlenir',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // Ali -100, Ayşe +100

        await expectLater(
          repo.setGroupArchived(groupId: 'g1', isArchived: true),
          throwsA(
            isA<OrtakException>().having(
              (e) => e.message,
              'message',
              contains('kapatılmamış bakiyeler'),
            ),
          ),
        );

        // Borcu kapat
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 100,
        );
        repo.switchCurrentUser('u2');
        await repo.approveSettlementRequest(repo.settlementRequests.single.id);

        // Kurucu olmayan (u2) arşivleyemez
        await expectLater(
          repo.setGroupArchived(groupId: 'g1', isArchived: true),
          throwsA(isA<OrtakException>()),
        );

        // Kurucu (u1) artık arşivleyebilir
        repo.switchCurrentUser('u1');
        await repo.setGroupArchived(groupId: 'g1', isArchived: true);
        expect((await repo.getGroupDetail('g1')).group.isArchived, isTrue);
      },
    );

    test('kurucu baska aktif uye varken devretmeden ayrilamaz, misafire devredilemez', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', withExpense: false);
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(
          userId: 'u3',
          displayName: 'Misafir',
          isGuest: true,
        ),
      );

      // Misafire devir reddedilir
      await expectLater(
        repo.transferGroupOwnership(groupId: 'g1', newOwnerUserId: 'u3'),
        throwsA(isA<OrtakException>()),
      );

      // Kurucu ayrılmaya çalışınca devir uyarısı alır
      await expectLater(
        repo.removeGroupMember(groupId: 'g1', memberId: 'm1-g1'),
        throwsA(
          isA<OrtakException>().having(
            (e) => e.message,
            'message',
            contains('devredin'),
          ),
        ),
      );

      // Aktif kayıtlı üyeye (u2) devret -> artık ayrılabilir
      await repo.transferGroupOwnership(groupId: 'g1', newOwnerUserId: 'u2');
      expect((await repo.getGroupDetail('g1')).group.createdBy, 'u2');

      await repo.removeGroupMember(groupId: 'g1', memberId: 'm1-g1');
      final detail = await repo.getGroupDetail('g1');
      expect(detail.members.firstWhere((m) => m.id == 'm1-g1').hasLeft, isTrue);
    });

    test('SupabaseOrtakRepository transferGroupOwnership ve archive_group RPC cagirir', () async {
      final calls = <({String fn, Map<String, dynamic>? params})>[];
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u1',
        rpcInvoker: (fn, {params}) async {
          calls.add((fn: fn, params: params));
          return null;
        },
      );

      await repo.transferGroupOwnership(groupId: 'g1', newOwnerUserId: 'u2');
      await repo.setGroupArchived(groupId: 'g1', isArchived: true);

      expect(calls.map((c) => c.fn).toList(), [
        'transfer_group_ownership',
        'archive_group',
      ]);
      expect(calls[0].params, {
        'target_group_id': 'g1',
        'new_owner_user_id': 'u2',
      });
      expect(calls[1].params, {'target_group_id': 'g1'});
    });

    testWidgets(
      'grup ayarlari menusunde arsivleme ve ayrilma uyarilari gosterilir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // Ali -100, Ayşe +100
        final initial = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Grup ayarları'));
        await tester.pumpAndSettle();
        expect(find.text('Kuruculuğu Devret'), findsOneWidget);
        expect(find.text('Grubu Arşivle'), findsOneWidget);
        expect(find.text('Gruptan Ayrıl'), findsOneWidget);

        await tester.tap(find.text('Grubu Arşivle'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Arşivle'));
        await tester.pumpAndSettle();
        expect(find.textContaining('kapatılmamış bakiyeler'), findsOneWidget);
      },
    );
  });
}
