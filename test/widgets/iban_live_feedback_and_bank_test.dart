import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/screens/profile_screen.dart';
import 'package:harcama_bolusturme/services/iban_helper.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

String _syntheticTrIban(String bankCode) {
  final bban = '${bankCode}00000000000000001';
  final numeric = BigInt.parse('${bban}292700');
  final check = (98 - (numeric % BigInt.from(97)).toInt()).toString().padLeft(
    2,
    '0',
  );
  return 'TR$check$bban';
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Profil IBAN canli mod-97 geri bildirimi ve banka onerisi [N6]', () {
    testWidgets(
      'eksik hane, hatali kontrol hanesi, gecerli IBAN ve otomatik banka onerisi calisir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: ProfileScreen(
              repository: repo,
              themeController: ThemeController(),
              onSignedOut: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        final listScrollable = find.byType(Scrollable).first;
        final ibanField = find.widgetWithText(
          TextFormField,
          AppStrings.ibanLabel,
        );
        await tester.scrollUntilVisible(
          ibanField,
          200,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();

        // Başlangıçta canlı geri bildirim gizli
        expect(find.byKey(const ValueKey('iban-live-feedback')), findsNothing);

        // Eksik hane
        await tester.enterText(ibanField, 'TR330006');
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.ibanStatusIncomplete(18)), findsOneWidget);
        expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);

        // Hatalı kontrol hanesi
        final validIsBank = _syntheticTrIban('00064');
        expect(IbanHelper.isValidTurkishIban(validIsBank), isTrue);
        final wrongCheck =
            (int.parse(validIsBank.substring(2, 4)) == 10 ? '11' : '10') +
            validIsBank.substring(4);
        await tester.enterText(ibanField, 'TR$wrongCheck');
        await tester.pumpAndSettle();
        expect(
          find.text(AppStrings.ibanStatusInvalidCheckDigit),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);

        // Geçerli IBAN -> yeşil rozet + otomatik banka önerisi
        await tester.enterText(ibanField, validIsBank);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.ibanStatusValid), findsOneWidget);
        expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
        expect(
          find.text('• ${AppStrings.ibanSuggestedBank('İş Bankası')}'),
          findsOneWidget,
        );

        final bankField = find.widgetWithText(TextFormField, 'Banka Adı');
        final bankWidget = tester.widget<TextFormField>(bankField);
        expect(bankWidget.controller?.text, 'İş Bankası');

        // Kullanıcı önerilen banka adını elle düzenleyebilmeli
        await tester.scrollUntilVisible(
          bankField,
          150,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();
        await tester.enterText(bankField, 'Özel Banka Adı');
        await tester.pumpAndSettle();
        expect(bankWidget.controller?.text, 'Özel Banka Adı');

        // Bilinmeyen banka kodlu geçerli sentetik IBAN: geçerli geri bildirim var ama öneri yok
        await tester.scrollUntilVisible(
          ibanField,
          -150,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();
        final validUnknown = _syntheticTrIban('00999');
        await tester.enterText(ibanField, validUnknown);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.ibanStatusValid), findsOneWidget);
        expect(find.textContaining('Önerilen banka:'), findsNothing);
        expect(bankWidget.controller?.text, 'Özel Banka Adı');
      },
    );
  });
}
