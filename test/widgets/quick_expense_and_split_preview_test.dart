import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:harcama_bolusturme/screens/shared_add_expense_screen.dart';
import 'package:harcama_bolusturme/services/expense_preferences_service.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Canli bolusum onizlemesi ve hizli harcama [T6 + T7]', () {
    testWidgets(
      'tutar yazildikca kisi basi pay onizlemesi guncellenir ve kalan sifirlanmadan Kaydet acilmaz',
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
              autofocusAmount: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tutar alanı autofocus ve ödeyen varsayılan "(Ben)"
        final amountField = tester.widget<TextField>(
          find.descendant(
            of: find.widgetWithText(TextFormField, 'Tutar (₺)'),
            matching: find.byType(TextField),
          ),
        );
        expect(amountField.autofocus, isTrue);
        expect(find.textContaining('(Ben)'), findsWidgets);

        // Tutar gir -> kişi başı eşit pay önizlemesi canlı güncellenir
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Tutar (₺)'),
          '150',
        );
        await tester.pumpAndSettle();
        final scrollable = find.byType(ListView).first;
        await tester.fling(scrollable, const Offset(0, -450), 1000);
        await tester.pumpAndSettle();
        expect(find.text('Kişi Başı Pay Önizlemesi'), findsOneWidget);
        expect(find.text('75,00 ₺'), findsNWidgets(2));

        // Özel tutar moduna geç -> Kalan: 150,00 ₺ ve Kaydet pasif
        await tester.tap(find.text('Özel Tutar'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Kalan: 150,00 ₺'), findsOneWidget);
        await tester.fling(scrollable, const Offset(0, -350), 1000);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
              .onPressed,
          isNull,
        );

        // Tam eşitle -> Kaydet aktif olur
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Ali Yılmaz (Ben) tutarı (₺)'),
          '100',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Ayşe Demir tutarı (₺)'),
          '50',
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Kalan: 0,00 ₺'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'son kullanilan grup ve kategori hatirlanir ve hizli eklemede once gelir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');
        repo.seedSampleGroup(
          groupId: 'g2',
          name: 'Tatil Grubu',
          inviteCode: 'TATIL1',
          withExpense: false,
        );
        await ExpensePreferencesService.saveLastSelection(
          groupId: 'g2',
          category: 'Ulaşım',
        );

        await tester.pumpWidget(
          HarcamaBolusturmeApp(
            repository: repo,
            themeController: ThemeController(),
          ),
        );
        await tester.pumpAndSettle();

        // Alt bar + butonuna dokun -> Tatil Grubu en üstte ve "Son kullanılan" etiketli
        await tester.tap(find.byTooltip('Hızlı Harcama Ekle'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Son kullanılan'), findsOneWidget);

        await tester.tap(find.text('Tatil Grubu').last);
        await tester.pumpAndSettle();

        // Kategori olarak "Ulaşım" seçili gelir
        final ulasimChip = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, 'Ulaşım'),
        );
        expect(ulasimChip.selected, isTrue);

        // Tutar alanı autofocus ile açılır
        final amountField = tester.widget<TextField>(
          find.descendant(
            of: find.widgetWithText(TextFormField, 'Tutar (₺)'),
            matching: find.byType(TextField),
          ),
        );
        expect(amountField.autofocus, isTrue);
      },
    );
  });
}
