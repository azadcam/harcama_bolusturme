import '../models/shared_group.dart';
import 'debt_simplifier.dart';

enum StatementEntryType {
  expensePaid,
  expenseShare,
  settlementSent,
  settlementReceived,
}

class MemberStatementEntry {
  const MemberStatementEntry({
    required this.expenseId,
    required this.title,
    required this.category,
    required this.date,
    required this.type,
    required this.deltaKurus,
    required this.runningBalanceKurus,
    this.counterpartyMemberId,
  });

  final String expenseId;
  final String title;
  final String category;
  final DateTime date;
  final StatementEntryType type;

  /// `+` değerler alacak yönlü (ödediği harcama / yaptığı ödeme),
  /// `-` değerler borç yönlü (kendi payı / aldığı ödeme).
  final int deltaKurus;
  final int runningBalanceKurus;
  final String? counterpartyMemberId;

  int get absoluteKurus => deltaKurus.abs();
}

class MemberStatement {
  const MemberStatement({
    required this.member,
    required this.entries,
    required this.totalPaidKurus,
    required this.totalShareKurus,
    required this.totalSettlementSentKurus,
    required this.totalSettlementReceivedKurus,
    required this.netBalanceKurus,
    required this.relatedTransfers,
    required this.allGroupTransfers,
    required this.groupNetBalancesKurus,
  });

  final SharedGroupMember member;
  final List<MemberStatementEntry> entries;
  final int totalPaidKurus;
  final int totalShareKurus;
  final int totalSettlementSentKurus;
  final int totalSettlementReceivedKurus;
  final int netBalanceKurus;
  final List<DebtTransfer> relatedTransfers;
  final List<DebtTransfer> allGroupTransfers;
  final Map<String, int> groupNetBalancesKurus;

  int get entriesDeltaSumKurus =>
      entries.fold<int>(0, (sum, entry) => sum + entry.deltaKurus);
}

class _RawEntry {
  const _RawEntry({
    required this.expenseId,
    required this.title,
    required this.category,
    required this.date,
    required this.createdAt,
    required this.type,
    required this.deltaKurus,
    this.counterpartyMemberId,
  });

  final String expenseId;
  final String title;
  final String category;
  final DateTime date;
  final DateTime createdAt;
  final StatementEntryType type;
  final int deltaKurus;
  final String? counterpartyMemberId;
}

class MemberStatementCalculator {
  const MemberStatementCalculator._();

  static MemberStatement build({
    required SharedGroupMember member,
    required List<SharedGroupMember> members,
    required List<SharedExpense> expenses,
    required List<SharedExpenseSplit> splits,
  }) {
    final activeExpenses = expenses.where((e) => !e.isDeleted).toList();
    final splitsByExpenseId = <String, List<SharedExpenseSplit>>{};
    for (final split in splits) {
      splitsByExpenseId.putIfAbsent(split.expenseId, () => []).add(split);
    }

    final rawEntries = <_RawEntry>[];
    var totalPaidKurus = 0;
    var totalShareKurus = 0;
    var totalSettlementSentKurus = 0;
    var totalSettlementReceivedKurus = 0;

    for (final expense in activeExpenses) {
      final expenseSplits = splitsByExpenseId[expense.id] ?? const [];
      if (!expense.isSettlement) {
        if (expense.payerMemberId == member.id) {
          final paidKurus = DebtSimplifier.toKurus(expense.totalAmount);
          if (paidKurus != 0) {
            totalPaidKurus += paidKurus;
            rawEntries.add(
              _RawEntry(
                expenseId: expense.id,
                title: expense.title,
                category: expense.category,
                date: expense.date,
                createdAt: expense.createdAt,
                type: StatementEntryType.expensePaid,
                deltaKurus: paidKurus,
              ),
            );
          }
        }
        for (final split in expenseSplits) {
          if (split.memberId != member.id) continue;
          final shareKurus = DebtSimplifier.toKurus(split.shareAmount);
          if (shareKurus == 0) continue;
          totalShareKurus += shareKurus;
          rawEntries.add(
            _RawEntry(
              expenseId: expense.id,
              title: expense.title,
              category: expense.category,
              date: expense.date,
              createdAt: expense.createdAt,
              type: StatementEntryType.expenseShare,
              deltaKurus: -shareKurus,
            ),
          );
        }
      } else {
        if (expense.payerMemberId == member.id) {
          final sentKurus = DebtSimplifier.toKurus(expense.totalAmount);
          if (sentKurus != 0) {
            totalSettlementSentKurus += sentKurus;
            rawEntries.add(
              _RawEntry(
                expenseId: expense.id,
                title: expense.title,
                category: expense.category,
                date: expense.date,
                createdAt: expense.createdAt,
                type: StatementEntryType.settlementSent,
                deltaKurus: sentKurus,
                counterpartyMemberId: expenseSplits.isNotEmpty
                    ? expenseSplits.first.memberId
                    : null,
              ),
            );
          }
        }
        for (final split in expenseSplits) {
          if (split.memberId != member.id) continue;
          final receivedKurus = DebtSimplifier.toKurus(split.shareAmount);
          if (receivedKurus == 0) continue;
          totalSettlementReceivedKurus += receivedKurus;
          rawEntries.add(
            _RawEntry(
              expenseId: expense.id,
              title: expense.title,
              category: expense.category,
              date: expense.date,
              createdAt: expense.createdAt,
              type: StatementEntryType.settlementReceived,
              deltaKurus: -receivedKurus,
              counterpartyMemberId: expense.payerMemberId,
            ),
          );
        }
      }
    }

    rawEntries.sort((a, b) {
      final dateCmp = a.date.compareTo(b.date);
      if (dateCmp != 0) return dateCmp;
      final createdCmp = a.createdAt.compareTo(b.createdAt);
      if (createdCmp != 0) return createdCmp;
      final idCmp = a.expenseId.compareTo(b.expenseId);
      if (idCmp != 0) return idCmp;
      return a.type.index.compareTo(b.type.index);
    });

    final entries = <MemberStatementEntry>[];
    var runningBalanceKurus = 0;
    for (final raw in rawEntries) {
      runningBalanceKurus += raw.deltaKurus;
      entries.add(
        MemberStatementEntry(
          expenseId: raw.expenseId,
          title: raw.title,
          category: raw.category,
          date: raw.date,
          type: raw.type,
          deltaKurus: raw.deltaKurus,
          runningBalanceKurus: runningBalanceKurus,
          counterpartyMemberId: raw.counterpartyMemberId,
        ),
      );
    }

    final summary = DebtSimplifier.simplify(
      members: members,
      expenses: activeExpenses,
      splits: splits,
    );
    final relatedTransfers = summary.transfers
        .where(
          (t) => t.fromMember.id == member.id || t.toMember.id == member.id,
        )
        .toList();

    return MemberStatement(
      member: member,
      entries: entries,
      totalPaidKurus: totalPaidKurus,
      totalShareKurus: totalShareKurus,
      totalSettlementSentKurus: totalSettlementSentKurus,
      totalSettlementReceivedKurus: totalSettlementReceivedKurus,
      netBalanceKurus:
          totalPaidKurus -
          totalShareKurus +
          totalSettlementSentKurus -
          totalSettlementReceivedKurus,
      relatedTransfers: relatedTransfers,
      allGroupTransfers: summary.transfers,
      groupNetBalancesKurus: summary.netBalancesKurusByMemberId,
    );
  }
}
