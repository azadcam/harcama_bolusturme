import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';

void main() {
  group('DebtSimplifier property testleri (deterministik Random(42))', () {
    const scenarioCount = 250;
    final baseDate = DateTime(2026, 12, 26);

    test('250 rastgele senaryoda sifir toplam, <= N-1 transfer ve tam kapanma degismezleri korunur', () {
      final random = Random(42);
      var totalExpensesGenerated = 0;
      var totalTransfersVerified = 0;

      for (var scenario = 0; scenario < scenarioCount; scenario++) {
        final memberCount = 2 + random.nextInt(11); // 2..12
        final members = List<SharedGroupMember>.generate(memberCount, (i) {
          final isGuest = random.nextInt(4) == 0;
          return SharedGroupMember(
            id: 's${scenario}_m$i',
            groupId: 'g$scenario',
            userId: isGuest ? null : 's${scenario}_u$i',
            displayName: 'Üye $i',
            isGuest: isGuest,
            joinedAt: baseDate,
          );
        });

        final expenseCount = 1 + random.nextInt(40); // 1..40
        final expenses = <SharedExpense>[];
        final splits = <SharedExpenseSplit>[];
        var splitIdCounter = 0;

        for (var e = 0; e < expenseCount; e++) {
          final expenseId = 's${scenario}_e$e';
          final payer = members[random.nextInt(memberCount)];
          final mode = random.nextInt(
            4,
          ); // 0: equal, 1: custom, 2: percent, 3: settlement
          final totalKurus = 10 + random.nextInt(500000); // 0.10 - 5000.09 TL
          final totalAmount = DebtSimplifier.fromKurus(totalKurus);
          final isSoftDeleted = random.nextInt(10) == 0;
          final createdAt = baseDate.add(Duration(minutes: e));

          if (mode == 3) {
            // Mahsuplaşma: tek alıcı (ödeyenden farklı)
            var recipientIndex = random.nextInt(memberCount - 1);
            if (members[recipientIndex].id == payer.id) {
              recipientIndex = memberCount - 1;
            }
            final recipient = members[recipientIndex];
            expenses.add(
              SharedExpense(
                id: expenseId,
                groupId: 'g$scenario',
                payerMemberId: payer.id,
                title: 'Mahsuplaşma $e',
                totalAmount: totalAmount,
                category: ExpenseCategories.settlement,
                splitType: SplitType.custom,
                date: createdAt,
                isSettlement: true,
                createdBy: payer.userId,
                createdAt: createdAt,
                deletedAt: isSoftDeleted ? createdAt : null,
                deletedBy: isSoftDeleted ? payer.userId : null,
              ),
            );
            splits.add(
              SharedExpenseSplit(
                id: 's${scenario}_sp${splitIdCounter++}',
                expenseId: expenseId,
                memberId: recipient.id,
                shareAmount: totalAmount,
              ),
            );
          } else {
            final shuffled = List<SharedGroupMember>.from(members)
              ..shuffle(random);
            final participantCount = 1 + random.nextInt(memberCount);
            final participants = shuffled.sublist(0, participantCount);

            final List<double> shares;
            final SplitType splitType;
            List<double?> sharePercents = List<double?>.filled(
              participantCount,
              null,
            );

            if (mode == 0) {
              splitType = SplitType.equal;
              shares = DebtSimplifier.splitEqually(
                totalAmount,
                participantCount,
              );
            } else if (mode == 1) {
              splitType = SplitType.custom;
              final kurusShares = _randomPartition(
                random,
                totalKurus,
                participantCount,
              );
              shares = kurusShares.map(DebtSimplifier.fromKurus).toList();
            } else {
              splitType = SplitType.percent;
              final bps = _randomPartition(random, 10000, participantCount);
              final percents = bps.map((bp) => bp / 100.0).toList();
              sharePercents = percents;
              shares = DebtSimplifier.splitByPercentages(totalAmount, percents);
            }

            final splitSumKurus = shares.fold<int>(
              0,
              (sum, share) => sum + DebtSimplifier.toKurus(share),
            );
            expect(
              splitSumKurus,
              totalKurus,
              reason:
                  'Senaryo $scenario harcama $e (${splitType.value}) pay toplamı tutara eşit olmalı',
            );

            expenses.add(
              SharedExpense(
                id: expenseId,
                groupId: 'g$scenario',
                payerMemberId: payer.id,
                title: 'Harcama $e',
                totalAmount: totalAmount,
                category: ExpenseCategories
                    .all[random.nextInt(ExpenseCategories.all.length)],
                splitType: splitType,
                date: createdAt,
                createdBy: payer.userId,
                createdAt: createdAt,
                deletedAt: isSoftDeleted ? createdAt : null,
                deletedBy: isSoftDeleted ? payer.userId : null,
              ),
            );

            for (var p = 0; p < participantCount; p++) {
              splits.add(
                SharedExpenseSplit(
                  id: 's${scenario}_sp${splitIdCounter++}',
                  expenseId: expenseId,
                  memberId: participants[p].id,
                  shareAmount: shares[p],
                  sharePercent: sharePercents[p],
                ),
              );
            }
          }
        }

        totalExpensesGenerated += expenseCount;

        final summary = DebtSimplifier.simplify(
          members: members,
          expenses: expenses,
          splits: splits,
        );

        // Değişmez 1: Kuruş bazlı tüm net bakiyelerin toplamı tam 0 olmalıdır.
        final balanceSum = summary.netBalancesKurusByMemberId.values.fold<int>(
          0,
          (sum, value) => sum + value,
        );
        expect(
          balanceSum,
          0,
          reason:
              'Senaryo $scenario: net bakiye toplamı 0 kuruş olmalı (bulunan: $balanceSum)',
        );

        // Değişmez 2: Transfer sayısı aktif (bakiyesi != 0) üye sayısı N için <= N - 1 olmalıdır.
        final activeMemberCount = summary.netBalancesKurusByMemberId.values
            .where((value) => value != 0)
            .length;
        if (activeMemberCount == 0) {
          expect(
            summary.transfers,
            isEmpty,
            reason:
                'Senaryo $scenario: aktif bakiyeli üye yokken transfer üretilmemeli',
          );
        } else {
          expect(
            summary.transfers.length,
            lessThanOrEqualTo(activeMemberCount - 1),
            reason:
                'Senaryo $scenario: transfer sayısı (${summary.transfers.length}) <= ${activeMemberCount - 1} olmalı',
          );
        }

        // Değişmez 3: Transferler uygulandığında her üyenin bakiyesi tam 0 kuruş olmalıdır.
        final remainingBalances = Map<String, int>.from(
          summary.netBalancesKurusByMemberId,
        );
        for (final transfer in summary.transfers) {
          final transferKurus = DebtSimplifier.toKurus(transfer.amount);
          expect(
            transfer.fromMember,
            isNot(equals(transfer.toMember)),
            reason: 'Senaryo $scenario: üye kendisine transfer yapmamalı',
          );
          expect(
            transferKurus,
            greaterThanOrEqualTo(1),
            reason: 'Senaryo $scenario: her transfer en az 1 kuruş olmalı',
          );
          remainingBalances[transfer.fromMember.id] =
              remainingBalances[transfer.fromMember.id]! + transferKurus;
          remainingBalances[transfer.toMember.id] =
              remainingBalances[transfer.toMember.id]! - transferKurus;
        }
        expect(
          remainingBalances.values,
          everyElement(0),
          reason:
              'Senaryo $scenario: transferler sonrası tüm bakiyeler 0 kuruş olmalı',
        );

        totalTransfersVerified += summary.transfers.length;
      }

      // Üreticinin gerçekten çok sayıda harcama ve transfer ürettiğini doğrula.
      expect(totalExpensesGenerated, greaterThan(1000));
      expect(totalTransfersVerified, greaterThan(500));
    });

    test('kucuk kurus bolusumleri (1-11 kurus) ve yuksek tutarlar tam sifir toplam korur', () {
      final random = Random(42);
      final members = List<SharedGroupMember>.generate(
        12,
        (i) => SharedGroupMember(
          id: 'edge_m$i',
          groupId: 'edge_g',
          userId: 'edge_u$i',
          displayName: 'Edge $i',
          joinedAt: baseDate,
        ),
      );

      for (var totalKurus = 1; totalKurus <= 11; totalKurus++) {
        final totalAmount = DebtSimplifier.fromKurus(totalKurus);
        final shares = DebtSimplifier.splitEqually(totalAmount, 12);
        final payer = members[random.nextInt(members.length)];
        final expense = SharedExpense(
          id: 'edge_e_$totalKurus',
          groupId: 'edge_g',
          payerMemberId: payer.id,
          title: 'Küçük Tutar $totalKurus',
          totalAmount: totalAmount,
          category: 'Diğer',
          date: baseDate,
          createdAt: baseDate,
        );
        final splits = List<SharedExpenseSplit>.generate(
          members.length,
          (i) => SharedExpenseSplit(
            id: 'edge_sp_${totalKurus}_$i',
            expenseId: expense.id,
            memberId: members[i].id,
            shareAmount: shares[i],
          ),
        );

        final summary = DebtSimplifier.simplify(
          members: members,
          expenses: [expense],
          splits: splits,
        );
        expect(
          summary.netBalancesKurusByMemberId.values.fold<int>(
            0,
            (sum, v) => sum + v,
          ),
          0,
        );
      }
    });
  });
}

/// Negatif olmayan [parts] adet tam sayıyı toplamları tam [total] olacak
/// şekilde deterministik [random] ile üretir.
List<int> _randomPartition(Random random, int total, int parts) {
  if (parts == 1) return [total];
  final cuts = List<int>.generate(parts - 1, (_) => random.nextInt(total + 1))
    ..sort();

  final result = <int>[];
  var previous = 0;
  for (final cut in cuts) {
    result.add(cut - previous);
    previous = cut;
  }
  result.add(total - previous);
  return result;
}
