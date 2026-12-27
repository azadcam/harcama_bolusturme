import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/activity_feed_screen.dart';
import 'package:harcama_bolusturme/screens/shared_add_expense_screen.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/screens/shared_stats_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Yuzde bolusturme %100 dogrulamasi ve kayit calisir', (
    tester,
  ) async {
    final repo = FakeOrtakRepository(signedInInitially: true);
    repo.seedSampleGroup(groupId: 'g1', withExpense: false);
    final detail = await repo.getGroupDetail('g1');

    await tester.pumpWidget(
      MaterialApp(
        home: SharedAddExpenseScreen(
          group: detail.group,
          members: detail.members,
          repository: repo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tutar (₺)'),
      '100',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Başlık'),
      'Elektrik Faturası',
    );

    final listScrollable = find.byType(Scrollable).first;
    final percentTab = find.text('Yüzde (%)');
    await tester.scrollUntilVisible(
      percentTab,
      200,
      scrollable: listScrollable,
    );
    await tester.tap(percentTab);
    await tester.pumpAndSettle();

    // Geçersiz toplam (%40 + %40 = %80) -> kalan yüzde gösterilir ve Kaydet pasif olur
    await tester.scrollUntilVisible(
      find.widgetWithText(TextFormField, 'Ali Yılmaz (Ben) yüzdesi (%)'),
      200,
      scrollable: listScrollable,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Ali Yılmaz (Ben) yüzdesi (%)'),
      '40',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Ayşe Demir yüzdesi (%)'),
      '40',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Kalan: %20,00'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Kaydet'),
      200,
      scrollable: listScrollable,
    );
    final disabledButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Kaydet'),
    );
    expect(disabledButton.onPressed, isNull);

    // Geçerli toplam (%60 + %40 = %100) -> Kaydet aktif olur ve kaydeder
    await tester.scrollUntilVisible(
      find.widgetWithText(TextFormField, 'Ayşe Demir yüzdesi (%)'),
      -200,
      scrollable: listScrollable,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Ali Yılmaz (Ben) yüzdesi (%)'),
      '60',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Ayşe Demir yüzdesi (%)'),
      '40',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Kalan: %0,00'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Kaydet'),
      200,
      scrollable: listScrollable,
    );
    final enabledButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Kaydet'),
    );
    expect(enabledButton.onPressed, isNotNull);
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    final saved = await repo.getGroupDetail('g1');
    expect(saved.expenses, hasLength(1));
    expect(saved.expenses.single.splitType, SplitType.percent);
    expect(saved.splits.map((s) => s.shareAmount), [60.0, 40.0]);
  });

  testWidgets(
    'IBAN odeme sheet, iki asamali onay, red ve istatistikler calisir',
    (tester) async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');
      final initial = await repo.getGroupDetail('g1');

      // Ali (u1) borçlu -> Ödeme BottomSheet aç ve onaya gönder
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
      expect(find.text('Öde'), findsOneWidget);

      await tester.tap(find.text('Öde'));
      await tester.pumpAndSettle();
      expect(find.text('Ödeme Bilgileri'), findsOneWidget);
      expect(find.text('Garanti BBVA'), findsOneWidget);
      expect(find.text("IBAN'ı Kopyala"), findsOneWidget);
      expect(find.text('Tutarı Kopyala'), findsOneWidget);

      final sendApprovalBtn = find.text('Ödemeyi Yaptım (Onaya Gönder)');
      await tester.ensureVisible(sendApprovalBtn);
      await tester.tap(sendApprovalBtn);
      await tester.pumpAndSettle();
      expect(find.text('Onay Bekliyor'), findsOneWidget);

      // İstatistik sekmesini kontrol et
      await tester.tap(find.text('İstatistik'));
      await tester.pumpAndSettle();
      expect(find.text('Bu Ay Kendi Toplam Payın'), findsOneWidget);
      expect(find.byType(PieChart), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Kişi Bazlı Ödemeler'),
        300,
        scrollable: find.descendant(
          of: find.byType(SharedStatsScreen),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.byType(BarChart), findsOneWidget);

      // Alacaklı (u2) olarak Akış ekranından onayla
      repo.switchCurrentUser('u2');
      await tester.pumpWidget(
        MaterialApp(home: ActivityFeedScreen(repository: repo)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Onayınızı Bekleyen Ödemeler (1)'), findsOneWidget);

      await tester.tap(find.text('Onayla'));
      await tester.pumpAndSettle();

      final afterApprove = await repo.getGroupDetail('g1');
      final summary = DebtSimplifier.simplify(
        members: afterApprove.members,
        expenses: afterApprove.expenses,
        splits: afterApprove.splits,
      );
      expect(summary.transfers, isEmpty);
      // Orijinal harcama silinmemiş olmalı
      expect(
        afterApprove.expenses.any((e) => e.title == 'Market Alışverişi'),
        isTrue,
      );
      expect(afterApprove.expenses.any((e) => e.isSettlement), isTrue);

      // Reddetme akışı kontrolü (önce 25 TL yeni açık borç oluştur)
      await repo.addExpenseWithSplits(
        groupId: 'g1',
        payerMemberId: 'm2-g1',
        title: 'Kahve',
        totalAmount: 50,
        category: 'Yemek',
        splitType: SplitType.equal,
        date: DateTime.now(),
        splits: const [
          ExpenseSplitDraft(memberId: 'm1-g1', shareAmount: 25),
          ExpenseSplitDraft(memberId: 'm2-g1', shareAmount: 25),
        ],
      );
      repo.switchCurrentUser('u1');
      await repo.createSettlementRequest(
        groupId: 'g1',
        fromMemberId: 'm1-g1',
        toMemberId: 'm2-g1',
        amount: 25,
      );
      repo.switchCurrentUser('u2');
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('reject-feed'),
          home: ActivityFeedScreen(repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reddet'));
      await tester.pumpAndSettle();
      final afterReject = await repo.getGroupDetail('g1');
      expect(afterReject.settlementRequests.any((r) => r.isRejected), isTrue);
    },
  );

  testWidgets('SharedStatsScreen bos veri durumunu temiz gosterir', (
    tester,
  ) async {
    final repo = FakeOrtakRepository(signedInInitially: true);
    repo.seedSampleGroup(groupId: 'g-empty', withExpense: false);
    final detail = await repo.getGroupDetail('g-empty');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SharedStatsScreen(data: detail, currentUserId: 'u1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Henüz istatistik yok'), findsOneWidget);
    expect(find.byType(PieChart), findsNothing);
    expect(find.byType(BarChart), findsNothing);
  });
}
