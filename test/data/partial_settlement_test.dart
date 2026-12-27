import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/screens/activity_feed_screen.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Kismi odeme destegi [F3]', () {
    test('0, negatif veya kalan borctan buyuk talep reddedilir', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1'); // Ali (u1) -> Ayşe (u2): 100 TL borç

      await expectLater(
        repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 0,
        ),
        throwsA(isA<OrtakException>()),
      );
      await expectLater(
        repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: -10,
        ),
        throwsA(isA<OrtakException>()),
      );
      await expectLater(
        repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 100.01,
        ),
        throwsA(isA<OrtakException>()),
      );
      expect(repo.settlementRequests, isEmpty);
    });

    test(
      'kismi odeme onaylandiginda kalan borc kurusuna kadar dogru kalir',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // Ali -> Ayşe: 100 TL

        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 37.25,
        );
        final firstId = repo.settlementRequests.single.id;

        repo.switchCurrentUser('u2');
        await repo.approveSettlementRequest(firstId);

        var detail = await repo.getGroupDetail('g1');
        var summary = DebtSimplifier.simplify(
          members: detail.members,
          expenses: detail.expenses,
          splits: detail.splits,
        );
        expect(summary.netBalancesKurusByMemberId['m1-g1'], -6275);
        expect(summary.netBalancesKurusByMemberId['m2-g1'], 6275);
        expect(
          detail.expenses.any((e) => e.title == 'Kısmi Borç Ödemesi'),
          isTrue,
        );

        // Kalan 62,75 TL ödendiğinde borç tam 0 kuruş olur
        repo.switchCurrentUser('u1');
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 62.75,
        );
        final secondId = repo.settlementRequests.first.id;
        repo.switchCurrentUser('u2');
        await repo.approveSettlementRequest(secondId);

        detail = await repo.getGroupDetail('g1');
        summary = DebtSimplifier.simplify(
          members: detail.members,
          expenses: detail.expenses,
          splits: detail.splits,
        );
        expect(summary.netBalancesKurusByMemberId.values, everyElement(0));
        expect(summary.transfers, isEmpty);
      },
    );

    test(
      'SupabaseOrtakRepository createSettlementRequest RPC cagirir',
      () async {
        final calls = <({String fn, Map<String, dynamic>? params})>[];
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          currentUserId: 'u1',
          rpcInvoker: (fn, {params}) async {
            calls.add((fn: fn, params: params));
            return 'sr-1';
          },
        );

        await expectLater(
          repo.createSettlementRequest(
            groupId: 'g1',
            fromMemberId: 'm1',
            toMemberId: 'm2',
            amount: 0,
          ),
          throwsA(isA<OrtakException>()),
        );
        expect(calls, isEmpty);

        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1',
          toMemberId: 'm2',
          amount: 40,
        );
        expect(calls, hasLength(1));
        expect(calls.single.fn, 'create_settlement_request');
        expect(calls.single.params, {
          'p_group_id': 'g1',
          'p_from_member_id': 'm1',
          'p_to_member_id': 'm2',
          'p_amount': 40.0,
          'p_payment_method': 'transfer',
          'p_payment_note': null,
          'p_payment_receipt_path': null,
        });
      },
    );

    testWidgets(
      'odeme sheet canli kalan borc gosterir, gecersiz tutari engeller ve kismi odeme etiketini gosterir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // Ali -> Ayşe: 100 TL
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

        await tester.tap(find.text('Hesaplaşma'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Öde'));
        await tester.pumpAndSettle();

        // 0 tutar -> buton pasif
        final amountField = find.widgetWithText(
          TextField,
          'Ödenecek Tutar (₺)',
        );
        await tester.enterText(amountField, '0');
        await tester.pumpAndSettle();
        expect(
          find.textContaining('0,00 ₺ değerinden büyük olmalıdır'),
          findsOneWidget,
        );

        // Borçtan büyük tutar -> buton pasif
        await tester.enterText(amountField, '150');
        await tester.pumpAndSettle();
        expect(find.textContaining('kalan borçtan'), findsOneWidget);

        // Kısmi tutar (40 TL) -> Kalan Borç 60,00 ₺
        await tester.enterText(amountField, '40');
        await tester.pumpAndSettle();
        expect(find.text('60,00 ₺'), findsOneWidget);
        expect(find.text('Kısmi Ödemeyi Onaya Gönder'), findsOneWidget);

        final partialSubmit = find.text('Kısmi Ödemeyi Onaya Gönder');
        await tester.ensureVisible(partialSubmit);
        await tester.tap(partialSubmit);
        await tester.pumpAndSettle();

        // Hesaplaşma sekmesinde Kısmi Ödeme etiketi görünür
        expect(find.text('Kısmi Ödeme'), findsOneWidget);
        expect(find.textContaining('Kalan borç: 60,00 ₺'), findsOneWidget);

        // Alacaklı (u2) Akış ekranında kısmi ödeme bildirimini görür ve onaylar
        repo.switchCurrentUser('u2');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('partial-feed'),
            home: ActivityFeedScreen(repository: repo),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('kısmi ödeme bildirdi'), findsOneWidget);
        expect(find.textContaining('Kalan borç: 60,00 ₺'), findsOneWidget);

        await tester.tap(find.text('Onayla'));
        await tester.pumpAndSettle();

        final after = await repo.getGroupDetail('g1');
        final summary = DebtSimplifier.simplify(
          members: after.members,
          expenses: after.expenses,
          splits: after.splits,
        );
        expect(summary.transfers.single.amount, 60.0);
      },
    );
  });
}
