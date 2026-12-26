import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Tasarim tokenlari [T1 + T2]', () {
    test('screens ve widgets altinda ham Color(0x veya Colors. kalmamis', () {
      final rawColorPattern = RegExp(r'\bColor\(0x|\bColors\.');
      final violations = <String>[];

      for (final dirPath in ['lib/screens', 'lib/widgets']) {
        final dir = Directory(dirPath);
        if (!dir.existsSync()) continue;
        for (final entity in dir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final lines = entity.readAsLinesSync();
          for (var i = 0; i < lines.length; i++) {
            if (rawColorPattern.hasMatch(lines[i])) {
              violations.add('${entity.path}:${i + 1}: ${lines[i].trim()}');
            }
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Ham renk sabitleri tema tokenlarina tasinmalidir:\n${violations.join('\n')}',
      );
    });

    test('AppTheme light ve dark AppColors extension ve tokenlari icerir', () {
      final light = AppTheme.light();
      final dark = AppTheme.dark();

      final lightColors = light.extension<AppColors>();
      final darkColors = dark.extension<AppColors>();

      expect(lightColors, isNotNull);
      expect(darkColors, isNotNull);
      expect(lightColors!.positive, isNot(darkColors!.positive));
      expect(lightColors.negative, isNot(darkColors.negative));
      expect(lightColors.neutral, const Color(0xFF475569));
      expect(darkColors.neutral, const Color(0xFF94A3B8));
      expect(lightColors.pending, isNot(darkColors.pending));
      expect(lightColors.pending, isNot(AppTheme.gold));
      expect(darkColors.pending, isNot(AppTheme.gold));
      expect(darkColors.chartPalette, isNot(contains(AppTheme.gold)));
      expect(lightColors.surfaceCard, isNot(darkColors.surfaceCard));
      expect(lightColors.chartPalette.length, greaterThanOrEqualTo(6));
      expect(darkColors.chartPalette.length, greaterThanOrEqualTo(6));

      final copied = lightColors.copyWith(
        pending: darkColors.pending,
        neutral: darkColors.neutral,
      );
      expect(copied.pending, darkColors.pending);
      expect(copied.neutral, darkColors.neutral);
      final lerped = lightColors.lerp(darkColors, 1.0);
      expect(lerped.positive, darkColors.positive);
      expect(lerped.neutral, darkColors.neutral);

      // Spacing & Radii ölçeği doğrulaması
      expect(AppSpacing.xs, 4);
      expect(AppSpacing.sm, 8);
      expect(AppSpacing.lg, 16);
      expect(AppRadii.card, 16);
      expect(AppRadii.button, 12);
      expect(AppRadii.chip, 10);
      expect(AppRadii.pill, 999);
    });

    testWidgets(
      'aydinlik ve karanlik temada context.appColors ve tabular tipografi calisir',
      (tester) async {
        for (final theme in [AppTheme.light(), AppTheme.dark()]) {
          late AppColors resolved;
          late TextStyle amountStyle;
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Builder(
                builder: (context) {
                  resolved = context.appColors;
                  amountStyle = AppTypography.amountLarge(
                    context,
                    color: resolved.positive,
                  );
                  return Scaffold(body: Text('100,00 ₺', style: amountStyle));
                },
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(resolved, isNotNull);
          expect(amountStyle.fontFeatures, isNotEmpty);
          expect(amountStyle.color, resolved.positive);
        }
      },
    );
  });
}
