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
  Future<({FakeOrtakRepository repo, String guestId, String ayseMemberId})>
  seedGuestDebtGroup() async {
    final repo = FakeOrtakRepository(signedInInitially: true);
    repo.seedSampleGroup(groupId: 'g1', withExpense: false);
    await repo.addGroupMember(
      groupId: 'g1',
      draft: const GroupMemberDraft(userId: 'u3', displayName: 'Mehmet Kaya'),
    );
    await repo.addGroupMember(
      groupId: 'g1',
      draft: const GroupMemberDraft(displayName: 'Can Misafir', isGuest: true),
    );
    final guest = repo.members.firstWhere((m) => m.isGuest);
    final ayse = repo.members.firstWhere((m) => m.userId == 'u2');

    // Ayşe (u2), kendisi ve Can Misafir için 200 TL öder -> Can -> Ayşe: 100 TL
    repo.switchCurrentUser('u2');
    await repo.addExpenseWithSplits(
      groupId: 'g1',
      payerMemberId: ayse.id,
      title: 'Akşam Yemeği',
      totalAmount: 200,
      category: 'Yemek',
      splitType: SplitType.equal,
      date: DateTime(2026, 12, 1),
      splits: [
        ExpenseSplitDraft(memberId: ayse.id, shareAmount: 100),
        ExpenseSplitDraft(memberId: guest.id, shareAmount: 100),
      ],
    );
    return (repo: repo, guestId: guest.id, ayseMemberId: ayse.id);
  }

  group('Misafir odemesi kaydetme [F18]', () {
    test('yetkisiz kullanici ve misafir olmayan borclu reddedilir', () async {
      final seeded = await seedGuestDebtGroup();
      final repo = seeded.repo;
      final aliMember = repo.members.firstWhere((m) => m.userId == 'u1');

      // Grup kurucusu (u1) ama alacaklı Ayşe (u2) -> reddedilmeli
      repo.switchCurrentUser('u1');
      await expectLater(
        repo.recordGuestSettlement(
          groupId: 'g1',
          fromMemberId: seeded.guestId,
          toMemberId: seeded.ayseMemberId,
          amount: 50,
        ),
        throwsA(isA<OrtakException>()),
      );

      // 3. üye (u3) -> reddedilmeli
      repo.switchCurrentUser('u3');
      await expectLater(
        repo.recordGuestSettlement(
          groupId: 'g1',
          fromMemberId: seeded.guestId,
          toMemberId: seeded.ayseMemberId,
          amount: 50,
        ),
        throwsA(isA<OrtakException>()),
      );

      // Borçlu misafir değilse -> reddedilmeli
      repo.switchCurrentUser('u2');
      await expectLater(
        repo.recordGuestSettlement(
          groupId: 'g1',
          fromMemberId: aliMember.id,
          toMemberId: seeded.ayseMemberId,
          amount: 10,
        ),
        throwsA(isA<OrtakException>()),
      );
    });

    test('sifir, negatif ve borctan buyuk tutar reddedilir', () async {
      final seeded = await seedGuestDebtGroup();
      final repo = seeded.repo;
      repo.switchCurrentUser('u2');

      for (final invalid in [0.0, -5.0, 100.01]) {
        await expectLater(
          repo.recordGuestSettlement(
            groupId: 'g1',
            fromMemberId: seeded.guestId,
            toMemberId: seeded.ayseMemberId,
            amount: invalid,
          ),
          throwsA(isA<OrtakException>()),
        );
      }
      expect(repo.expenses.where((e) => e.isSettlement), isEmpty);
    });

    test(
      'kismi ve tam misafir odemesi bakiyeyi kurusuna kadar dusurur',
      () async {
        final seeded = await seedGuestDebtGroup();
        final repo = seeded.repo;
        repo.switchCurrentUser('u2');

        await repo.recordGuestSettlement(
          groupId: 'g1',
          fromMemberId: seeded.guestId,
          toMemberId: seeded.ayseMemberId,
          amount: 37.35,
        );

        var detail = await repo.getGroupDetail('g1');
        var summary = DebtSimplifier.simplify(
          members: detail.members,
          expenses: detail.expenses,
          splits: detail.splits,
        );
        expect(summary.netBalancesKurusByMemberId[seeded.guestId], -6265);
        expect(summary.netBalancesKurusByMemberId[seeded.ayseMemberId], 6265);
        expect(
          detail.expenses.any(
            (e) => e.isSettlement && e.title == 'Kısmi Misafir Ödemesi',
          ),
          isTrue,
        );

        await repo.recordGuestSettlement(
          groupId: 'g1',
          fromMemberId: seeded.guestId,
          toMemberId: seeded.ayseMemberId,
          amount: 62.65,
        );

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

    test('alacakli da misafirse yalnizca grup kurucusu kaydedebilir', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', withExpense: false);
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(
          displayName: 'Misafir Alacaklı',
          isGuest: true,
        ),
      );
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(
          displayName: 'Misafir Borçlu',
          isGuest: true,
        ),
      );
      final guestCreditor = repo.members.firstWhere(
        (m) => m.displayName == 'Misafir Alacaklı',
      );
      final guestDebtor = repo.members.firstWhere(
        (m) => m.displayName == 'Misafir Borçlu',
      );

      await repo.addExpenseWithSplits(
        groupId: 'g1',
        payerMemberId: guestCreditor.id,
        title: 'Kahve',
        totalAmount: 100,
        category: 'Yemek',
        splitType: SplitType.equal,
        date: DateTime(2026, 12, 1),
        splits: [
          ExpenseSplitDraft(memberId: guestCreditor.id, shareAmount: 50),
          ExpenseSplitDraft(memberId: guestDebtor.id, shareAmount: 50),
        ],
      );

      // u2 (kurucu değil) -> reddedilmeli
      repo.switchCurrentUser('u2');
      await expectLater(
        repo.recordGuestSettlement(
          groupId: 'g1',
          fromMemberId: guestDebtor.id,
          toMemberId: guestCreditor.id,
          amount: 50,
        ),
        throwsA(isA<OrtakException>()),
      );

      // u1 (grup kurucusu) -> başarılı
      repo.switchCurrentUser('u1');
      await repo.recordGuestSettlement(
        groupId: 'g1',
        fromMemberId: guestDebtor.id,
        toMemberId: guestCreditor.id,
        amount: 50,
      );
      final detail = await repo.getGroupDetail('g1');
      final summary = DebtSimplifier.simplify(
        members: detail.members,
        expenses: detail.expenses,
        splits: detail.splits,
      );
      expect(summary.transfers, isEmpty);
    });

    test('SupabaseOrtakRepository recordGuestSettlement RPC cagirir', () async {
      final calls = <({String fn, Map<String, dynamic>? params})>[];
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u2',
        rpcInvoker: (fn, {params}) async {
          calls.add((fn: fn, params: params));
          return 'exp-guest-1';
        },
      );

      await expectLater(
        repo.recordGuestSettlement(
          groupId: 'g1',
          fromMemberId: 'mg',
          toMemberId: 'm2',
          amount: 0,
        ),
        throwsA(isA<OrtakException>()),
      );
      expect(calls, isEmpty);

      final id = await repo.recordGuestSettlement(
        groupId: 'g1',
        fromMemberId: 'mg',
        toMemberId: 'm2',
        amount: 45.5,
      );
      expect(id, 'exp-guest-1');
      expect(calls, hasLength(1));
      expect(calls.single.fn, 'record_guest_settlement');
      expect(calls.single.params, {
        'p_group_id': 'g1',
        'p_from_member_id': 'mg',
        'p_to_member_id': 'm2',
        'p_amount': 45.5,
        'p_payment_method': 'transfer',
        'p_payment_note': null,
        'p_payment_receipt_path': null,
      });
    });

    testWidgets(
      'buton yalnizca yetkili alacakliya gorunur ve sheet kismi odeme kaydeder',
      (tester) async {
        final seeded = await seedGuestDebtGroup();
        final repo = seeded.repo;
        final initial = await repo.getGroupDetail('g1');

        // 1. Yetkisiz üye (u3) -> buton görünmez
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
        await tester.tap(find.text('Hesaplaşma'));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.recordPayment), findsNothing);

        // 2. Grup kurucusu (u1) ama alacaklı değil -> buton görünmez
        repo.switchCurrentUser('u1');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('creator-view'),
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hesaplaşma'));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.recordPayment), findsNothing);

        // 3. Alacaklı (u2) -> buton görünür ve >= 48 dp
        repo.switchCurrentUser('u2');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('creditor-view'),
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hesaplaşma'));
        await tester.pumpAndSettle();

        final recordBtn = find.widgetWithText(
          FilledButton,
          AppStrings.recordPayment,
        );
        expect(recordBtn, findsOneWidget);
        expect(tester.getSize(recordBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(recordBtn);
        await tester.pumpAndSettle();

        // Varsayılan tam tutar gelir
        final amountField = find.widgetWithText(
          TextField,
          AppStrings.amountToRecordLabel,
        );
        expect(find.text('100,00'), findsOneWidget);

        // 0 ve borçtan büyük tutar engellenir
        await tester.enterText(amountField, '0');
        await tester.pumpAndSettle();
        expect(
          find.text(AppStrings.paymentAmountPositiveError),
          findsOneWidget,
        );

        await tester.enterText(amountField, '120');
        await tester.pumpAndSettle();
        expect(find.textContaining('kalan borçtan'), findsOneWidget);

        // Kısmi tutar (40 TL) -> canlı kalan borç 60,00 ₺
        await tester.enterText(amountField, '40');
        await tester.pumpAndSettle();
        expect(find.text('60,00 ₺'), findsOneWidget);
        expect(find.text(AppStrings.recordPartialPayment), findsOneWidget);

        await tester.tap(find.text(AppStrings.recordPartialPayment));
        await tester.pumpAndSettle();

        final after = await repo.getGroupDetail('g1');
        final summary = DebtSimplifier.simplify(
          members: after.members,
          expenses: after.expenses,
          splits: after.splits,
        );
        expect(summary.netBalancesKurusByMemberId[seeded.guestId], -6000);
        expect(summary.netBalancesKurusByMemberId[seeded.ayseMemberId], 6000);
      },
    );
  });
}
