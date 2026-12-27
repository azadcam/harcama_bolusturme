import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:harcama_bolusturme/services/ortak_error_mapper.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Sifre sifirlama ve recovery akisi [F23]', () {
    test(
      'gecersiz e-posta ve kisa sifre repository katmaninda reddedilir',
      () async {
        String? capturedEmail;
        String? capturedRedirect;
        String? capturedPassword;
        final eventController =
            StreamController<OrtakAuthStateChange>.broadcast();
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          rpcInvoker: (_, {params}) async => null,
          resetPasswordInvoker: (email, {required redirectTo}) async {
            capturedEmail = email;
            capturedRedirect = redirectTo;
          },
          updatePasswordInvoker: (password) async {
            capturedPassword = password;
          },
          authEventsStream: eventController.stream,
        );

        await expectLater(
          repo.resetPasswordForEmail('gecersiz-eposta'),
          throwsA(isA<OrtakException>()),
        );
        expect(capturedEmail, isNull);

        await repo.resetPasswordForEmail('ali@example.com');
        expect(capturedEmail, 'ali@example.com');
        expect(capturedRedirect, 'ortak://reset-callback');

        await expectLater(
          repo.updatePassword('12345'),
          throwsA(isA<OrtakException>()),
        );
        expect(capturedPassword, isNull);

        await repo.updatePassword('yeniSifre123');
        expect(capturedPassword, 'yeniSifre123');
        await eventController.close();
      },
    );

    test('log sanitizer e-posta adreslerini maskeler', () {
      const raw = 'Reset failed for ali.yilmaz@example.com due to timeout';
      final sanitized = OrtakErrorMapper.sanitizeLogMessage(raw);
      expect(sanitized, isNot(contains('ali.yilmaz@example.com')));
      expect(sanitized, contains('[EMAIL_MASKED]'));
    });

    testWidgets(
      'giris ekraninda Sifremi unuttum >= 48 dp, gecersiz e-posta reddedilir, basari ve hata gosterilir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: false);
        await tester.pumpWidget(
          HarcamaBolusturmeApp(
            repository: repo,
            themeController: ThemeController(),
          ),
        );
        await tester.pumpAndSettle();

        final forgotBtn = find.widgetWithText(
          TextButton,
          AppStrings.forgotPassword,
        );
        expect(forgotBtn, findsOneWidget);
        expect(tester.getSize(forgotBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(forgotBtn);
        await tester.pumpAndSettle();

        final emailField = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(TextFormField),
        );
        final sendBtn = find.widgetWithText(
          FilledButton,
          AppStrings.sendResetLink,
        );

        // Geçersiz e-posta reddi
        await tester.enterText(emailField, 'hatali-mail');
        await tester.tap(sendBtn);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.invalidEmailError), findsOneWidget);
        expect(repo.lastResetEmail, isNull);

        // Hata durumu
        repo.resetPasswordError = const OrtakException(
          'Bağlantı kurulamadı. Lütfen tekrar deneyin.',
          type: OrtakErrorType.network,
        );
        await tester.enterText(emailField, 'ali@example.com');
        await tester.tap(sendBtn);
        await tester.pumpAndSettle();
        expect(
          find.text('Bağlantı kurulamadı. Lütfen tekrar deneyin.'),
          findsOneWidget,
        );

        // Başarı durumu
        repo.resetPasswordError = null;
        await tester.tap(sendBtn);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.resetLinkSent), findsOneWidget);
        expect(repo.lastResetEmail, 'ali@example.com');
        expect(repo.lastResetRedirectTo, 'ortak://reset-callback');
      },
    );

    testWidgets(
      'passwordRecovery olayi Yeni Sifre Belirle ekranini acar ve formu dogrular',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: false);
        await tester.pumpWidget(
          HarcamaBolusturmeApp(
            repository: repo,
            themeController: ThemeController(),
          ),
        );
        await tester.pumpAndSettle();

        repo.emitPasswordRecovery(userId: 'u1');
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.setNewPasswordTitle), findsWidgets);

        final newPassField = find.widgetWithText(
          TextFormField,
          AppStrings.newPasswordLabel,
        );
        final confirmField = find.widgetWithText(
          TextFormField,
          AppStrings.confirmNewPasswordLabel,
        );
        final updateBtn = find.widgetWithText(
          FilledButton,
          AppStrings.updatePasswordButton,
        );
        expect(tester.getSize(updateBtn).height, greaterThanOrEqualTo(48));

        // 6 karakterden kısa
        await tester.enterText(newPassField, '12345');
        await tester.enterText(confirmField, '12345');
        await tester.tap(updateBtn);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.passwordMinLengthError), findsOneWidget);

        // Şifre tekrar eşleşmiyor
        await tester.enterText(newPassField, 'gucluSifre1');
        await tester.enterText(confirmField, 'gucluSifre2');
        await tester.tap(updateBtn);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.passwordMismatchError), findsOneWidget);

        // Başarılı güncelleme
        await tester.enterText(confirmField, 'gucluSifre1');
        await tester.tap(updateBtn);
        await tester.pumpAndSettle();

        expect(repo.lastUpdatedPassword, 'gucluSifre1');
        expect(find.text(AppStrings.passwordUpdatedMessage), findsOneWidget);
        expect(find.text('Genel Durum'), findsOneWidget);
      },
    );
  });
}
