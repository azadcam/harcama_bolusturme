import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Silme sonrasi geri alma (undo) [T8]', () {
    test('silen kisi ve grup kurucusu harcamayi geri alabilir ve bakiye geri doner', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1'); // creator: u1, expense payer: u2

      // 1. Silen kişi (u2) geri alabilir
      repo.switchCurrentUser('u2');
      await repo.deleteExpense(groupId: 'g1', expenseId: 'e1-g1');
      expect(repo.expenses.single.isDeleted, isTrue);

      await repo.restoreExpense(groupId: 'g1', expenseId: 'e1-g1');
      expect(repo.expenses.single.isDeleted, isFalse);
      expect(repo.expenses.single.deletedBy, isNull);
      expect(repo.activityLogs.first.actionType, 'expense_restored');

      final detailAfterRestore = await repo.getGroupDetail('g1');
      expect(detailAfterRestore.expenses, hasLength(1));
      final summary = DebtSimplifier.simplify(
        members: detailAfterRestore.members,
        expenses: detailAfterRestore.expenses,
        splits: detailAfterRestore.splits,
      );
      expect(summary.netBalancesKurusByMemberId['m2-g1'], 10000);
      expect(summary.netBalancesKurusByMemberId['m1-g1'], -10000);

      // 2. Grup kurucusu (u1), u2'nin sildiği harcamayı geri alabilir
      await repo.deleteExpense(groupId: 'g1', expenseId: 'e1-g1');
      repo.switchCurrentUser('u1');
      await repo.restoreExpense(groupId: 'g1', expenseId: 'e1-g1');
      expect(repo.expenses.single.isActive, isTrue);
    });

    test('yetkisiz ucuncu uye, aktif kayit ve 5 dakikadan eski silinen kayit reddedilir', () async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1');
      await repo.addGroupMember(
        groupId: 'g1',
        draft: const GroupMemberDraft(userId: 'u3', displayName: 'Mehmet Kaya'),
      );

      // Aktif kayıt geri alınamaz
      await expectLater(
        repo.restoreExpense(groupId: 'g1', expenseId: 'e1-g1'),
        throwsA(isA<OrtakException>()),
      );

      repo.switchCurrentUser('u2');
      await repo.deleteExpense(groupId: 'g1', expenseId: 'e1-g1');

      // Yetkisiz üçüncü üye geri alamaz
      repo.switchCurrentUser('u3');
      await expectLater(
        repo.restoreExpense(groupId: 'g1', expenseId: 'e1-g1'),
        throwsA(isA<OrtakException>()),
      );
      expect(repo.expenses.single.isDeleted, isTrue);

      // 5 dakikadan eski silinen kayıt geri alınamaz
      repo.expenses[0] = repo.expenses[0].copyWith(
        deletedAt: DateTime.now().subtract(const Duration(minutes: 6)),
        deletedBy: 'u2',
      );
      repo.switchCurrentUser('u2');
      await expectLater(
        repo.restoreExpense(groupId: 'g1', expenseId: 'e1-g1'),
        throwsA(isA<OrtakException>()),
      );
      expect(repo.expenses.single.isDeleted, isTrue);
    });

    test(
      'SupabaseOrtakRepository restoreExpense restore_expense RPC cagirir',
      () async {
        final calls = <({String fn, Map<String, dynamic>? params})>[];
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          currentUserId: 'u2',
          rpcInvoker: (fn, {params}) async {
            calls.add((fn: fn, params: params));
            return null;
          },
        );

        await repo.restoreExpense(groupId: 'g1', expenseId: 'exp-456');
        expect(calls, hasLength(1));
        expect(calls.single.fn, 'restore_expense');
        expect(calls.single.params, {'p_expense_id': 'exp-456'});
      },
    );

    testWidgets(
      'silme sonrasi 5 sn Geri al SnackBar cikar ve tiklayinca harcama ile bakiye geri gelir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1');
        repo.switchCurrentUser('u2');
        final initial = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SharedGroupDetailScreen(
              initialGroup: initial.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Market Alışverişi'), findsOneWidget);

        await tester.tap(find.text('Market Alışverişi'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Harcamayı İptal Et'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('İptal Et'));
        await tester.pumpAndSettle();

        // Harcama silindi ve 5 saniyelik Geri al SnackBar'ı görünür
        expect(find.text('Henüz harcama yok'), findsOneWidget);
        expect(find.text(AppStrings.expenseDeletedMessage), findsOneWidget);
        expect(find.text(AppStrings.undoAction), findsOneWidget);

        final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(snackBar.duration, const Duration(seconds: 5));

        // Geri al tıklanınca harcama ve bakiye geri gelir
        await tester.tap(find.text(AppStrings.undoAction));
        await tester.pumpAndSettle();

        expect(find.text('Market Alışverişi'), findsOneWidget);
        expect(find.text('Henüz harcama yok'), findsNothing);
        expect(repo.expenses.single.isActive, isTrue);

        final restoredDetail = await repo.getGroupDetail('g1');
        final summary = DebtSimplifier.simplify(
          members: restoredDetail.members,
          expenses: restoredDetail.expenses,
          splits: restoredDetail.splits,
        );
        expect(summary.netBalancesKurusByMemberId['m2-g1'], 10000);
        expect(summary.netBalancesKurusByMemberId['m1-g1'], -10000);
      },
    );
  });
}
