import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/screens/shared_add_expense_screen.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Harcama bolusum modlari izolasyonu [P0]', () {
    testWidgets(
      'esit modunda yuzde/ozel girisleri ve Kalan uyarisi hic gorunmez',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', withExpense: false);
        final detail = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SharedAddExpenseScreen(
              group: detail.group,
              members: detail.members,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tutar boşken Eşit modda yüzde/özel alanları ve Kalan/Fazla uyarısı olmamalı
        expect(find.widgetWithText(TextFormField, 'Tutar (₺)'), findsOneWidget);
        expect(find.text('Katılımcılar'), findsOneWidget);
        expect(find.textContaining('yüzdesi (%)'), findsNothing);
        expect(find.textContaining('tutarı (₺)'), findsNothing);
        expect(find.textContaining('Kalan'), findsNothing);
        expect(find.textContaining('Fazla'), findsNothing);

        final listScrollable = find.byType(ListView).first;
        await tester.fling(listScrollable, const Offset(0, -450), 1000);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.equalSplitEnterAmountHint), findsOneWidget);
        expect(find.textContaining('yüzdesi (%)'), findsNothing);
        expect(find.textContaining('Kalan'), findsNothing);

        // Tutar girildiğinde canlı eşit pay önizlemesi görünür, yüzde/Kalan görünmez
        await tester.fling(listScrollable, const Offset(0, 450), 1000);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Tutar (₺)'),
          '120',
        );
        await tester.pumpAndSettle();
        await tester.fling(listScrollable, const Offset(0, -450), 1000);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.splitPreviewTitle), findsOneWidget);
        expect(find.text('60,00 ₺'), findsNWidgets(2));
        expect(find.textContaining('yüzdesi (%)'), findsNothing);
        expect(find.textContaining('tutarı (₺)'), findsNothing);
        expect(find.textContaining('Kalan'), findsNothing);
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
              .onPressed,
          isNotNull,
        );

        // Tüm katılımcılar kaldırıldığında yine yüzde moduna düşmez
        await tester.fling(listScrollable, const Offset(0, 450), 1000);
        await tester.pumpAndSettle();
        for (final member in detail.members) {
          final label = member.userId == repo.currentUserId
              ? '${member.displayName} (Ben)'
              : member.displayName;
          await tester.tap(find.widgetWithText(FilterChip, label));
          await tester.pumpAndSettle();
        }
        await tester.fling(listScrollable, const Offset(0, -450), 1000);
        await tester.pumpAndSettle();
        expect(
          find.text(AppStrings.equalSplitSelectParticipantHint),
          findsOneWidget,
        );
        expect(find.textContaining('yüzdesi (%)'), findsNothing);
        expect(find.textContaining('Kalan'), findsNothing);
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets(
      'modlar arasi geciste gecersiz degerler ve dogrulama hatalari sizmaz',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', withExpense: false);
        final detail = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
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
        await tester.pumpAndSettle();

        final listScrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text(AppStrings.splitPercent),
          200,
          scrollable: listScrollable,
        );

        // Yüzde moduna geç ve geçersiz değer gir
        await tester.tap(find.text(AppStrings.splitPercent));
        await tester.pumpAndSettle();
        final percentField = find.widgetWithText(
          TextFormField,
          'Ali Yılmaz (Ben) yüzdesi (%)',
        );
        await tester.scrollUntilVisible(
          percentField,
          200,
          scrollable: listScrollable,
        );
        await tester.enterText(percentField, 'abc');
        await tester.pumpAndSettle();
        expect(find.text('Geçersiz yüzde girildi'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.widgetWithText(FilledButton, 'Kaydet'),
          200,
          scrollable: listScrollable,
        );
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
              .onPressed,
          isNull,
        );

        // Eşit moda dön -> hata ve Kalan temizlenir, Kaydet aktif olur
        await tester.scrollUntilVisible(
          find.text(AppStrings.splitEqual),
          -200,
          scrollable: listScrollable,
        );
        await tester.tap(find.text(AppStrings.splitEqual));
        await tester.pumpAndSettle();
        expect(find.text('Geçersiz yüzde girildi'), findsNothing);
        expect(find.textContaining('Kalan'), findsNothing);
        await tester.scrollUntilVisible(
          find.widgetWithText(FilledButton, 'Kaydet'),
          200,
          scrollable: listScrollable,
        );
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
              .onPressed,
          isNotNull,
        );

        // Tekrar Yüzde moduna geç -> eski geçersiz değer temizlenmiş olmalı
        await tester.scrollUntilVisible(
          find.text(AppStrings.splitPercent),
          -200,
          scrollable: listScrollable,
        );
        await tester.tap(find.text(AppStrings.splitPercent));
        await tester.pumpAndSettle();
        expect(find.text('Geçersiz yüzde girildi'), findsNothing);
        expect(find.text('abc'), findsNothing);
        expect(find.textContaining('Kalan: %100,00'), findsOneWidget);

        // Özel tutar moduna geç ve geçersiz değer gir
        await tester.tap(find.text(AppStrings.splitCustom));
        await tester.pumpAndSettle();
        final customField = find.widgetWithText(
          TextFormField,
          'Ali Yılmaz (Ben) tutarı (₺)',
        );
        await tester.scrollUntilVisible(
          customField,
          200,
          scrollable: listScrollable,
        );
        await tester.enterText(customField, 'abc');
        await tester.pumpAndSettle();
        expect(find.text('Geçersiz tutar girildi'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.widgetWithText(FilledButton, 'Kaydet'),
          200,
          scrollable: listScrollable,
        );
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
              .onPressed,
          isNull,
        );

        // Eşit moda dön -> hata temizlenir
        await tester.scrollUntilVisible(
          find.text(AppStrings.splitEqual),
          -200,
          scrollable: listScrollable,
        );
        await tester.tap(find.text(AppStrings.splitEqual));
        await tester.pumpAndSettle();
        expect(find.text('Geçersiz tutar girildi'), findsNothing);
        expect(find.textContaining('Kalan'), findsNothing);
        await tester.scrollUntilVisible(
          find.widgetWithText(FilledButton, 'Kaydet'),
          200,
          scrollable: listScrollable,
        );
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
              .onPressed,
          isNotNull,
        );

        // Tekrar Özel tutar moduna geç -> eski geçersiz değer temizlenmiş olmalı
        await tester.scrollUntilVisible(
          find.text(AppStrings.splitCustom),
          -200,
          scrollable: listScrollable,
        );
        await tester.tap(find.text(AppStrings.splitCustom));
        await tester.pumpAndSettle();
        expect(find.text('Geçersiz tutar girildi'), findsNothing);
        expect(find.text('abc'), findsNothing);
        expect(find.textContaining('Kalan: 100,00 ₺'), findsOneWidget);
      },
    );
  });
}
