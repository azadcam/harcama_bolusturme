import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/supabase_ortak_repository.dart';

void main() {
  group('Fis depolama temizligi [G4]', () {
    test(
      'fisli harcama iptal edilince storage remove dogru yolla cagirilir',
      () async {
        final removed = <({String bucket, List<String> paths})>[];
        final repo = SupabaseOrtakRepository.withRpcInvoker(
          currentUserId: 'u2',
          rpcInvoker: (fn, {params}) async => 'g1/fis_123.jpg',
          storageRemover: (bucket, paths) async {
            removed.add((bucket: bucket, paths: paths));
          },
        );

        await repo.deleteExpense(groupId: 'g1', expenseId: 'e1');

        expect(removed, hasLength(1));
        expect(removed.single.bucket, 'receipts');
        expect(removed.single.paths, ['g1/fis_123.jpg']);
      },
    );

    test('fissiz harcama iptal edilince storage remove cagrilmaz', () async {
      var removeCalled = false;
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u2',
        rpcInvoker: (fn, {params}) async => null,
        storageRemover: (bucket, paths) async {
          removeCalled = true;
        },
      );

      await repo.deleteExpense(groupId: 'g1', expenseId: 'e2');
      expect(removeCalled, isFalse);

      final repoEmpty = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u2',
        rpcInvoker: (fn, {params}) async => '   ',
        storageRemover: (bucket, paths) async {
          removeCalled = true;
        },
      );

      await repoEmpty.deleteExpense(groupId: 'g1', expenseId: 'e3');
      expect(removeCalled, isFalse);
    });

    test('storage silme hatasi ana iptal akisini cokertmez', () async {
      var removeAttempted = false;
      final repo = SupabaseOrtakRepository.withRpcInvoker(
        currentUserId: 'u2',
        rpcInvoker: (fn, {params}) async => 'g1/silinmis.jpg',
        storageRemover: (bucket, paths) async {
          removeAttempted = true;
          throw Exception('Dosya bulunamadi');
        },
      );

      await expectLater(
        repo.deleteExpense(groupId: 'g1', expenseId: 'e4'),
        completes,
      );
      expect(removeAttempted, isTrue);
    });
  });
}
