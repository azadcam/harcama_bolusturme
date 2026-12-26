import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('oturum yoksa giris ekrani acilir ve giris yapilabilir', (
    tester,
  ) async {
    final repo = FakeOrtakRepository(signedInInitially: false);
    final themeController = ThemeController();

    await tester.pumpWidget(
      HarcamaBolusturmeApp(repository: repo, themeController: themeController),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ortak'), findsOneWidget);
    expect(find.text('Giriş Yap'), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'E-posta'),
      'ali@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Şifre'),
      '123456',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Giriş Yap'));
    await tester.pumpAndSettle();

    expect(repo.isSignedIn, isTrue);
    expect(find.text('Genel Durum'), findsOneWidget);
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('ORT-1001'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
  });

  testWidgets('profil ekraninda IBAN dogrulama, kayit, tema ve cikis calisir', (
    tester,
  ) async {
    final repo = FakeOrtakRepository(signedInInitially: true);
    final themeController = ThemeController();

    await tester.pumpWidget(
      HarcamaBolusturmeApp(repository: repo, themeController: themeController),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();

    expect(find.text('ORT-1001'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);

    final listScrollable = find.byType(Scrollable).first;

    // Geçersiz IBAN doğrulaması
    final ibanField = find.widgetWithText(TextFormField, 'Aktif IBAN');
    await tester.scrollUntilVisible(ibanField, 200, scrollable: listScrollable);
    await tester.enterText(ibanField, 'TR12345');
    await tester.scrollUntilVisible(
      find.text('Kaydet'),
      200,
      scrollable: listScrollable,
    );
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Geçersiz IBAN. TR ile başlayan 26 haneli geçerli bir IBAN girin.',
      ),
      findsOneWidget,
    );

    // Geçerli IBAN kaydet (açık rıza diyaloğunu onayla)
    await tester.enterText(ibanField, 'TR020006100519786457841399');
    await tester.scrollUntilVisible(
      find.text('Kaydet'),
      200,
      scrollable: listScrollable,
    );
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('IBAN Paylaşım Rızası'), findsOneWidget);
    await tester.tap(find.text('Onaylıyorum ve Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('Profil bilgileri kaydedildi.'), findsOneWidget);
    final profile = await repo.getMyProfile();
    expect(profile?.iban, 'TR020006100519786457841399');

    // Karanlık mod geçişi
    await tester.scrollUntilVisible(
      find.text('Karanlık Mod'),
      200,
      scrollable: listScrollable,
    );
    await tester.tap(find.text('Karanlık Mod'));
    await tester.pumpAndSettle();
    expect(themeController.isDarkMode, isTrue);

    // Çıkış yap
    await tester.scrollUntilVisible(
      find.text('Çıkış Yap'),
      200,
      scrollable: listScrollable,
    );
    await tester.tap(find.text('Çıkış Yap'));
    await tester.pumpAndSettle();
    expect(repo.isSignedIn, isFalse);
    expect(find.text('Ortak'), findsOneWidget);
  });
}
