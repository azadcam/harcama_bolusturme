import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'HomeShell 4 sekme, + butonu, ozet karti, arsiv filtresi ve kodla katilma calisir',
    (tester) async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(
        groupId: 'g1',
        name: 'Ev Arkadaşları',
        inviteCode: 'EV2026',
      );
      repo.seedSampleGroup(
        groupId: 'g2',
        name: 'Tatil Grubu',
        inviteCode: 'TATIL1',
        withExpense: false,
      );
      // Tatil Grubu'na u1 henüz üye olmasın ki kodla katılmayı test edelim.
      repo.members.removeWhere((m) => m.groupId == 'g2' && m.userId == 'u1');

      await tester.pumpWidget(
        HarcamaBolusturmeApp(
          repository: repo,
          themeController: ThemeController(),
        ),
      );
      await tester.pumpAndSettle();

      // Alt menü sekmeleri: Gruplar | Akış | + | Profil (Arkadaşlar kaldırıldı)
      expect(find.text('Gruplar'), findsOneWidget);
      expect(find.text('Akış'), findsOneWidget);
      expect(find.text('Arkadaşlar'), findsNothing);
      expect(find.text('Profil'), findsOneWidget);
      expect(find.byTooltip('Hızlı Harcama Ekle'), findsOneWidget);

      // Genel Durum özeti (Ali bu grupta 100 TL borçlu)
      expect(find.text('Genel Durum'), findsOneWidget);
      expect(find.text('Ev Arkadaşları'), findsOneWidget);

      // Arşiv filtresi
      await tester.tap(find.text('Arşivlenmiş'));
      await tester.pumpAndSettle();
      expect(find.text('Arşivlenmiş grup yok'), findsOneWidget);

      await tester.tap(find.text('Aktif'));
      await tester.pumpAndSettle();

      // Kodla gruba katıl
      await tester.tap(find.text('Kodla Katıl'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '6 Haneli Davet Kodu'),
        'TATIL1',
      );
      await tester.tap(find.text('Katıl'));
      await tester.pumpAndSettle();
      expect(find.text('Tatil Grubu'), findsOneWidget);

      // Akış sekmesi
      await tester.tap(find.text('Akış'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Market Alışverişi'), findsOneWidget);
    },
  );

  testWidgets(
    'Kisi ekle sayfasinda kullanici kodu arama, ekleme ve grup baslatma calisir',
    (tester) async {
      final repo = FakeOrtakRepository(signedInInitially: true);

      await tester.pumpWidget(
        HarcamaBolusturmeApp(
          repository: repo,
          themeController: ThemeController(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kişi ekle'));
      await tester.pumpAndSettle();

      final listScrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Henüz kayıtlı kişi yok'),
        200,
        scrollable: listScrollable,
      );
      expect(find.text('Henüz kayıtlı kişi yok'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byType(TextField).first,
        -200,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'ORT-2002');
      await tester.tap(find.text('Ara'));
      await tester.pumpAndSettle();
      expect(find.text('Ayşe Demir'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Ekle'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Kayıtlı kişiler (1)'),
        200,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Kayıtlı kişiler (1)'), findsOneWidget);

      // Tek tıkla grup başlatmak için seç
      await tester.tap(find.text('Ayşe Demir').last);
      await tester.pumpAndSettle();
      expect(find.text('Seçilenlerle Grup Başlat (1)'), findsOneWidget);
    },
  );
}
