import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/payment_method.dart';
import 'package:harcama_bolusturme/models/settlement_request.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Odeme yontemi, not ve private dekont [N2]', () {
    test('PaymentMethod ve model fromMap alanlari dogru okunur', () {
      expect(PaymentMethod.fromValue('cash'), PaymentMethod.cash);
      expect(PaymentMethod.fromValue('transfer'), PaymentMethod.transfer);
      expect(PaymentMethod.fromValue('other'), PaymentMethod.other);
      expect(PaymentMethod.fromValue(null), PaymentMethod.transfer);

      final req = SettlementRequest.fromMap({
        'id': 'sr-1',
        'group_id': 'g1',
        'from_member_id': 'm1',
        'to_member_id': 'm2',
        'amount': 45.5,
        'status': 'pending',
        'created_at': '2026-12-27T10:00:00.000Z',
        'payment_method': 'cash',
        'payment_note': '  Elden verildi  ',
        'payment_receipt_path': 'g1/dekont_1.jpg',
      }).toInfo();

      expect(req.paymentMethod, PaymentMethod.cash);
      expect(req.paymentNote, 'Elden verildi');
      expect(req.paymentReceiptPath, 'g1/dekont_1.jpg');
      expect(req.hasReceipt, isTrue);

      final exp = SharedExpense.fromMap({
        'id': 'e-1',
        'group_id': 'g1',
        'payer_member_id': 'm1',
        'title': 'Borç Ödemesi',
        'total_amount': 45.5,
        'category': 'Mahsuplaşma',
        'is_settlement': true,
        'payment_method': 'other',
        'payment_note': 'FAST ile',
        'payment_receipt_path': 'g1/dekont_2.png',
      });
      expect(exp.paymentMethod, PaymentMethod.other);
      expect(exp.paymentNote, 'FAST ile');
      expect(exp.paymentReceiptPath, 'g1/dekont_2.png');
    });

    test('Nakit, Havale/EFT, Diger + not + dekont yolu onay sonrasi expenses kaydina tasinir', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', withExpense: false);
      final ali = repo.members.firstWhere((m) => m.userId == 'u1');
      final ayse = repo.members.firstWhere((m) => m.userId == 'u2');

      repo.switchCurrentUser('u2');
      await repo.addExpenseWithSplits(
        groupId: 'g1',
        payerMemberId: ayse.id,
        title: 'Büyük Alışveriş',
        totalAmount: 600,
        category: 'Market',
        splitType: SplitType.equal,
        date: DateTime(2026, 12, 20),
        splits: [
          ExpenseSplitDraft(memberId: ali.id, shareAmount: 300),
          ExpenseSplitDraft(memberId: ayse.id, shareAmount: 300),
        ],
      );

      final cases = [
        (
          method: PaymentMethod.cash,
          note: 'Elden nakit teslim',
          path: 'g1/cash_receipt.jpg',
          amount: 100.0,
        ),
        (
          method: PaymentMethod.transfer,
          note: 'Ziraat Havale #12',
          path: 'g1/transfer_receipt.jpg',
          amount: 100.0,
        ),
        (
          method: PaymentMethod.other,
          note: 'Cüzdan transferi',
          path: 'g1/other_receipt.jpg',
          amount: 100.0,
        ),
      ];

      for (final c in cases) {
        repo.switchCurrentUser('u1');
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: ali.id,
          toMemberId: ayse.id,
          amount: c.amount,
          paymentMethod: c.method,
          paymentNote: c.note,
          paymentReceiptPath: c.path,
        );
        final created = repo.settlementRequests.first;
        expect(created.paymentMethod, c.method);
        expect(created.paymentNote, c.note);
        expect(created.paymentReceiptPath, c.path);

        repo.switchCurrentUser('u2');
        await repo.approveSettlementRequest(created.id);

        final settlementExpense = repo.expenses.firstWhere(
          (e) => e.isSettlement && e.paymentNote == c.note,
        );
        expect(settlementExpense.paymentMethod, c.method);
        expect(settlementExpense.paymentReceiptPath, c.path);
        expect(settlementExpense.totalAmount, c.amount);
      }
    });

    test('recordGuestSettlement odeme yontemi, not ve dekont yolunu expenses kaydina yazar', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', withExpense: false);
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(
          displayName: 'Can Misafir',
          isGuest: true,
        ),
      );
      final guest = repo.members.firstWhere((m) => m.isGuest);
      final ali = repo.members.firstWhere((m) => m.userId == 'u1');

      await repo.addExpenseWithSplits(
        groupId: 'g1',
        payerMemberId: ali.id,
        title: 'Yemek',
        totalAmount: 200,
        category: 'Yemek',
        splitType: SplitType.equal,
        date: DateTime(2026, 12, 20),
        splits: [
          ExpenseSplitDraft(memberId: ali.id, shareAmount: 100),
          ExpenseSplitDraft(memberId: guest.id, shareAmount: 100),
        ],
      );

      final expenseId = await repo.recordGuestSettlement(
        groupId: 'g1',
        fromMemberId: guest.id,
        toMemberId: ali.id,
        amount: 100,
        paymentMethod: PaymentMethod.cash,
        paymentNote: 'Kapıda nakit verdi',
        paymentReceiptPath: 'g1/guest_receipt.jpg',
      );

      final expense = repo.expenses.firstWhere((e) => e.id == expenseId);
      expect(expense.paymentMethod, PaymentMethod.cash);
      expect(expense.paymentNote, 'Kapıda nakit verdi');
      expect(expense.paymentReceiptPath, 'g1/guest_receipt.jpg');
    });

    test('SupabaseOrtakRepository RPC cagrilarina yeni opsiyonel parametreleri gonderir', () async {
      final calls = <({String fn, Map<String, dynamic>? params})>[];
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u1',
        rpcInvoker: (fn, {params}) async {
          calls.add((fn: fn, params: params));
          return 'id-1';
        },
      );

      await repo.createSettlementRequest(
        groupId: 'g1',
        fromMemberId: 'm1',
        toMemberId: 'm2',
        amount: 75,
        paymentMethod: PaymentMethod.cash,
        paymentNote: '  Nakit  ',
        paymentReceiptPath: 'g1/r1.jpg',
      );
      expect(calls.last.fn, 'create_settlement_request');
      expect(calls.last.params, {
        'p_group_id': 'g1',
        'p_from_member_id': 'm1',
        'p_to_member_id': 'm2',
        'p_amount': 75.0,
        'p_payment_method': 'cash',
        'p_payment_note': 'Nakit',
        'p_payment_receipt_path': 'g1/r1.jpg',
      });

      await repo.recordGuestSettlement(
        groupId: 'g1',
        fromMemberId: 'mg',
        toMemberId: 'm1',
        amount: 50,
        paymentMethod: PaymentMethod.other,
        paymentNote: 'Açıklama',
        paymentReceiptPath: 'g1/r2.png',
      );
      expect(calls.last.fn, 'record_guest_settlement');
      expect(calls.last.params, {
        'p_group_id': 'g1',
        'p_from_member_id': 'mg',
        'p_to_member_id': 'm1',
        'p_amount': 50.0,
        'p_payment_method': 'other',
        'p_payment_note': 'Açıklama',
        'p_payment_receipt_path': 'g1/r2.png',
      });
    });
  });
}
