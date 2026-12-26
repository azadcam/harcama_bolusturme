import 'dart:math' as math;

import '../models/shared_group.dart';

class DebtTransfer {
  const DebtTransfer({
    required this.fromMember,
    required this.toMember,
    required this.amount,
  });

  final SharedGroupMember fromMember;
  final SharedGroupMember toMember;
  final double amount;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DebtTransfer &&
        other.fromMember == fromMember &&
        other.toMember == toMember &&
        DebtSimplifier.toKurus(other.amount) == DebtSimplifier.toKurus(amount);
  }

  @override
  int get hashCode =>
      Object.hash(fromMember, toMember, DebtSimplifier.toKurus(amount));

  @override
  String toString() =>
      'DebtTransfer(${fromMember.displayName} -> ${toMember.displayName}: ${amount.toStringAsFixed(2)})';
}

class DebtSummary {
  const DebtSummary({
    required this.netBalances,
    required this.netBalancesByMemberId,
    required this.netBalancesKurusByMemberId,
    required this.transfers,
  });

  final Map<SharedGroupMember, double> netBalances;
  final Map<String, double> netBalancesByMemberId;
  final Map<String, int> netBalancesKurusByMemberId;
  final List<DebtTransfer> transfers;
}

class DebtSimplifier {
  const DebtSimplifier._();

  static int toKurus(double amount) => (amount * 100).round();

  static double fromKurus(int kurus) => kurus / 100.0;

  static int toBasisPoints(double percent) => (percent * 100).round();

  /// Verilen tutarı kuruş bazlı olarak katılımcılara eşit dağıtır.
  /// Artık kuruşlar ilk katılımcılardan başlayarak +1 kuruş olarak eklenir;
  /// böylece payların toplamı her zaman toplam tutara tam eşit olur.
  static List<double> splitEqually(double totalAmount, int participantCount) {
    if (participantCount <= 0) {
      throw ArgumentError.value(
        participantCount,
        'participantCount',
        'Katılımcı sayısı 0’dan büyük olmalıdır.',
      );
    }

    final totalKurus = toKurus(totalAmount);
    final baseShare = totalKurus ~/ participantCount;
    final remainder = totalKurus % participantCount;

    return List<double>.generate(participantCount, (index) {
      final shareKurus = baseShare + (index < remainder ? 1 : 0);
      return fromKurus(shareKurus);
    });
  }

  /// Verilen tutarı yüzde listesine göre kuruş bazlı dağıtır.
  /// Yüzdelerin toplamı baz puan (100.00% = 10000) cinsinden tam 10000 olmalıdır.
  /// Yuvarlama artığı en yüksek paya eklenerek toplamın tutara tam eşit olması sağlanır.
  static List<double> splitByPercentages(
    double totalAmount,
    List<double> percentages,
  ) {
    if (percentages.isEmpty) {
      throw ArgumentError.value(
        percentages,
        'percentages',
        'En az bir katılımcı yüzdesi girilmelidir.',
      );
    }

    var percentBpSum = 0;
    final percentBps = <int>[];
    for (final p in percentages) {
      if (p < 0 || !p.isFinite) {
        throw ArgumentError.value(
          p,
          'percentages',
          'Yüzde değerleri negatif olamaz.',
        );
      }
      final bp = toBasisPoints(p);
      percentBps.add(bp);
      percentBpSum += bp;
    }
    if (percentBpSum != 10000) {
      throw ArgumentError(
        'Yüzdelerin toplamı %100 olmalıdır (girilen: %${(percentBpSum / 100).toStringAsFixed(2)}).',
      );
    }

    final totalKurus = toKurus(totalAmount);
    final kurusShares = <int>[];
    var assignedKurus = 0;
    var maxIndex = 0;

    for (var i = 0; i < percentBps.length; i++) {
      final shareKurus = (totalKurus * percentBps[i] / 10000).round();
      kurusShares.add(shareKurus);
      assignedKurus += shareKurus;
      if (percentBps[i] > percentBps[maxIndex]) {
        maxIndex = i;
      }
    }

    final diff = totalKurus - assignedKurus;
    kurusShares[maxIndex] += diff;

    return kurusShares.map(fromKurus).toList();
  }

  /// Kuruş (`int`) tabanlı Greedy Net Balance borç sadeleştirme motoru.
  /// Yuvarlama artıkları nedeniyle sonsuz döngü oluşması imkansızdır ve işlem
  /// en fazla N-1 transferde sonlanır.
  static DebtSummary simplify({
    required List<SharedGroupMember> members,
    required List<SharedExpense> expenses,
    required List<SharedExpenseSplit> splits,
  }) {
    final balanceKurus = <String, int>{for (final m in members) m.id: 0};
    final activeExpenses = expenses.where((e) => !e.isDeleted).toList();
    final activeExpenseIds = activeExpenses.map((e) => e.id).toSet();

    for (final expense in activeExpenses) {
      if (balanceKurus.containsKey(expense.payerMemberId)) {
        balanceKurus[expense.payerMemberId] =
            balanceKurus[expense.payerMemberId]! + toKurus(expense.totalAmount);
      }
    }

    for (final split in splits) {
      if (!activeExpenseIds.contains(split.expenseId)) continue;
      if (balanceKurus.containsKey(split.memberId)) {
        balanceKurus[split.memberId] =
            balanceKurus[split.memberId]! - toKurus(split.shareAmount);
      }
    }

    final netBalances = <SharedGroupMember, double>{};
    final netBalancesByMemberId = <String, double>{};
    final netBalancesKurusByMemberId = <String, int>{};
    final creditors = <_BalanceEntry>[];
    final debtors = <_BalanceEntry>[];

    for (final member in members) {
      final kurus = balanceKurus[member.id] ?? 0;
      final amount = kurus == 0 ? 0.0 : fromKurus(kurus);
      netBalances[member] = amount;
      netBalancesByMemberId[member.id] = amount;
      netBalancesKurusByMemberId[member.id] = kurus;

      if (kurus > 0) {
        creditors.add(_BalanceEntry(member: member, kurus: kurus));
      } else if (kurus < 0) {
        debtors.add(_BalanceEntry(member: member, kurus: -kurus));
      }
    }

    creditors.sort(_compareEntriesDesc);
    debtors.sort(_compareEntriesDesc);

    final transfers = <DebtTransfer>[];
    var creditorIndex = 0;
    var debtorIndex = 0;
    while (creditorIndex < creditors.length && debtorIndex < debtors.length) {
      final creditor = creditors[creditorIndex];
      final debtor = debtors[debtorIndex];
      final transferKurus = math.min(creditor.kurus, debtor.kurus);
      if (transferKurus >= 1) {
        transfers.add(
          DebtTransfer(
            fromMember: debtor.member,
            toMember: creditor.member,
            amount: fromKurus(transferKurus),
          ),
        );
      }
      creditor.kurus -= transferKurus;
      debtor.kurus -= transferKurus;
      if (creditor.kurus == 0) creditorIndex++;
      if (debtor.kurus == 0) debtorIndex++;
    }

    return DebtSummary(
      netBalances: netBalances,
      netBalancesByMemberId: netBalancesByMemberId,
      netBalancesKurusByMemberId: netBalancesKurusByMemberId,
      transfers: transfers,
    );
  }

  static int _compareEntriesDesc(_BalanceEntry a, _BalanceEntry b) {
    final diff = b.kurus.compareTo(a.kurus);
    return diff != 0 ? diff : a.member.id.compareTo(b.member.id);
  }
}

class _BalanceEntry {
  _BalanceEntry({required this.member, required this.kurus});

  final SharedGroupMember member;
  int kurus;
}
