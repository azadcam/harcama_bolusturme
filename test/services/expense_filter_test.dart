import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/services/expense_filter.dart';

void main() {
  final expenses = [
    SharedExpense(
      id: 'e1',
      groupId: 'g1',
      payerMemberId: 'm1',
      title: 'İnternet Faturası',
      totalAmount: 450.00,
      category: 'Fatura',
      date: DateTime(2026, 12, 1, 14, 30),
      createdAt: DateTime(2026, 12, 1),
    ),
    SharedExpense(
      id: 'e2',
      groupId: 'g1',
      payerMemberId: 'm2',
      title: 'Akşam Yemeği',
      totalAmount: 1200.50,
      category: 'Yemek',
      date: DateTime(2026, 12, 10, 20, 0),
      paymentNote: 'Şişli Ocakbaşı fişi',
      createdAt: DateTime(2026, 12, 10),
    ),
    SharedExpense(
      id: 'e3',
      groupId: 'g1',
      payerMemberId: 'm3',
      title: 'Işık Market Alışverişi',
      totalAmount: 300.25,
      category: 'Market',
      date: DateTime(2026, 12, 20, 9, 15),
      createdAt: DateTime(2026, 12, 20),
    ),
    SharedExpense(
      id: 'e4',
      groupId: 'g1',
      payerMemberId: 'm1',
      title: 'Öğle Çorbası',
      totalAmount: 150.00,
      category: 'Yemek',
      date: DateTime(2026, 12, 25, 12, 0),
      createdAt: DateTime(2026, 12, 25),
    ),
  ];

  final splits = [
    const SharedExpenseSplit(
      id: 's1',
      expenseId: 'e1',
      memberId: 'm1',
      shareAmount: 225.00,
    ),
    const SharedExpenseSplit(
      id: 's2',
      expenseId: 'e1',
      memberId: 'm2',
      shareAmount: 225.00,
    ),
    const SharedExpenseSplit(
      id: 's3',
      expenseId: 'e2',
      memberId: 'm2',
      shareAmount: 600.25,
    ),
    const SharedExpenseSplit(
      id: 's4',
      expenseId: 'e2',
      memberId: 'm3',
      shareAmount: 600.25,
    ),
    const SharedExpenseSplit(
      id: 's5',
      expenseId: 'e3',
      memberId: 'm3',
      shareAmount: 300.25,
    ),
    const SharedExpenseSplit(
      id: 's6',
      expenseId: 'e4',
      memberId: 'm1',
      shareAmount: 150.00,
    ),
  ];

  group('ExpenseFilter [F22]', () {
    test('bos kriter tum harcamalari degistirmeden dondurur', () {
      final result = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: ExpenseFilterCriteria.empty,
      );
      expect(result.map((e) => e.id).toList(), ['e1', 'e2', 'e3', 'e4']);
      expect(ExpenseFilterCriteria.empty.activeFilterCount, 0);
      expect(ExpenseFilterCriteria.empty.isEmpty, isTrue);
    });

    test('Turkce buyuk/kucuk harf duyarsiz baslik ve not aramasi yapar', () {
      expect(
        ExpenseFilter.normalizeTurkish('İSTANBUL IŞIK ŞĞÜÖÇ'),
        'istanbul ışık şğüöç',
      );

      final internet = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: const ExpenseFilterCriteria(query: 'internet'),
      );
      expect(internet.map((e) => e.id).toList(), ['e1']);

      final isik = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: const ExpenseFilterCriteria(query: 'ışık'),
      );
      expect(isik.map((e) => e.id).toList(), ['e3']);

      final noteMatch = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: const ExpenseFilterCriteria(query: 'şişli ocakbaşı'),
      );
      expect(noteMatch.map((e) => e.id).toList(), ['e2']);

      final soup = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: const ExpenseFilterCriteria(query: 'öğle çorba'),
      );
      expect(soup.map((e) => e.id).toList(), ['e4']);
    });

    test('kisi filtresi hem odeyeni hem katilimciyi eslestirir', () {
      final forM2 = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: const ExpenseFilterCriteria(memberId: 'm2'),
      );
      // m2: e1 katılımcı, e2 ödeyen+katılımcı
      expect(forM2.map((e) => e.id).toList(), ['e1', 'e2']);

      final forM1 = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: const ExpenseFilterCriteria(memberId: 'm1'),
      );
      expect(forM1.map((e) => e.id).toList(), ['e1', 'e4']);
    });

    test('kategori, tarih araligi ve kurus bazli tutar araligi filtreler', () {
      final byCategory = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: const ExpenseFilterCriteria(category: 'Yemek'),
      );
      expect(byCategory.map((e) => e.id).toList(), ['e2', 'e4']);

      final byDate = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: ExpenseFilterCriteria(
          startDate: DateTime(2026, 12, 10, 23, 59),
          endDate: DateTime(2026, 12, 20, 0, 1),
        ),
      );
      expect(byDate.map((e) => e.id).toList(), ['e2', 'e3']);

      final byAmount = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: const ExpenseFilterCriteria(
          minAmountKurus: 30025,
          maxAmountKurus: 45000,
        ),
      );
      expect(byAmount.map((e) => e.id).toList(), ['e1', 'e3']);

      final strictExclude = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: const ExpenseFilterCriteria(minAmountKurus: 30026),
      );
      expect(strictExclude.map((e) => e.id).toList(), ['e1', 'e2']);
    });

    test('coklu filtre kombinasyonu ve aktif filtre sayisi dogru calisir', () {
      final criteria = ExpenseFilterCriteria(
        query: 'akşam',
        memberId: 'm3',
        category: 'Yemek',
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 15),
        minAmountKurus: 100000,
        maxAmountKurus: 150000,
      );
      expect(criteria.activeFilterCount, 5);
      expect(criteria.activePanelFilterCount, 4);

      final result = ExpenseFilter.apply(
        expenses: expenses,
        splits: splits,
        criteria: criteria,
      );
      expect(result.map((e) => e.id).toList(), ['e2']);

      final cleared = criteria.copyWith(
        clearMember: true,
        clearCategory: true,
        clearDateRange: true,
        clearAmountRange: true,
        query: '',
      );
      expect(cleared.isEmpty, isTrue);
      expect(cleared.activeFilterCount, 0);
    });
  });
}
