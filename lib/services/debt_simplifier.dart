import 'dart:math' as math;

import '../models/expense.dart';
import '../models/expense_split.dart';
import '../models/member.dart';
import '../models/shared_group.dart';

class DebtTransfer {
  const DebtTransfer({
    required this.fromMember,
    required this.toMember,
    required this.amount,
  });

  final Member fromMember;
  final Member toMember;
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
      'DebtTransfer(${fromMember.name} -> ${toMember.name}: ${amount.toStringAsFixed(2)})';
}

class DebtSummary {
  const DebtSummary({
    required this.netBalances,
    required this.netBalancesByMemberId,
    required this.transfers,
  });

  final Map<Member, double> netBalances;
  final Map<int, double> netBalancesByMemberId;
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

  /// Ortak v2.0 için UUID tabanlı üyeler, harcamalar ve paylar üzerinde
  /// aynı kuruş tabanlı Greedy Net Balance motorunu çalıştırır.
  static SharedDebtSummary simplifyShared({
    required List<SharedGroupMember> members,
    required List<SharedExpense> expenses,
    required List<SharedExpenseSplit> splits,
  }) {
    final balanceKurus = <String, int>{for (final m in members) m.id: 0};

    for (final expense in expenses) {
      if (balanceKurus.containsKey(expense.payerMemberId)) {
        balanceKurus[expense.payerMemberId] =
            balanceKurus[expense.payerMemberId]! + toKurus(expense.totalAmount);
      }
    }

    for (final split in splits) {
      if (balanceKurus.containsKey(split.memberId)) {
        balanceKurus[split.memberId] =
            balanceKurus[split.memberId]! - toKurus(split.shareAmount);
      }
    }

    final netBalances = <SharedGroupMember, double>{};
    final netBalancesByMemberId = <String, double>{};
    final netBalancesKurusByMemberId = <String, int>{};
    final creditors = <_SharedBalanceEntry>[];
    final debtors = <_SharedBalanceEntry>[];

    for (final member in members) {
      final kurus = balanceKurus[member.id] ?? 0;
      final amount = kurus == 0 ? 0.0 : fromKurus(kurus);
      netBalances[member] = amount;
      netBalancesByMemberId[member.id] = amount;
      netBalancesKurusByMemberId[member.id] = kurus;

      if (kurus > 0) {
        creditors.add(_SharedBalanceEntry(member: member, kurus: kurus));
      } else if (kurus < 0) {
        debtors.add(_SharedBalanceEntry(member: member, kurus: -kurus));
      }
    }

    creditors.sort((a, b) {
      final diff = b.kurus.compareTo(a.kurus);
      return diff != 0 ? diff : a.member.id.compareTo(b.member.id);
    });
    debtors.sort((a, b) {
      final diff = b.kurus.compareTo(a.kurus);
      return diff != 0 ? diff : a.member.id.compareTo(b.member.id);
    });

    final transfers = <SharedDebtTransfer>[];
    var ci = 0;
    var di = 0;
    while (ci < creditors.length && di < debtors.length) {
      final creditor = creditors[ci];
      final debtor = debtors[di];
      final transferKurus = math.min(creditor.kurus, debtor.kurus);
      if (transferKurus >= 1) {
        transfers.add(
          SharedDebtTransfer(
            fromMember: debtor.member,
            toMember: creditor.member,
            amount: fromKurus(transferKurus),
          ),
        );
      }
      creditor.kurus -= transferKurus;
      debtor.kurus -= transferKurus;
      if (creditor.kurus == 0) ci++;
      if (debtor.kurus == 0) di++;
    }

    return SharedDebtSummary(
      netBalances: netBalances,
      netBalancesByMemberId: netBalancesByMemberId,
      netBalancesKurusByMemberId: netBalancesKurusByMemberId,
      transfers: transfers,
    );
  }

  /// Greedy Net Balance algoritması ile kişi bazlı net bakiyeleri ve
  /// en az sayıda borç kapatma transfer önerisini hesaplar.
  ///
  /// Tüm hesaplamalar kuruş (int) üzerinden yapılır; yuvarlama artıkları
  /// nedeniyle sonsuz döngü oluşması imkansızdır ve işlem en fazla N-1
  /// transferde sonlanır.
  static DebtSummary simplify({
    required List<Member> members,
    required List<Expense> expenses,
    required List<ExpenseSplit> splits,
  }) {
    final balanceKurusById = <int, int>{};
    final memberById = <int, Member>{};

    for (final member in members) {
      final id = member.id;
      if (id != null) {
        memberById[id] = member;
        balanceKurusById[id] = 0;
      }
    }

    for (final expense in expenses) {
      if (balanceKurusById.containsKey(expense.payerId)) {
        balanceKurusById[expense.payerId] =
            balanceKurusById[expense.payerId]! + toKurus(expense.totalAmount);
      }
    }

    for (final split in splits) {
      if (balanceKurusById.containsKey(split.memberId)) {
        balanceKurusById[split.memberId] =
            balanceKurusById[split.memberId]! - toKurus(split.shareAmount);
      }
    }

    final netBalances = <Member, double>{};
    final netBalancesByMemberId = <int, double>{};
    final creditors = <_BalanceEntry>[];
    final debtors = <_BalanceEntry>[];

    for (final member in members) {
      final id = member.id;
      if (id == null) continue;
      final kurus = balanceKurusById[id] ?? 0;
      final amount = kurus == 0 ? 0.0 : fromKurus(kurus);
      netBalances[member] = amount;
      netBalancesByMemberId[id] = amount;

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

      if (creditor.kurus == 0) {
        creditorIndex++;
      }
      if (debtor.kurus == 0) {
        debtorIndex++;
      }
    }

    return DebtSummary(
      netBalances: netBalances,
      netBalancesByMemberId: netBalancesByMemberId,
      transfers: transfers,
    );
  }

  static int _compareEntriesDesc(_BalanceEntry a, _BalanceEntry b) {
    final amountDiff = b.kurus.compareTo(a.kurus);
    if (amountDiff != 0) return amountDiff;
    return (a.member.id ?? 0).compareTo(b.member.id ?? 0);
  }
}

class _BalanceEntry {
  _BalanceEntry({required this.member, required this.kurus});

  final Member member;
  int kurus;
}

class SharedDebtTransfer {
  const SharedDebtTransfer({
    required this.fromMember,
    required this.toMember,
    required this.amount,
  });

  final SharedGroupMember fromMember;
  final SharedGroupMember toMember;
  final double amount;
}

class SharedDebtSummary {
  const SharedDebtSummary({
    required this.netBalances,
    required this.netBalancesByMemberId,
    required this.netBalancesKurusByMemberId,
    required this.transfers,
  });

  final Map<SharedGroupMember, double> netBalances;
  final Map<String, double> netBalancesByMemberId;
  final Map<String, int> netBalancesKurusByMemberId;
  final List<SharedDebtTransfer> transfers;
}

class _SharedBalanceEntry {
  _SharedBalanceEntry({required this.member, required this.kurus});

  final SharedGroupMember member;
  int kurus;
}
