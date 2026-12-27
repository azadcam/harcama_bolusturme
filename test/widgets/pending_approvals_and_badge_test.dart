import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Bekleyen onaylar karti ve Akis rozeti [N4]', () {
    testWidgets('bekleyen onay yokken kart ve Akis rozeti gizlidir', (
      tester,
    ) async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');

      await tester.pumpWidget(
        HarcamaBolusturmeApp(
          repository: repo,
          themeController: ThemeController(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Bekleyen onaylar'), findsNothing);
      expect(find.text(AppStrings.overallSummary), findsOneWidget);

      final badges = tester.widgetList<Badge>(find.byType(Badge)).toList();
      expect(badges, isNotEmpty);
      for (final badge in badges) {
        expect(badge.isLabelVisible, isFalse);
      }
    });

    testWidgets(
      'bekleyen odeme ve misafir eslesme talebi varken kart en ustte, rozet sayili ve tiklaninca Akis acilir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(
          groupId: 'g1',
          name: 'Ev Arkadaşları',
          withExpense: false,
        );
        await repo.addGroupMember(
          groupId: 'g1',
          draft: const GroupMemberDraft(
            displayName: 'Can Misafir',
            isGuest: true,
          ),
        );
        await repo.addGroupMember(
          groupId: 'g1',
          draft: const GroupMemberDraft(
            userId: 'u3',
            displayName: 'Mehmet Kaya',
          ),
        );
        final guest = repo.members.firstWhere((m) => m.isGuest);
        final ali = repo.members.firstWhere((m) => m.userId == 'u1');
        final ayse = repo.members.firstWhere((m) => m.userId == 'u2');

        // Ali (u1) 200 TL ödesin -> Ayşe (u2) Ali'ye 100 TL borçlu olsun
        await repo.addExpenseWithSplits(
          groupId: 'g1',
          payerMemberId: ali.id,
          title: 'Fatura',
          totalAmount: 200,
          category: 'Fatura',
          splitType: SplitType.equal,
          date: DateTime(2026, 12, 20),
          splits: [
            ExpenseSplitDraft(memberId: ali.id, shareAmount: 100),
            ExpenseSplitDraft(memberId: ayse.id, shareAmount: 100),
          ],
        );

        // Ayşe (u2) ödeme bildirsin (u1 alacaklı olduğu için aksiyon almalı)
        repo.switchCurrentUser('u2');
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: ayse.id,
          toMemberId: ali.id,
          amount: 100,
        );

        // Mehmet (u3) misafir eşleşme talebi açsın (u1 kurucu olduğu için aksiyon almalı)
        repo.switchCurrentUser('u3');
        await repo.requestGuestClaim(groupId: 'g1', guestMemberId: guest.id);

        // Ali (u1) olarak giriş yap
        repo.switchCurrentUser('u1');

        await tester.pumpWidget(
          HarcamaBolusturmeApp(
            repository: repo,
            themeController: ThemeController(),
          ),
        );
        await tester.pumpAndSettle();

        final bannerText = find.text(AppStrings.pendingApprovalsBanner(2));
        final summaryText = find.text(AppStrings.overallSummary);
        expect(bannerText, findsOneWidget);
        expect(summaryText, findsOneWidget);
        expect(find.byIcon(Icons.pending_actions_rounded), findsOneWidget);

        // Kart Genel Durum kartının hemen üstünde olmalı
        expect(
          tester.getTopLeft(bannerText).dy,
          lessThan(tester.getTopLeft(summaryText).dy),
        );

        // Açık tema uyarı tonları: #FEF3C7 zemin ve #92400E metin/ikon
        final bannerMaterial = tester.widget<Material>(
          find.ancestor(of: bannerText, matching: find.byType(Material)).first,
        );
        expect(bannerMaterial.color, const Color(0xFFFEF3C7));
        expect(
          tester.widget<Text>(bannerText).style?.color,
          const Color(0xFF92400E),
        );
        expect(
          tester.widget<Icon>(find.byIcon(Icons.pending_actions_rounded)).color,
          const Color(0xFF92400E),
        );

        // Akış sekmesinde "2" rozeti görünür olmalı
        final visibleBadges = tester
            .widgetList<Badge>(find.byType(Badge))
            .where((b) => b.isLabelVisible)
            .toList();
        expect(visibleBadges, hasLength(1));
        expect(find.text('2'), findsOneWidget);

        // Karta dokununca Akış açılır ve her iki onay da görünür
        await tester.tap(bannerText);
        await tester.pumpAndSettle();
        expect(find.text('Onayınızı Bekleyen Ödemeler (1)'), findsOneWidget);
        expect(
          find.text('${AppStrings.pendingGuestClaimsHeader} (1)'),
          findsOneWidget,
        );
      },
    );

    testWidgets('koyu temada ve 200% metin olceginde tasma olmadan cizilir', (
      tester,
    ) async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');
      // u1 yerine u2 alacaklı olsun
      repo.switchCurrentUser('u1');
      await repo.createSettlementRequest(
        groupId: 'g1',
        fromMemberId: 'm1-g1',
        toMemberId: 'm2-g1',
        amount: 50,
      );
      repo.switchCurrentUser('u2');

      final themeController = ThemeController();
      await themeController.toggleDarkMode(true);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(2.0),
          ),
          child: HarcamaBolusturmeApp(
            repository: repo,
            themeController: themeController,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.pendingApprovalsBanner(1)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
