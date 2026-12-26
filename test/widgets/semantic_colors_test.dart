import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/screens/activity_feed_screen.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/screens/shared_groups_screen.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:harcama_bolusturme/widgets/status_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Anlamsal para renkleri ve durum rozetleri [P1]', () {
    for (final entry in <(String, ThemeData, Color, Color, Color)>[
      (
        'acik tema',
        AppTheme.light(),
        const Color(0xFF15803D),
        const Color(0xFFDC2626),
        const Color(0xFF475569),
      ),
      (
        'koyu tema',
        AppTheme.dark(),
        const Color(0xFF4ADE80),
        const Color(0xFFF87171),
        const Color(0xFF94A3B8),
      ),
    ]) {
      final (label, theme, expectedPos, expectedNeg, expectedNeutral) = entry;

      testWidgets('$label: sifir bakiye ve borc notr, Dengede tekrarlanmaz', (
        tester,
      ) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(
          groupId: 'g-zero',
          name: 'Dengeli Grup',
          withExpense: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: SharedGroupsScreen(repository: repo),
          ),
        );
        await tester.pumpAndSettle();

        // Genel Durum net + alacak + borç + grup kartı bakiye = 0,00 ₺ -> hepsi nötr gri
        final zeroTexts = tester.widgetList<Text>(find.text('0,00 ₺')).toList();
        expect(zeroTexts.length, greaterThanOrEqualTo(4));
        for (final text in zeroTexts) {
          expect(text.style?.color, expectedNeutral);
        }

        // Grup kartı toplam etiketi "Toplam harcama" ve nötr renk
        final totalExpenseFinder = find.text(
          '${AppStrings.totalExpenseLabel}: 0,00 ₺',
        );
        expect(totalExpenseFinder, findsOneWidget);
        expect(
          tester.widget<Text>(totalExpenseFinder).style?.color,
          expectedNeutral,
        );

        // "Dengede" yalnızca rozetlerde (1 Genel Durum + 1 grup kartı = 2 kez), çift tekrar yok
        expect(find.text(AppStrings.settledStatus), findsNWidgets(2));
        expect(find.byType(OrtakStatusBadge), findsNWidgets(2));
        expect(
          find.byIcon(Icons.check_circle_outline_rounded),
          findsNWidgets(2),
        );
      });

      testWidgets(
        '$label: gercek borc kirmizi, gercek alacak yesil ve ikon+metin ile gosterilir',
        (tester) async {
          // Borçlu (u1: -100,00 ₺)
          final debtRepo = FakeOrtakRepository(signedInInitially: true);
          debtRepo.seedSampleGroup(groupId: 'g-debt', name: 'Borçlu Grup');

          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: SharedGroupsScreen(repository: debtRepo),
            ),
          );
          await tester.pumpAndSettle();

          final debtAmount = tester.widgetList<Text>(find.text('-100,00 ₺'));
          expect(debtAmount.length, greaterThanOrEqualTo(1));
          for (final t in debtAmount) {
            expect(t.style?.color, expectedNeg);
          }
          expect(find.text(AppStrings.debtorStatus), findsNWidgets(2));
          expect(find.byIcon(Icons.arrow_upward_rounded), findsNWidgets(2));

          // Alacaklı (u2: +100,00 ₺)
          debtRepo.switchCurrentUser('u2');
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey('creditor-$label'),
              theme: theme,
              home: SharedGroupsScreen(repository: debtRepo),
            ),
          );
          await tester.pumpAndSettle();

          final receivableAmount = tester.widgetList<Text>(
            find.text('+100,00 ₺'),
          );
          expect(receivableAmount.length, greaterThanOrEqualTo(1));
          for (final t in receivableAmount) {
            expect(t.style?.color, expectedPos);
          }
          expect(find.text(AppStrings.receivableStatus), findsNWidgets(2));
          expect(find.byIcon(Icons.arrow_downward_rounded), findsNWidgets(2));

          // Sıfır olan diğer kalem (borç/alacak) nötr gri olmalı
          final zeroText = tester.widget<Text>(find.text('0,00 ₺').first);
          expect(zeroText.style?.color, expectedNeutral);
        },
      );

      testWidgets('$label: grup detayi ve akis harcama tutarlari notr renkte', (
        tester,
      ) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g-exp', name: 'Ev Arkadaşları');
        final detail = await repo.getGroupDetail('g-exp');

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: SharedGroupDetailScreen(
              initialGroup: detail.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final expenseAmount = tester.widget<Text>(find.text('200,00 ₺'));
        expect(expenseAmount.style?.color, expectedNeutral);

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('feed-$label'),
            theme: theme,
            home: ActivityFeedScreen(repository: repo),
          ),
        );
        await tester.pumpAndSettle();

        final feedAmount = tester.widget<Text>(find.text('200,00 ₺').first);
        expect(feedAmount.style?.color, expectedNeutral);
      });
    }
  });
}
