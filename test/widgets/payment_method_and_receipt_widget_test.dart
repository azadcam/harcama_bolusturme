import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/models/payment_method.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/activity_feed_screen.dart';
import 'package:harcama_bolusturme/widgets/shared_settlement_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Odeme yontemi, not ve dekont arayuzu [N2]', () {
    testWidgets(
      'borclu yontem, not ve dekont secip gonderir; bekleyen onay, tamamlanan odeme ve Akista rozet + not + Dekontu gor gorunur',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');
        var detail = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SharedSettlementView(
                data: detail,
                repository: repo,
                onPickReceipt: () async => 'local/test_receipt.jpg',
                onChanged: () async {
                  detail = await repo.getGroupDetail('g1');
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text(AppStrings.pay));
        await tester.pumpAndSettle();

        // Yöntem seçimi (Nakit)
        final cashChip = find.widgetWithText(
          ChoiceChip,
          AppStrings.paymentMethodCash,
        );
        await tester.ensureVisible(cashChip);
        await tester.tap(cashChip);
        await tester.pumpAndSettle();

        // Opsiyonel not
        final noteField = find.widgetWithText(
          TextField,
          AppStrings.paymentNoteLabel,
        );
        await tester.ensureVisible(noteField);
        await tester.enterText(noteField, 'Elden teslim edildi');
        await tester.pumpAndSettle();

        // Dekont ekle (>= 48 dp)
        final addReceiptBtn = find.widgetWithText(
          OutlinedButton,
          AppStrings.addPaymentReceipt,
        );
        await tester.ensureVisible(addReceiptBtn);
        expect(tester.getSize(addReceiptBtn).height, greaterThanOrEqualTo(48));
        await tester.tap(addReceiptBtn);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.paymentReceiptSelected), findsOneWidget);

        // Gönder
        final submitBtn = find.text('Ödemeyi Yaptım (Onaya Gönder)');
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(repo.settlementRequests, hasLength(1));
        final req = repo.settlementRequests.single;
        expect(req.paymentMethod, PaymentMethod.cash);
        expect(req.paymentNote, 'Elden teslim edildi');
        expect(req.paymentReceiptPath, isNotNull);
        expect(repo.uploadedPaymentReceiptPaths, hasLength(1));

        // Bekleyen onaylar görünümünde rozet + not + Dekontu gör
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('pending-view'),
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
        expect(find.text(AppStrings.paymentMethodCash), findsOneWidget);
        expect(find.text('Elden teslim edildi'), findsOneWidget);
        expect(find.text(AppStrings.viewPaymentReceipt), findsOneWidget);

        // Alacaklı (u2) Akış ekranında görür ve onaylar
        repo.switchCurrentUser('u2');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('feed-pending'),
            home: ActivityFeedScreen(repository: repo),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.paymentMethodCash), findsWidgets);
        expect(find.text('Elden teslim edildi'), findsWidgets);
        expect(find.text(AppStrings.viewPaymentReceipt), findsWidgets);

        await tester.tap(find.text(AppStrings.approve));
        await tester.pumpAndSettle();

        // Onay sonrası tamamlanan ödemelerde rozet + not + Dekontu gör
        final afterApprove = await repo.getGroupDetail('g1');
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('completed-view'),
            home: Scaffold(
              body: SharedSettlementView(
                data: afterApprove,
                repository: repo,
                onChanged: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.paymentMethodCash), findsOneWidget);
        expect(find.text('Elden teslim edildi'), findsOneWidget);
        expect(find.text(AppStrings.viewPaymentReceipt), findsOneWidget);
      },
    );

    testWidgets(
      'misafir odeme panelinde yontem, not ve dekont ekleme calisir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', withExpense: false);
        await repo.addGroupMember(
          groupId: 'g1',
          draft: const GroupMemberDraft(
            displayName: 'Can Misafir',
            isGuest: true,
          ),
        );
        final guest = repo.members.firstWhere((m) => m.isGuest);
        final ali = repo.members.firstWhere((m) => m.userId == 'u1');

        await repo.addExpenseWithSplits(
          groupId: 'g1',
          payerMemberId: ali.id,
          title: 'Kahvaltı',
          totalAmount: 100,
          category: 'Yemek',
          splitType: SplitType.equal,
          date: DateTime(2026, 12, 20),
          splits: [
            ExpenseSplitDraft(memberId: ali.id, shareAmount: 50),
            ExpenseSplitDraft(memberId: guest.id, shareAmount: 50),
          ],
        );

        var detail = await repo.getGroupDetail('g1');
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SharedSettlementView(
                data: detail,
                repository: repo,
                onPickReceipt: () async => 'local/guest_receipt.jpg',
                onChanged: () async {
                  detail = await repo.getGroupDetail('g1');
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text(AppStrings.recordPayment));
        await tester.pumpAndSettle();

        final otherChip = find.widgetWithText(
          ChoiceChip,
          AppStrings.paymentMethodOther,
        );
        await tester.ensureVisible(otherChip);
        await tester.tap(otherChip);
        await tester.pumpAndSettle();

        final noteField = find.widgetWithText(
          TextField,
          AppStrings.paymentNoteLabel,
        );
        await tester.ensureVisible(noteField);
        await tester.enterText(noteField, 'Diğer uygulamadan');
        await tester.pumpAndSettle();

        final addReceiptBtn = find.widgetWithText(
          OutlinedButton,
          AppStrings.addPaymentReceipt,
        );
        await tester.ensureVisible(addReceiptBtn);
        await tester.tap(addReceiptBtn);
        await tester.pumpAndSettle();

        final submitBtn = find
            .widgetWithText(FilledButton, AppStrings.recordPayment)
            .last;
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        final savedExpense = repo.expenses.firstWhere((e) => e.isSettlement);
        expect(savedExpense.paymentMethod, PaymentMethod.other);
        expect(savedExpense.paymentNote, 'Diğer uygulamadan');
        expect(savedExpense.paymentReceiptPath, isNotNull);
      },
    );
  });
}
