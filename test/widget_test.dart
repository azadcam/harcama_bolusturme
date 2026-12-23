import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/database_helper.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxAttempts = 50,
}) async {
  for (var i = 0; i < maxAttempts; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return;
  }
  await tester.pump();
}

void main() {
  sqfliteFfiInit();

  late DatabaseHelper dbHelper;

  setUp(() {
    dbHelper = DatabaseHelper.custom(
      databaseFactory: databaseFactoryFfi,
      dbPath: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await dbHelper.close();
  });

  testWidgets('Bos durum, grup olusturma ve grup detay sekmeleri calisir', (
    tester,
  ) async {
    await tester.pumpWidget(HarcamaBolusturmeApp(databaseHelper: dbHelper));
    await _pumpUntilFound(tester, find.text('Henüz grup yok'));

    expect(find.text('Harcama Bölüştürme'), findsOneWidget);
    expect(find.text('Henüz grup yok'), findsOneWidget);

    await tester.tap(find.text('Yeni Grup'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Grup Adı'),
      'Ev Arkadaşları',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Üyeler (virgülle ayırın)'),
      'Ali, Ayşe',
    );
    await tester.tap(find.text('Oluştur'));
    await _pumpUntilFound(tester, find.textContaining('2 üye'));
    await tester.pumpAndSettle();

    expect(find.text('Ev Arkadaşları'), findsOneWidget);
    expect(find.textContaining('2 üye'), findsOneWidget);

    await tester.tap(find.text('Ev Arkadaşları'));
    await _pumpUntilFound(tester, find.text('Henüz harcama eklenmedi.'));
    await tester.pumpAndSettle();

    expect(find.text('Harcamalar'), findsOneWidget);
    expect(find.text('Hesaplaşma'), findsOneWidget);
    expect(find.text('İstatistik'), findsOneWidget);
  });
}
