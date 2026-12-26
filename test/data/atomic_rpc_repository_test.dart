import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('SupabaseOrtakRepository atomik RPC islemleri [D2]', () {
    test(
      'addExpenseWithSplits yalnizca create_expense_with_splits RPC cagirir',
      () async {
        final calls = <({String fn, Map<String, dynamic>? params})>[];
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          currentUserId: 'u1',
          rpcInvoker: (fn, {params}) async {
            calls.add((fn: fn, params: params));
            return 'expense-uuid-1';
          },
        );

        final date = DateTime(2026, 12, 26, 12, 0);
        await repo.addExpenseWithSplits(
          groupId: 'g1',
          payerMemberId: 'm1',
          title: '  Market  ',
          totalAmount: 100.004,
          category: 'Market',
          splitType: SplitType.equal,
          date: date,
          receiptImageUrl: 'g1/fis.jpg',
          splits: const [
            ExpenseSplitDraft(memberId: 'm1', shareAmount: 33.34),
            ExpenseSplitDraft(memberId: 'm2', shareAmount: 33.33),
            ExpenseSplitDraft(memberId: 'm3', shareAmount: 33.33),
          ],
        );

        expect(calls, hasLength(1));
        expect(calls.single.fn, 'create_expense_with_splits');
        final params = calls.single.params!;
        expect(params['p_group_id'], 'g1');
        expect(params['p_payer_member_id'], 'm1');
        expect(params['p_title'], 'Market');
        expect(params['p_total_amount'], 100.0);
        expect(params['p_split_type'], 'equal');
        expect(params['p_receipt_image_url'], 'g1/fis.jpg');
        expect(params['p_splits'], hasLength(3));
      },
    );

    test(
      'uyumsuz split toplaminda RPC cagrilmadan OrtakException firlatilir',
      () async {
        var rpcCalled = false;
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          currentUserId: 'u1',
          rpcInvoker: (fn, {params}) async {
            rpcCalled = true;
            return 'should-not-happen';
          },
        );

        await expectLater(
          repo.addExpenseWithSplits(
            groupId: 'g1',
            payerMemberId: 'm1',
            title: 'Fatura',
            totalAmount: 100,
            category: 'Fatura',
            splitType: SplitType.custom,
            date: DateTime(2026, 12, 26),
            splits: const [
              ExpenseSplitDraft(memberId: 'm1', shareAmount: 60),
              ExpenseSplitDraft(memberId: 'm2', shareAmount: 39.99),
            ],
          ),
          throwsA(isA<OrtakException>()),
        );
        expect(rpcCalled, isFalse);
      },
    );

    test(
      'addExpenseWithSplits PostgrestException mesajini OrtakException yapar',
      () async {
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          currentUserId: 'u1',
          rpcInvoker: (fn, {params}) async {
            throw const PostgrestException(message: 'Sunucu rollback hatasi');
          },
        );

        await expectLater(
          repo.addExpenseWithSplits(
            groupId: 'g1',
            payerMemberId: 'm1',
            title: 'Yemek',
            totalAmount: 100,
            category: 'Yemek',
            splitType: SplitType.equal,
            date: DateTime(2026, 12, 26),
            splits: const [
              ExpenseSplitDraft(memberId: 'm1', shareAmount: 50),
              ExpenseSplitDraft(memberId: 'm2', shareAmount: 50),
            ],
          ),
          throwsA(
            isA<OrtakException>().having(
              (e) => e.message,
              'message',
              'Sunucu rollback hatasi',
            ),
          ),
        );
      },
    );

    test('approveSettlementRequest yalnizca approve_settlement_request RPC cagirir', () async {
      final calls = <({String fn, Map<String, dynamic>? params})>[];
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u2',
        rpcInvoker: (fn, {params}) async {
          calls.add((fn: fn, params: params));
          return 'settlement-expense-id';
        },
      );

      await repo.approveSettlementRequest('req-123');
      expect(calls, hasLength(1));
      expect(calls.single.fn, 'approve_settlement_request');
      expect(calls.single.params, {'p_request_id': 'req-123'});
    });

    test(
      'FakeOrtakRepository hatali split durumunda yetim kayit birakmaz',
      () async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', withExpense: false);

        await expectLater(
          repo.addExpenseWithSplits(
            groupId: 'g1',
            payerMemberId: 'm1-g1',
            title: 'Bozuk Harcama',
            totalAmount: 100,
            category: 'Market',
            splitType: SplitType.custom,
            date: DateTime(2026, 12, 26),
            splits: const [
              ExpenseSplitDraft(memberId: 'm1-g1', shareAmount: 50),
              ExpenseSplitDraft(memberId: 'olmayan-uye', shareAmount: 50),
            ],
          ),
          throwsA(isA<OrtakException>()),
        );

        expect(repo.expenses, isEmpty);
        expect(repo.splits, isEmpty);
        expect(repo.activityLogs, isEmpty);
      },
    );
  });
}
