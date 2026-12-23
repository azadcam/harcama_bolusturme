import 'dart:math' as math;

import '../models/expense.dart';
import '../models/expense_split.dart';
import '../models/member.dart';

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
        (other.amount - amount).abs() < 0.001;
  }

  @override
  int get hashCode => Object.hash(fromMember, toMember, (amount * 100).round());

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
      final amount = fromKurus(kurus);
      netBalances[member] = amount == 0 ? 0.0 : amount;
      netBalancesByMemberId[id] = amount == 0 ? 0.0 : amount;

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
