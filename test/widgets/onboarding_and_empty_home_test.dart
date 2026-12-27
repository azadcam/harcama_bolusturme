import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:harcama_bolusturme/screens/onboarding_screen.dart';
import 'package:harcama_bolusturme/screens/shared_groups_screen.dart';
import 'package:harcama_bolusturme/services/onboarding_controller.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:harcama_bolusturme/widgets/ortak_logo.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Onboarding ve bos ana sayfa yonlendirmesi [T14]', () {
    testWidgets(
      'ilk acilista onboarding gorunur, Atla sonrasi kaydedilir ve tekrar acilmaz',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final onboarding = OnboardingController();
        await onboarding.load();
        expect(onboarding.shouldShowOnboarding, isTrue);

        final repo = FakeOrtakRepository(signedInInitially: true);
        await tester.pumpWidget(
          HarcamaBolusturmeApp(
            repository: repo,
            themeController: ThemeController(),
            onboardingController: onboarding,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.byType(OrtakLogo), findsWidgets);
        expect(find.text(AppStrings.onboardingStep1Title), findsOneWidget);

        final skipBtn = find.byKey(const ValueKey('onboarding-skip-button'));
        expect(tester.getSize(skipBtn).height, greaterThanOrEqualTo(48));
        await tester.tap(skipBtn);
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingScreen), findsNothing);
        expect(find.byType(SharedGroupsScreen), findsOneWidget);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(OnboardingController.prefKey), isTrue);

        // Yeni controller ile tekrar yüklendiğinde onboarding gösterilmemeli
        final reloaded = OnboardingController();
        await reloaded.load();
        expect(reloaded.shouldShowOnboarding, isFalse);

        await tester.pumpWidget(
          HarcamaBolusturmeApp(
            key: const ValueKey('second-launch'),
            repository: repo,
            themeController: ThemeController(),
            onboardingController: reloaded,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(OnboardingScreen), findsNothing);
        expect(find.byType(SharedGroupsScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Ileri -> Ileri -> Basla akisi tamamlaninca kaydedilir ve butonlar >= 48 dp',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final onboarding = OnboardingController();
        await onboarding.load();
        final repo = FakeOrtakRepository(signedInInitially: true);

        await tester.pumpWidget(
          HarcamaBolusturmeApp(
            repository: repo,
            themeController: ThemeController(),
            onboardingController: onboarding,
          ),
        );
        await tester.pumpAndSettle();

        final nextBtn = find.byKey(const ValueKey('onboarding-next-button'));
        expect(tester.getSize(nextBtn).height, greaterThanOrEqualTo(48));
        expect(find.text(AppStrings.onboardingNext), findsOneWidget);
        await tester.tap(nextBtn);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.onboardingStep2Title), findsOneWidget);

        await tester.tap(nextBtn);
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.onboardingStep3Title), findsOneWidget);
        expect(find.text(AppStrings.onboardingStart), findsOneWidget);
        expect(tester.getSize(nextBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(nextBtn);
        await tester.pumpAndSettle();
        expect(find.byType(OnboardingScreen), findsNothing);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(OnboardingController.prefKey), isTrue);
      },
    );

    testWidgets(
      'bos Gruplar ana sayfasinda Ilk grubunu olustur ve Kodla katil calisir',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          OnboardingController.prefKey: true,
        });
        final repo = FakeOrtakRepository(signedInInitially: true);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SharedGroupsScreen(repository: repo),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.emptyActiveGroupsTitle), findsOneWidget);
        final createBtn = find.byKey(
          const ValueKey('empty-create-first-group'),
        );
        final joinBtn = find.byKey(const ValueKey('empty-join-by-code'));
        expect(createBtn, findsOneWidget);
        expect(joinBtn, findsOneWidget);
        expect(tester.getSize(createBtn).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(joinBtn).height, greaterThanOrEqualTo(48));

        // Birincil çağrı: grup oluşturma sayfası açılır
        await tester.tap(createBtn);
        await tester.pumpAndSettle();
        expect(find.text('Yeni Grup Oluştur'), findsOneWidget);
        Navigator.of(tester.element(find.text('Yeni Grup Oluştur'))).pop();
        await tester.pumpAndSettle();

        // İkincil çağrı: kodla katıl diyaloğu açılır
        await tester.tap(joinBtn);
        await tester.pumpAndSettle();
        expect(find.text('Kod ile Gruba Katıl'), findsOneWidget);
      },
    );

    testWidgets('OnboardingScreen 200% metin olceginde tasma olmadan cizilir', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(2.0),
          ),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: OnboardingScreen(onCompleted: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
