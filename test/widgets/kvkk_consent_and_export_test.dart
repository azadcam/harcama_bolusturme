import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/privacy_texts.dart';
import 'package:harcama_bolusturme/screens/auth_screen.dart';
import 'package:harcama_bolusturme/screens/profile_screen.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'KVKK onay kutusu isaretlenmeden kayit butonu pasiftir, onaylaninca aktif olur',
    (tester) async {
      final repo = FakeOrtakRepository(signedInInitially: false);
      var authenticated = false;

      await tester.pumpWidget(
        MaterialApp(
          home: AuthScreen(
            repository: repo,
            onAuthenticated: () => authenticated = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Kayıt Ol moduna geç
      await tester.tap(find.text('Kayıt Ol'));
      await tester.pumpAndSettle();

      // Başlangıçta Kayıt Ol butonu pasif
      final submitDisabled = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Kayıt Ol'),
      );
      expect(submitDisabled.onPressed, isNull);

      // Aydınlatma metni diyaloğu açılıp okunabilir
      final readKvkkButton = find.text("KVKK Aydınlatma Metni'ni Oku");
      await tester.ensureVisible(readKvkkButton);
      await tester.tap(readKvkkButton);
      await tester.pumpAndSettle();
      expect(find.text(PrivacyTexts.kvkkTitle), findsOneWidget);
      await tester.tap(find.text('Anladım'));
      await tester.pumpAndSettle();

      // Formu doldur ve onay kutusunu işaretle
      final nameField = find.widgetWithText(TextFormField, 'Ad Soyad');
      await tester.ensureVisible(nameField);
      await tester.enterText(nameField, 'Zeynep Kaya');
      final emailField = find.widgetWithText(TextFormField, 'E-posta');
      await tester.ensureVisible(emailField);
      await tester.enterText(emailField, 'zeynep@example.com');
      final passField = find.widgetWithText(TextFormField, 'Şifre');
      await tester.ensureVisible(passField);
      await tester.enterText(passField, '123456');
      final checkbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();

      final submitFinder = find.widgetWithText(FilledButton, 'Kayıt Ol');
      await tester.ensureVisible(submitFinder);
      final submitEnabled = tester.widget<FilledButton>(submitFinder);
      expect(submitEnabled.onPressed, isNotNull);

      await tester.tap(submitFinder);
      await tester.pumpAndSettle();
      expect(authenticated, isTrue);
      expect(repo.isSignedIn, isTrue);
    },
  );

  testWidgets(
    'Profilde IBAN riza reddi kaydi durdurur ve JSON disa aktarimi calisir',
    (tester) async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');
      String? exportedJson;

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(
            repository: repo,
            themeController: ThemeController(),
            onSignedOut: () {},
            onExportData: (json) async {
              exportedJson = json;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final listScrollable = find.byType(Scrollable).first;
      final ibanField = find.widgetWithText(TextFormField, 'IBAN');
      await tester.scrollUntilVisible(
        ibanField,
        200,
        scrollable: listScrollable,
      );
      await tester.enterText(ibanField, 'TR020006100519786457841399');

      await tester.scrollUntilVisible(
        find.text('Kaydet'),
        200,
        scrollable: listScrollable,
      );
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();

      // Vazgeç -> eski IBAN korunur
      expect(find.text(PrivacyTexts.ibanConsentTitle), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      final afterCancel = await repo.getMyProfile();
      expect(afterCancel?.iban, 'TR330006100519786457841326');

      // Onayla -> yeni IBAN kaydedilir
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Onaylıyorum ve Kaydet'));
      await tester.pumpAndSettle();
      final afterConfirm = await repo.getMyProfile();
      expect(afterConfirm?.iban, 'TR020006100519786457841399');

      // SnackBar'ın kapanmasını bekle
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Güvenli dosya dışa aktarım (maskeli IBAN ve e-posta)
      await tester.scrollUntilVisible(
        find.text('Verilerimi indir'),
        200,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(find.text('Verilerimi indir'));
      await tester.tap(find.text('Verilerimi indir'));
      await tester.pumpAndSettle();

      expect(exportedJson, isNotNull);
      expect(exportedJson, isNot(contains('TR020006100519786457841399')));
      expect(exportedJson, isNot(contains('ali@example.com')));
      final decoded = jsonDecode(exportedJson!) as Map<String, dynamic>;
      final profileJson = decoded['profile'] as Map<String, dynamic>;
      final groupsJson = decoded['groups'] as List<dynamic>;
      expect(profileJson['user_code'], 'ORT-1001');
      expect(profileJson['iban'], 'TR** **** **** **** **** **13 99');
      expect(profileJson['email'], 'a***@e***.com');
      expect(groupsJson, hasLength(1));
      expect(
        (groupsJson.first as Map<String, dynamic>)['name'],
        'Ev Arkadaşları',
      );
    },
  );
}
