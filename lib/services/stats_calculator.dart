import '../models/expense.dart';
import '../models/member.dart';

class CategoryStat {
  const CategoryStat({
    required this.category,
    required this.amount,
    required this.percentage,
  });

  final String category;
  final double amount;
  final double percentage;
}

class MemberPaymentStat {
  const MemberPaymentStat({required this.member, required this.totalPaid});

  final Member member;
  final double totalPaid;
}

class GroupStats {
  const GroupStats({
    required this.totalExpense,
    required this.expenseCount,
    required this.averageExpense,
    required this.categoryStats,
    required this.memberPaymentStats,
  });

  final double totalExpense;
  final int expenseCount;
  final double averageExpense;
  final List<CategoryStat> categoryStats;
  final List<MemberPaymentStat> memberPaymentStats;
}

class StatsCalculator {
  const StatsCalculator._();

  static GroupStats calculate({
    required List<Member> members,
    required List<Expense> expenses,
  }) {
    final regularExpenses = expenses.where((e) => !e.isSettlement).toList();
    final expenseCount = regularExpenses.length;

    if (expenseCount == 0) {
      return GroupStats(
        totalExpense: 0,
        expenseCount: 0,
        averageExpense: 0,
        categoryStats: const [],
        memberPaymentStats: members
            .map((m) => MemberPaymentStat(member: m, totalPaid: 0))
            .toList(),
      );
    }

    var totalKurus = 0;
    final categoryKurus = <String, int>{};
    final memberPaidKurus = <int, int>{
      for (final member in members)
        if (member.id != null) member.id!: 0,
    };

    for (final expense in regularExpenses) {
      final kurus = (expense.totalAmount * 100).round();
      totalKurus += kurus;
      categoryKurus[expense.category] =
          (categoryKurus[expense.category] ?? 0) + kurus;
      if (memberPaidKurus.containsKey(expense.payerId)) {
        memberPaidKurus[expense.payerId] =
            memberPaidKurus[expense.payerId]! + kurus;
      }
    }

    final totalExpense = totalKurus / 100.0;
    final averageExpense = totalExpense / expenseCount;

    final categoryEntries = categoryKurus.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final categoryStats = categoryEntries.map((entry) {
      final amount = entry.value / 100.0;
      final percentage = totalKurus == 0
          ? 0.0
          : (entry.value / totalKurus) * 100;
      return CategoryStat(
        category: entry.key,
        amount: amount,
        percentage: percentage,
      );
    }).toList();

    final memberStats = members.map((member) {
      final kurus = member.id == null ? 0 : (memberPaidKurus[member.id!] ?? 0);
      return MemberPaymentStat(member: member, totalPaid: kurus / 100.0);
    }).toList()..sort((a, b) => b.totalPaid.compareTo(a.totalPaid));

    return GroupStats(
      totalExpense: totalExpense,
      expenseCount: expenseCount,
      averageExpense: averageExpense,
      categoryStats: categoryStats,
      memberPaymentStats: memberStats,
    );
  }
}
