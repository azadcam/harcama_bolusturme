import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Davet kodu yenileme [D7]', () {
    test(
      'yenileme sonrasi eski kod reddedilir, yeni kodla katilim calisir',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', inviteCode: 'EV2026');

        final newCode = await repo.regenerateInviteCode('g1');
        expect(newCode, isNot('EV2026'));
        expect(newCode.length, 6);

        // Yeni kullanıcı (u3) eski kodla katılamaz
        repo.switchCurrentUser('u3');
        await expectLater(
          repo.joinGroupByInviteCode('EV2026'),
          throwsA(isA<OrtakException>()),
        );

        // Yeni kodla katılabilir
        final joined = await repo.joinGroupByInviteCode(newCode);
        expect(joined.id, 'g1');
      },
    );

    test('kurucu olmayan uye davet kodunu yenileyemez', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1'); // createdBy: u1

      repo.switchCurrentUser('u2');
      await expectLater(
        repo.regenerateInviteCode('g1'),
        throwsA(isA<OrtakException>()),
      );
    });

    test('SupabaseOrtakRepository regenerateInviteCode RPC cagirir', () async {
      final calls = <({String fn, Map<String, dynamic>? params})>[];
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u1',
        rpcInvoker: (fn, {params}) async {
          calls.add((fn: fn, params: params));
          return 'NEW999';
        },
      );

      final result = await repo.regenerateInviteCode('g1');
      expect(result, 'NEW999');
      expect(calls, hasLength(1));
      expect(calls.single.fn, 'regenerate_invite_code');
      expect(calls.single.params, {'target_group_id': 'g1'});
    });

    testWidgets(
      'Davet Kodunu Yenile butonu yalnizca kurucuya gorunur ve kodu gunceller',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', inviteCode: 'EV2026');
        final initial = await repo.getGroupDetail('g1');

        // 1. Kurucu olmayan üye (u2): buton yok
        repo.switchCurrentUser('u2');
        await tester.pumpWidget(
          MaterialApp(
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.qr_code_rounded));
        await tester.pumpAndSettle();
        expect(find.text('EV2026'), findsOneWidget);
        expect(find.text('Davet Kodunu Yenile'), findsNothing);
        Navigator.of(tester.element(find.text('Gruba Davet Et'))).pop();
        await tester.pumpAndSettle();

        // 2. Kurucu (u1): buton var ve onay sonrası kod yenilenir
        repo.switchCurrentUser('u1');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('creator-detail'),
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.qr_code_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Davet Kodunu Yenile'), findsOneWidget);

        await tester.tap(find.text('Davet Kodunu Yenile'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Yenile'));
        await tester.pumpAndSettle();

        final updated = await repo.getGroupDetail('g1');
        expect(updated.group.inviteCode, isNot('EV2026'));
        expect(find.text(updated.group.inviteCode), findsOneWidget);
      },
    );
  });
}
