import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/database_helper.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/expense_split.dart';
import 'package:harcama_bolusturme/models/group.dart';
import 'package:harcama_bolusturme/models/member.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

  group('DatabaseHelper', () {
    test('foreign_keys PRAGMA varsayilan olarak aciktir', () async {
      final db = await dbHelper.database;
      final result = await db.rawQuery('PRAGMA foreign_keys');
      expect(result.first.values.first, 1);
    });

    test('grup CRUD islemleri dogru calisir', () async {
      final createdAt = DateTime(2026, 12, 23, 14, 0);
      final groupId = await dbHelper.insertGroup(
        Group(name: 'Ev Arkadaşları', createdAt: createdAt),
      );

      final group = await dbHelper.getGroupById(groupId);
      expect(group, isNotNull);
      expect(group!.name, 'Ev Arkadaşları');
      expect(group.createdAt, createdAt);

      final allGroups = await dbHelper.getGroups();
      expect(allGroups, hasLength(1));

      final deletedCount = await dbHelper.deleteGroup(groupId);
      expect(deletedCount, 1);
      expect(await dbHelper.getGroupById(groupId), isNull);
    });

    test('uye CRUD islemleri dogru calisir', () async {
      final groupId = await dbHelper.insertGroup(
        Group(name: 'Tatil', createdAt: DateTime(2026, 12, 23)),
      );

      final aliId = await dbHelper.insertMember(
        Member(groupId: groupId, name: 'Ali'),
      );
      final ayseId = await dbHelper.insertMember(
        Member(groupId: groupId, name: 'Ayşe'),
      );

      final members = await dbHelper.getMembersByGroup(groupId);
      expect(members.map((m) => m.name), ['Ali', 'Ayşe']);
      expect(members.map((m) => m.id), [aliId, ayseId]);

      await dbHelper.deleteMember(aliId);
      final remaining = await dbHelper.getMembersByGroup(groupId);
      expect(remaining.map((m) => m.name), ['Ayşe']);
    });

    test(
      'harcama ve paylar tek transaction icinde atomik kaydedilir',
      () async {
        final groupId = await dbHelper.insertGroup(
          Group(name: 'Ev', createdAt: DateTime(2026, 12, 23)),
        );
        final aliId = await dbHelper.insertMember(
          Member(groupId: groupId, name: 'Ali'),
        );
        final veliId = await dbHelper.insertMember(
          Member(groupId: groupId, name: 'Veli'),
        );

        final expenseId = await dbHelper.insertExpenseWithSplits(
          Expense(
            groupId: groupId,
            payerId: aliId,
            title: 'Market Alışverişi',
            totalAmount: 300,
            category: 'Market',
            date: DateTime(2026, 12, 20),
          ),
          [
            ExpenseSplit(expenseId: 0, memberId: aliId, shareAmount: 150),
            ExpenseSplit(expenseId: 0, memberId: veliId, shareAmount: 150),
          ],
        );

        final expenses = await dbHelper.getExpensesByGroup(groupId);
        expect(expenses, hasLength(1));
        expect(expenses.first.id, expenseId);
        expect(expenses.first.isSettlement, isFalse);

        final splitsByExpense = await dbHelper.getSplitsByExpense(expenseId);
        expect(splitsByExpense, hasLength(2));
        expect(splitsByExpense.every((s) => s.expenseId == expenseId), isTrue);

        final splitsByGroup = await dbHelper.getSplitsByGroup(groupId);
        expect(splitsByGroup, hasLength(2));
      },
    );

    test(
      'gecersiz pay foreign key durumunda transaction geri alinir',
      () async {
        final groupId = await dbHelper.insertGroup(
          Group(name: 'Ev', createdAt: DateTime(2026, 12, 23)),
        );
        final aliId = await dbHelper.insertMember(
          Member(groupId: groupId, name: 'Ali'),
        );

        await expectLater(
          () => dbHelper.insertExpenseWithSplits(
            Expense(
              groupId: groupId,
              payerId: aliId,
              title: 'Hatalı Harcama',
              totalAmount: 100,
              category: 'Diğer',
              date: DateTime(2026, 12, 20),
            ),
            [
              ExpenseSplit(expenseId: 0, memberId: aliId, shareAmount: 50),
              ExpenseSplit(expenseId: 0, memberId: 9999, shareAmount: 50),
            ],
          ),
          throwsA(isA<DatabaseException>()),
        );

        expect(await dbHelper.getExpensesByGroup(groupId), isEmpty);
        expect(await dbHelper.getSplitsByGroup(groupId), isEmpty);
      },
    );

    test('mahsuplasma kaydi is_settlement = 1 ile kaydedilir', () async {
      final groupId = await dbHelper.insertGroup(
        Group(name: 'Kamp', createdAt: DateTime(2026, 12, 23)),
      );
      final aliId = await dbHelper.insertMember(
        Member(groupId: groupId, name: 'Ali'),
      );
      final ayseId = await dbHelper.insertMember(
        Member(groupId: groupId, name: 'Ayşe'),
      );

      final settlementId = await dbHelper.insertSettlement(
        groupId: groupId,
        fromMemberId: ayseId,
        toMemberId: aliId,
        amount: 120.50,
        date: DateTime(2026, 12, 23),
      );

      final db = await dbHelper.database;
      final rawRows = await db.query(
        'expenses',
        where: 'id = ?',
        whereArgs: [settlementId],
      );
      expect(rawRows.single['is_settlement'], 1);

      final expenses = await dbHelper.getExpensesByGroup(groupId);
      expect(expenses.single.isSettlement, isTrue);
      expect(expenses.single.category, ExpenseCategories.settlement);
      expect(expenses.single.payerId, ayseId);

      final splits = await dbHelper.getSplitsByExpense(settlementId);
      expect(splits, hasLength(1));
      expect(splits.single.memberId, aliId);
      expect(splits.single.shareAmount, 120.50);
    });

    test(
      'grup ve harcama silme ON DELETE CASCADE ile bagli kayitlari temizler',
      () async {
        final groupId = await dbHelper.insertGroup(
          Group(name: 'Gezi', createdAt: DateTime(2026, 12, 23)),
        );
        final aliId = await dbHelper.insertMember(
          Member(groupId: groupId, name: 'Ali'),
        );
        final veliId = await dbHelper.insertMember(
          Member(groupId: groupId, name: 'Veli'),
        );

        final firstExpenseId = await dbHelper.insertExpenseWithSplits(
          Expense(
            groupId: groupId,
            payerId: aliId,
            title: 'Yemek',
            totalAmount: 200,
            category: 'Yemek',
            date: DateTime(2026, 12, 21),
          ),
          [
            ExpenseSplit(expenseId: 0, memberId: aliId, shareAmount: 100),
            ExpenseSplit(expenseId: 0, memberId: veliId, shareAmount: 100),
          ],
        );

        await dbHelper.insertExpenseWithSplits(
          Expense(
            groupId: groupId,
            payerId: veliId,
            title: 'Taksi',
            totalAmount: 80,
            category: 'Ulaşım',
            date: DateTime(2026, 12, 22),
          ),
          [
            ExpenseSplit(expenseId: 0, memberId: aliId, shareAmount: 40),
            ExpenseSplit(expenseId: 0, memberId: veliId, shareAmount: 40),
          ],
        );

        await dbHelper.deleteExpense(firstExpenseId);
        expect(await dbHelper.getSplitsByExpense(firstExpenseId), isEmpty);
        expect(await dbHelper.getExpensesByGroup(groupId), hasLength(1));

        await dbHelper.deleteGroup(groupId);
        final db = await dbHelper.database;
        expect(await db.query('members'), isEmpty);
        expect(await db.query('expenses'), isEmpty);
        expect(await db.query('expense_splits'), isEmpty);
      },
    );

    test('gecersiz foreign key ile ekleme hata firlatir', () async {
      await expectLater(
        () => dbHelper.insertMember(Member(groupId: 999, name: 'Hayalet')),
        throwsA(isA<DatabaseException>()),
      );

      final groupId = await dbHelper.insertGroup(
        Group(name: 'Test', createdAt: DateTime(2026, 12, 23)),
      );

      await expectLater(
        () => dbHelper.insertExpenseWithSplits(
          Expense(
            groupId: groupId,
            payerId: 999,
            title: 'Geçersiz Ödeyen',
            totalAmount: 50,
            category: 'Diğer',
            date: DateTime(2026, 12, 23),
          ),
          const [],
        ),
        throwsA(isA<DatabaseException>()),
      );
    });
  });
}
