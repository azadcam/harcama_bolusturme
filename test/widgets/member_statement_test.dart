import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/screens/member_statement_screen.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Neden bu tutar? / Kisi Ekstresi [N1]', () {
    testWidgets(
      'hesaplasma bakiye ve transfer satirlarindan Kisi Ekstresi acilir ve anlamsal renkleri uygular',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1'); // Ali (-100) -> Ayşe (+100)
        final detail = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SharedGroupDetailScreen(
              initialGroup: detail.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Hesaplaşma'));
        await tester.pumpAndSettle();

        // Transfer satırındaki "Neden bu tutar?" butonu >= 48 dp ve tek dokunuşla açılır
        final whyBtn = find.widgetWithText(
          TextButton,
          AppStrings.whyThisAmount,
        );
        expect(whyBtn, findsOneWidget);
        expect(tester.getSize(whyBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(whyBtn);
        await tester.pumpAndSettle();

        expect(find.byType(MemberStatementScreen), findsOneWidget);
        expect(find.text(AppStrings.statementChainTitle), findsOneWidget);

        // Ali borçlu (-100,00 ₺) -> kırmızı + ikon + metin
        final netText = tester.widget<Text>(find.text('-100,00 ₺').first);
        expect(netText.style?.color, const Color(0xFFDC2626));
        expect(find.text(AppStrings.debtorStatus), findsOneWidget);
        expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
        expect(
          netText.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );

        // Harcama tutarı nötr gri (Harcama payları özet satırı)
        final ownShareRow = find.ancestor(
          of: find.text(AppStrings.statementOwnShares),
          matching: find.byType(Wrap),
        );
        final shareSummaryText = tester.widget<Text>(
          find.descendant(of: ownShareRow, matching: find.text('-100,00 ₺')),
        );
        expect(shareSummaryText.style?.color, const Color(0xFF475569));

        // Kalem kalem döküm bölümüne kaydır
        final statementScrollable = find.descendant(
          of: find.byType(MemberStatementScreen),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text(AppStrings.statementBreakdownTitle),
          250,
          scrollable: statementScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.statementBreakdownTitle), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Market Alışverişi'),
          200,
          scrollable: statementScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Market Alışverişi'), findsOneWidget);

        // Bakiye satırından tek dokunuşla da Kişi Ekstresi açılır
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ayşe Demir'));
        await tester.pumpAndSettle();
        expect(find.byType(MemberStatementScreen), findsOneWidget);
        final backReceivableText = tester.widget<Text>(
          find.text('+100,00 ₺').first,
        );
        expect(backReceivableText.style?.color, const Color(0xFF15803D));
        expect(find.text(AppStrings.receivableStatus), findsOneWidget);

        // 200% metin ölçeğinde taşmasız render (alacaklı görünümü)
        final ayse = detail.members.firstWhere((m) => m.userId == 'u2');
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              textScaler: TextScaler.linear(2.0),
            ),
            child: MaterialApp(
              theme: AppTheme.light(),
              home: MemberStatementScreen(
                data: detail,
                member: ayse,
                currentUserId: 'u2',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final receivableText = tester.widget<Text>(
          find.text('+100,00 ₺').first,
        );
        expect(receivableText.style?.color, const Color(0xFF15803D));
        expect(find.text(AppStrings.receivableStatus), findsOneWidget);
      },
    );
  });
}
