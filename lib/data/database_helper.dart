import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/expense.dart';
import '../models/expense_split.dart';
import '../models/group.dart';
import '../models/member.dart';

class DatabaseHelper {
  DatabaseHelper({this._databaseFactory, this._dbPath});

  DatabaseHelper.custom({
    required DatabaseFactory this._databaseFactory,
    required String this._dbPath,
  });

  static final DatabaseHelper instance = DatabaseHelper();

  static const String _databaseName = 'harcama_bolusturme.db';
  static const int _databaseVersion = 1;

  final DatabaseFactory? _databaseFactory;
  final String? _dbPath;
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final factory = _databaseFactory ?? databaseFactory;
    final path =
        _dbPath ?? p.join(await factory.getDatabasesPath(), _databaseName);
    final isInMemory = path == inMemoryDatabasePath;

    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _databaseVersion,
        singleInstance: !isInMemory,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
      ),
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE groups (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE members (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        group_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        FOREIGN KEY (group_id) REFERENCES groups (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        group_id INTEGER NOT NULL,
        payer_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        total_amount REAL NOT NULL,
        category TEXT NOT NULL,
        date TEXT NOT NULL,
        receipt_image_path TEXT,
        is_settlement INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (group_id) REFERENCES groups (id) ON DELETE CASCADE,
        FOREIGN KEY (payer_id) REFERENCES members (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE expense_splits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        expense_id INTEGER NOT NULL,
        member_id INTEGER NOT NULL,
        share_amount REAL NOT NULL,
        FOREIGN KEY (expense_id) REFERENCES expenses (id) ON DELETE CASCADE,
        FOREIGN KEY (member_id) REFERENCES members (id) ON DELETE CASCADE
      )
    ''');
  }

  Future<int> insertGroup(Group group) async {
    final db = await database;
    return db.insert('groups', group.toMap());
  }

  Future<List<Group>> getGroups() async {
    final db = await database;
    final rows = await db.query('groups', orderBy: 'created_at DESC, id DESC');
    return rows.map(Group.fromMap).toList();
  }

  Future<Group?> getGroupById(int id) async {
    final db = await database;
    final rows = await db.query(
      'groups',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Group.fromMap(rows.first);
  }

  Future<int> deleteGroup(int id) async {
    final db = await database;
    return db.delete('groups', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> insertMember(Member member) async {
    final db = await database;
    return db.insert('members', member.toMap());
  }

  Future<List<Member>> getMembersByGroup(int groupId) async {
    final db = await database;
    final rows = await db.query(
      'members',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'id ASC',
    );
    return rows.map(Member.fromMap).toList();
  }

  Future<int> deleteMember(int id) async {
    final db = await database;
    return db.delete('members', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> insertExpenseWithSplits(
    Expense expense,
    List<ExpenseSplit> splits,
  ) async {
    final db = await database;
    return db.transaction((txn) async {
      final expenseId = await txn.insert('expenses', expense.toMap());
      for (final split in splits) {
        await txn.insert(
          'expense_splits',
          split.copyWith(expenseId: expenseId).toMap(),
        );
      }
      return expenseId;
    });
  }

  Future<List<Expense>> getExpensesByGroup(int groupId) async {
    final db = await database;
    final rows = await db.query(
      'expenses',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(Expense.fromMap).toList();
  }

  Future<List<ExpenseSplit>> getSplitsByExpense(int expenseId) async {
    final db = await database;
    final rows = await db.query(
      'expense_splits',
      where: 'expense_id = ?',
      whereArgs: [expenseId],
      orderBy: 'id ASC',
    );
    return rows.map(ExpenseSplit.fromMap).toList();
  }

  Future<List<ExpenseSplit>> getSplitsByGroup(int groupId) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT es.*
      FROM expense_splits es
      INNER JOIN expenses e ON e.id = es.expense_id
      WHERE e.group_id = ?
      ORDER BY es.expense_id ASC, es.id ASC
      ''',
      [groupId],
    );
    return rows.map(ExpenseSplit.fromMap).toList();
  }

  Future<int> deleteExpense(int id) async {
    final db = await database;
    return db.delete('expenses', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> insertSettlement({
    required int groupId,
    required int fromMemberId,
    required int toMemberId,
    required double amount,
    DateTime? date,
    String? title,
  }) async {
    final settlementExpense = Expense(
      groupId: groupId,
      payerId: fromMemberId,
      title: title ?? 'Borç Ödemesi',
      totalAmount: amount,
      category: ExpenseCategories.settlement,
      date: date ?? DateTime.now(),
      isSettlement: true,
    );

    final settlementSplit = ExpenseSplit(
      expenseId: 0,
      memberId: toMemberId,
      shareAmount: amount,
    );

    return insertExpenseWithSplits(settlementExpense, [settlementSplit]);
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
