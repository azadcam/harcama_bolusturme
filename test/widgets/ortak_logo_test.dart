import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/screens/auth_screen.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:harcama_bolusturme/widgets/ortak_logo.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Bolunen sikke marka logosu [P1]', () {
    testWidgets(
      'giris ekraninda yeni OrtakLogo gorunur, eski izgara ikonu kaldirilmistir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: false);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: AuthScreen(repository: repo, onAuthenticated: () {}),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OrtakLogo), findsOneWidget);
        expect(find.byIcon(Icons.grid_view_rounded), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'OrtakLogo 48x48 boyutunda tasma olmadan ve marka renkleriyle cizilir',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: Center(
                child: SizedBox.square(
                  dimension: 48,
                  child: OrtakLogo(size: 48),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final size = tester.getSize(find.byType(OrtakLogo));
        expect(size, const Size(48, 48));
        expect(tester.takeException(), isNull);

        final customPaint = tester.widget<CustomPaint>(
          find.descendant(
            of: find.byType(OrtakLogo),
            matching: find.byType(CustomPaint),
          ),
        );
        final painter = customPaint.painter! as OrtakLogoPainter;
        expect(painter.leftColor, AppTheme.emerald);
        expect(painter.rightColor, AppTheme.gold);
      },
    );

    test(
      'SVG ve PNG marka varliklari mevcuttur ve marka renklerini icerir',
      () {
        final svgFile = File('assets/icon/ortak_logo.svg');
        final logoPng = File('assets/icon/ortak_logo.png');
        final splashPng = File('assets/icon/ortak_splash.png');

        expect(svgFile.existsSync(), isTrue);
        expect(logoPng.existsSync(), isTrue);
        expect(splashPng.existsSync(), isTrue);

        final svgContent = svgFile.readAsStringSync().toUpperCase();
        expect(svgContent, contains('#0F766E'));
        expect(svgContent, contains('#FBBF24'));
      },
    );
  });
}
