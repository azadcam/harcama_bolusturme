import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Ortak v2 ana kabuk, grup listesi ve detay sekmeleri calisir', (
    tester,
  ) async {
    final repo = FakeOrtakRepository(signedInInitially: true);
    repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');

    await tester.pumpWidget(
      HarcamaBolusturmeApp(
        repository: repo,
        themeController: ThemeController(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ortak'), findsOneWidget);
    expect(find.text('Genel Durum'), findsOneWidget);
    expect(find.text('Ev Arkadaşları'), findsOneWidget);

    await tester.tap(find.text('Ev Arkadaşları'));
    await tester.pumpAndSettle();

    expect(find.text('Harcamalar'), findsOneWidget);
    expect(find.text('Hesaplaşma'), findsOneWidget);
    expect(find.text('İstatistik'), findsOneWidget);
  });
}
