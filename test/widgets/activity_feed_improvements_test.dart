import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/activity_log.dart';
import 'package:harcama_bolusturme/screens/activity_feed_screen.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Akis ekrani iyilestirmeleri [N7]', () {
    for (final entry in <(String, ThemeData, Color)>[
      ('acik tema', AppTheme.light(), const Color(0xFF475569)),
      ('koyu tema', AppTheme.dark(), const Color(0xFF94A3B8)),
    ]) {
      final (label, theme, expectedNeutral) = entry;

      testWidgets(
        '$label: grup adi, Sen, gun basliklari, goreli zaman ve notr tabular tutar gorunur',
        (tester) async {
          final now = DateTime(2026, 12, 27, 15, 0);
          final repo = FakeOrtakRepository(signedInInitially: true);
          repo.seedSampleGroup(
            groupId: 'g1',
            name: 'Ev Arkadaşları',
            withExpense: false,
          );
          repo.activityLogs.addAll([
            ActivityLog(
              id: 'log-today',
              groupId: 'g1',
              actorName: 'Ali Yılmaz',
              actionType: 'expense_added',
              description: 'Ali Yılmaz "Kahve" harcamasını ekledi.',
              amount: 85.50,
              createdAt: now.subtract(const Duration(minutes: 12)),
            ),
            ActivityLog(
              id: 'log-yesterday',
              groupId: 'g1',
              actorName: 'Ayşe Demir',
              actionType: 'expense_added',
              description: 'Ayşe Demir "Market" harcamasını ekledi.',
              amount: 210,
              createdAt: DateTime(2026, 12, 26, 18, 0),
            ),
          ]);

          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: ActivityFeedScreen(
                repository: repo,
                nowProvider: () => now,
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Gün başlıkları
          expect(find.text('Bugün'), findsOneWidget);
          expect(find.text('Dün'), findsOneWidget);

          // Grup adı her öğede
          expect(find.text('Ev Arkadaşları'), findsNWidgets(2));

          // Kendi işlemi "Sen", diğer üyenin işlemi kendi adıyla
          expect(find.text('Sen "Kahve" harcamasını ekledi.'), findsOneWidget);
          expect(
            find.text('Ayşe Demir "Market" harcamasını ekledi.'),
            findsOneWidget,
          );

          // Göreli zaman
          expect(find.text('• 12 dk önce'), findsOneWidget);

          // Nötr renk + tabular figures
          final coffeeAmount = tester.widget<Text>(find.text('85,50 ₺'));
          expect(coffeeAmount.style?.color, expectedNeutral);
          expect(
            coffeeAmount.style?.fontFeatures,
            contains(const FontFeature.tabularFigures()),
          );

          final marketAmount = tester.widget<Text>(find.text('210,00 ₺'));
          expect(marketAmount.style?.color, expectedNeutral);
          expect(
            marketAmount.style?.fontFeatures,
            contains(const FontFeature.tabularFigures()),
          );
        },
      );
    }
  });
}
