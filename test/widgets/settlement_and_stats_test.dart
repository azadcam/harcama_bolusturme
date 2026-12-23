import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/database_helper.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/expense_split.dart';
import 'package:harcama_bolusturme/models/group.dart';
import 'package:harcama_bolusturme/models/member.dart';
import 'package:harcama_bolusturme/screens/group_detail_screen.dart';
import 'package:harcama_bolusturme/screens/stats_screen.dart';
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

  testWidgets('Odendi mahsuplasma akisi ve istatistik grafikleri calisir', (
    tester,
  ) async {
    late Group group;
    await tester.runAsync(() async {
      final groupId = await dbHelper.insertGroup(
        Group(name: 'Tatil Grubu', createdAt: DateTime(2026, 12, 23)),
      );
      group = (await dbHelper.getGroupById(groupId))!;
      final aliId = await dbHelper.insertMember(
        Member(groupId: groupId, name: 'Ali'),
      );
      final ayseId = await dbHelper.insertMember(
        Member(groupId: groupId, name: 'Ayşe'),
      );

      await dbHelper.insertExpenseWithSplits(
        Expense(
          groupId: groupId,
          payerId: aliId,
          title: 'Akşam Yemeği',
          totalAmount: 200,
          category: 'Yemek',
          date: DateTime(2026, 12, 23),
        ),
        [
          ExpenseSplit(expenseId: 0, memberId: aliId, shareAmount: 100),
          ExpenseSplit(expenseId: 0, memberId: ayseId, shareAmount: 100),
        ],
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: GroupDetailScreen(group: group, databaseHelper: dbHelper),
      ),
    );
    await _pumpUntilFound(tester, find.text('Akşam Yemeği'));
    await tester.pumpAndSettle();

    // Hesaplaşma sekmesine geç ve Ödendi akışını doğrula
    await tester.tap(find.text('Hesaplaşma'));
    await tester.pumpAndSettle();

    expect(find.text('Ayşe → Ali'), findsOneWidget);
    expect(find.text('Ödendi'), findsOneWidget);

    await tester.tap(find.text('Ödendi'));
    await tester.pumpAndSettle();

    expect(find.text('Ödemeyi Onayla'), findsOneWidget);
    await tester.tap(find.text('Onayla'));
    await _pumpUntilFound(tester, find.text('Tüm hesaplar dengede!'));
    await tester.pumpAndSettle();

    expect(find.text('Tüm hesaplar dengede!'), findsOneWidget);

    // Harcama geçmişi silinmeden mahsuplaşma kaydı eklenmiş olmalı
    await tester.tap(find.text('Harcamalar'));
    await tester.pumpAndSettle();
    expect(find.text('Akşam Yemeği'), findsOneWidget);
    expect(find.text('Borç Ödemesi'), findsOneWidget);

    // İstatistik sekmesinde grafikler görünmeli
    await tester.tap(find.text('İstatistik'));
    await tester.pumpAndSettle();
    expect(find.text('Kategori Dağılımı'), findsOneWidget);
    expect(find.byType(PieChart), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Kişi Bazlı Ödemeler'),
      300,
      scrollable: find.descendant(
        of: find.byType(StatsScreen),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kişi Bazlı Ödemeler'), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
  });

  testWidgets('StatsScreen bos veri durumunu temiz gosterir', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StatsScreen(
            members: [Member(id: 1, groupId: 1, name: 'Ali')],
            expenses: [],
          ),
        ),
      ),
    );

    expect(
      find.text('Henüz istatistik oluşturacak harcama yok.'),
      findsOneWidget,
    );
    expect(find.byType(PieChart), findsNothing);
    expect(find.byType(BarChart), findsNothing);
  });
}
