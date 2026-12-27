import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:harcama_bolusturme/services/member_statement_calculator.dart';

void main() {
  group('MemberStatementCalculator [N1]', () {
    test('coklu harcama, ozel/yuzde bolusum, kismi odeme ve iptal edilmis kayitta net bakiye kurusuna kadar eslesir', () {
      final t0 = DateTime(2026, 12, 1, 10);
      final ali = SharedGroupMember(
        id: 'm1',
        groupId: 'g1',
        userId: 'u1',
        displayName: 'Ali',
        joinedAt: t0,
      );
      final ayse = SharedGroupMember(
        id: 'm2',
        groupId: 'g1',
        userId: 'u2',
        displayName: 'Ayşe',
        joinedAt: t0,
      );
      final guest = SharedGroupMember(
        id: 'm3',
        groupId: 'g1',
        displayName: 'Can',
        isGuest: true,
        joinedAt: t0,
      );
      final members = [ali, ayse, guest];

      final expenses = [
        // 1) Eşit bölüşüm (100,00 TL -> 33,34 / 33,33 / 33,33) — Ali öder
        SharedExpense(
          id: 'e1',
          groupId: 'g1',
          payerMemberId: ali.id,
          title: 'Market',
          totalAmount: 100.00,
          category: 'Market',
          splitType: SplitType.equal,
          date: t0,
          createdAt: t0,
        ),
        // 2) Özel bölüşüm (120,55 TL) — Ayşe öder
        SharedExpense(
          id: 'e2',
          groupId: 'g1',
          payerMemberId: ayse.id,
          title: 'Akşam Yemeği',
          totalAmount: 120.55,
          category: 'Yemek',
          splitType: SplitType.custom,
          date: t0.add(const Duration(hours: 2)),
          createdAt: t0.add(const Duration(hours: 2)),
        ),
        // 3) Yüzde bölüşüm (200,00 TL: 50/30/20) — Can öder
        SharedExpense(
          id: 'e3',
          groupId: 'g1',
          payerMemberId: guest.id,
          title: 'Taksi',
          totalAmount: 200.00,
          category: 'Ulaşım',
          splitType: SplitType.percent,
          date: t0.add(const Duration(hours: 4)),
          createdAt: t0.add(const Duration(hours: 4)),
        ),
        // 4) Kısmi ödeme (15,25 TL) — Ali -> Ayşe
        SharedExpense(
          id: 'e4',
          groupId: 'g1',
          payerMemberId: ali.id,
          title: 'Kısmi Borç Ödemesi',
          totalAmount: 15.25,
          category: 'Mahsuplaşma',
          splitType: SplitType.custom,
          date: t0.add(const Duration(hours: 6)),
          createdAt: t0.add(const Duration(hours: 6)),
          isSettlement: true,
        ),
        // 5) İptal edilmiş harcama — ekstreye ve bakiyeye DAHİL EDİLMEMELİ
        SharedExpense(
          id: 'e5',
          groupId: 'g1',
          payerMemberId: ali.id,
          title: 'İptal Edilen Fiş',
          totalAmount: 999.99,
          category: 'Diğer',
          splitType: SplitType.equal,
          date: t0.add(const Duration(hours: 8)),
          createdAt: t0.add(const Duration(hours: 8)),
          deletedAt: t0.add(const Duration(hours: 9)),
          deletedBy: 'u1',
        ),
      ];

      final splits = [
        // e1
        SharedExpenseSplit(
          id: 's1',
          expenseId: 'e1',
          memberId: ali.id,
          shareAmount: 33.34,
        ),
        SharedExpenseSplit(
          id: 's2',
          expenseId: 'e1',
          memberId: ayse.id,
          shareAmount: 33.33,
        ),
        SharedExpenseSplit(
          id: 's3',
          expenseId: 'e1',
          memberId: guest.id,
          shareAmount: 33.33,
        ),
        // e2
        SharedExpenseSplit(
          id: 's4',
          expenseId: 'e2',
          memberId: ali.id,
          shareAmount: 50.25,
        ),
        SharedExpenseSplit(
          id: 's5',
          expenseId: 'e2',
          memberId: ayse.id,
          shareAmount: 20.30,
        ),
        SharedExpenseSplit(
          id: 's6',
          expenseId: 'e2',
          memberId: guest.id,
          shareAmount: 50.00,
        ),
        // e3
        SharedExpenseSplit(
          id: 's7',
          expenseId: 'e3',
          memberId: ali.id,
          shareAmount: 100.00,
          sharePercent: 50,
        ),
        SharedExpenseSplit(
          id: 's8',
          expenseId: 'e3',
          memberId: ayse.id,
          shareAmount: 60.00,
          sharePercent: 30,
        ),
        SharedExpenseSplit(
          id: 's9',
          expenseId: 'e3',
          memberId: guest.id,
          shareAmount: 40.00,
          sharePercent: 20,
        ),
        // e4 (mahsuplaşma Ali -> Ayşe: 15,25)
        SharedExpenseSplit(
          id: 's10',
          expenseId: 'e4',
          memberId: ayse.id,
          shareAmount: 15.25,
        ),
        // e5 (silinmiş)
        SharedExpenseSplit(
          id: 's11',
          expenseId: 'e5',
          memberId: ali.id,
          shareAmount: 333.33,
        ),
        SharedExpenseSplit(
          id: 's12',
          expenseId: 'e5',
          memberId: ayse.id,
          shareAmount: 333.33,
        ),
        SharedExpenseSplit(
          id: 's13',
          expenseId: 'e5',
          memberId: guest.id,
          shareAmount: 333.33,
        ),
      ];

      final summary = DebtSimplifier.simplify(
        members: members,
        expenses: expenses,
        splits: splits,
      );

      var totalNetAcrossMembers = 0;
      for (final member in members) {
        final statement = MemberStatementCalculator.build(
          member: member,
          members: members,
          expenses: expenses,
          splits: splits,
        );

        final expectedKurus = summary.netBalancesKurusByMemberId[member.id]!;
        expect(statement.netBalanceKurus, expectedKurus);
        expect(statement.entriesDeltaSumKurus, expectedKurus);
        expect(statement.entries.last.runningBalanceKurus, expectedKurus);
        expect(
          statement.entries.any((e) => e.expenseId == 'e5'),
          isFalse,
          reason: 'İptal edilmiş harcama ekstreye girmemeli',
        );
        totalNetAcrossMembers += statement.netBalanceKurus;
      }
      expect(totalNetAcrossMembers, 0);
    });
  });
}
