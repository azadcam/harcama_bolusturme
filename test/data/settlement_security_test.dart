import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/activity_feed_screen.dart';
import 'package:harcama_bolusturme/widgets/shared_settlement_view.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Odeme onayi yetkilendirme ve cift onay korumasi [D5]', () {
    test(
      'ayni talep iki kez onaylanamaz ve tek mahsuplasma kaydi olusur',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1');
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 100,
        );
        final reqId = repo.settlementRequests.single.id;

        // Alacaklı (u2) ilk kez onaylar -> başarılı
        repo.switchCurrentUser('u2');
        await repo.approveSettlementRequest(reqId);
        expect(repo.expenses.where((e) => e.isSettlement), hasLength(1));

        // İkinci onay reddedilir
        await expectLater(
          repo.approveSettlementRequest(reqId),
          throwsA(isA<OrtakException>()),
        );
        expect(repo.expenses.where((e) => e.isSettlement), hasLength(1));
      },
    );

    test('borclu kendi talebini, ucuncu uye baskasinin talebini onaylayamaz veya reddedemez', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1');
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(userId: 'u3', displayName: 'Mehmet Kaya'),
      );
      await repo.createSettlementRequest(
        groupId: 'g1',
        fromMemberId: 'm1-g1',
        toMemberId: 'm2-g1',
        amount: 100,
      );
      final reqId = repo.settlementRequests.single.id;

      // Borçlu (u1) onaylayamaz ve reddedemez
      await expectLater(
        repo.approveSettlementRequest(reqId),
        throwsA(isA<OrtakException>()),
      );
      await expectLater(
        repo.rejectSettlementRequest(reqId),
        throwsA(isA<OrtakException>()),
      );

      // Üçüncü üye (u3) onaylayamaz ve reddedemez
      repo.switchCurrentUser('u3');
      await expectLater(
        repo.approveSettlementRequest(reqId),
        throwsA(isA<OrtakException>()),
      );
      await expectLater(
        repo.rejectSettlementRequest(reqId),
        throwsA(isA<OrtakException>()),
      );
      expect(repo.settlementRequests.single.isPending, isTrue);
    });

    test(
      'SupabaseOrtakRepository rejectSettlementRequest RPC cagirir',
      () async {
        final calls = <({String fn, Map<String, dynamic>? params})>[];
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          currentUserId: 'u2',
          rpcInvoker: (fn, {params}) async {
            calls.add((fn: fn, params: params));
            return null;
          },
        );

        await repo.rejectSettlementRequest('req-99');
        expect(calls, hasLength(1));
        expect(calls.single.fn, 'reject_settlement_request');
        expect(calls.single.params, {'p_request_id': 'req-99'});
      },
    );

    testWidgets(
      'Onayla ve Reddet butonlari yalnizca alacakliya gorunur (SharedSettlementView & ActivityFeedScreen)',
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
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 100,
        );
        final detail = await repo.getGroupDetail('g1');

        // 1. Borçlu (u1): butonları göremez
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SharedSettlementView(
                data: detail,
                repository: repo,
                onChanged: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Onayla'), findsNothing);
        expect(find.text('Reddet'), findsNothing);
        expect(find.text('Onay Bekliyor'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('debtor-feed'),
            home: ActivityFeedScreen(repository: repo),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Onayla'), findsNothing);
        expect(find.text('Reddet'), findsNothing);

        // 2. Üçüncü üye (u3): butonları göremez
        repo.switchCurrentUser('u3');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('third-settlement'),
            home: Scaffold(
              body: SharedSettlementView(
                data: detail,
                repository: repo,
                onChanged: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Onayla'), findsNothing);
        expect(find.text('Reddet'), findsNothing);

        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('third-feed'),
            home: ActivityFeedScreen(repository: repo),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Onayla'), findsNothing);
        expect(find.text('Reddet'), findsNothing);

        // 3. Alacaklı (u2): butonları görür
        repo.switchCurrentUser('u2');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('creditor-settlement'),
            home: Scaffold(
              body: SharedSettlementView(
                data: detail,
                repository: repo,
                onChanged: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Onayla'), findsOneWidget);
        expect(find.text('Reddet'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('creditor-feed'),
            home: ActivityFeedScreen(repository: repo),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Onayla'), findsOneWidget);
        expect(find.text('Reddet'), findsOneWidget);
      },
    );
  });
}
