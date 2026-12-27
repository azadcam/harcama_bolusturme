import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  group('Harcamalar sekmesi arama ve filtreleme [F22]', () {
    Future<FakeOrtakRepository> seedFilterRepo() async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', withExpense: false);
      await repo.addExpenseWithSplits(
        groupId: 'g1',
        payerMemberId: 'm1-g1',
        title: 'İnternet Faturası',
        totalAmount: 450,
        category: 'Fatura',
        splitType: SplitType.equal,
        date: DateTime(2026, 12, 1),
        splits: const [
          ExpenseSplitDraft(memberId: 'm1-g1', shareAmount: 225),
          ExpenseSplitDraft(memberId: 'm2-g1', shareAmount: 225),
        ],
      );
      await repo.addExpenseWithSplits(
        groupId: 'g1',
        payerMemberId: 'm2-g1',
        title: 'Akşam Yemeği',
        totalAmount: 1200,
        category: 'Yemek',
        splitType: SplitType.equal,
        date: DateTime(2026, 12, 20),
        splits: const [ExpenseSplitDraft(memberId: 'm2-g1', shareAmount: 1200)],
      );
      await repo.addExpenseWithSplits(
        groupId: 'g1',
        payerMemberId: 'm1-g1',
        title: 'Market Alışverişi',
        totalAmount: 300,
        category: 'Market',
        splitType: SplitType.equal,
        date: DateTime(2026, 12, 25),
        splits: const [
          ExpenseSplitDraft(memberId: 'm1-g1', shareAmount: 150),
          ExpenseSplitDraft(memberId: 'm2-g1', shareAmount: 150),
        ],
      );
      return repo;
    }

    testWidgets(
      'arama, kisi/kategori/tutar filtreleme, aktif sayi, bos durum ve temizleme calisir',
      (tester) async {
        final repo = await seedFilterRepo();
        final detail = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SharedGroupDetailScreen(
              initialGroup: detail.group,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('İnternet Faturası'), findsOneWidget);
        expect(find.text('Akşam Yemeği'), findsOneWidget);
        expect(find.text('Market Alışverişi'), findsOneWidget);

        // Türkçe büyük/küçük harf duyarsız arama
        final searchField = find.byKey(const ValueKey('expense-search-field'));
        await tester.enterText(searchField, 'internet');
        await tester.pumpAndSettle();
        expect(find.text('İnternet Faturası'), findsOneWidget);
        expect(find.text('Akşam Yemeği'), findsNothing);
        expect(find.text('Market Alışverişi'), findsNothing);
        expect(find.text(AppStrings.activeFiltersCount(1)), findsOneWidget);

        // Tek dokunuşla temizle
        final clearBtn = find.byKey(const ValueKey('clear-filters-button'));
        expect(tester.getSize(clearBtn).height, greaterThanOrEqualTo(48));
        await tester.tap(clearBtn);
        await tester.pumpAndSettle();
        expect(find.text('Akşam Yemeği'), findsOneWidget);
        expect(find.text('Market Alışverişi'), findsOneWidget);

        // Filtre panelini aç ve kategori + tutar aralığı seç
        await tester.tap(find.byKey(const ValueKey('toggle-filter-panel')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('expense-filter-panel')),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(ChoiceChip, 'Yemek'));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.activeFiltersCount(1)), findsOneWidget);
        expect(find.text('İnternet Faturası'), findsNothing);

        final listScrollable = find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('Akşam Yemeği'),
          150,
          scrollable: listScrollable.first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Akşam Yemeği'), findsOneWidget);

        final minAmountField = find.byKey(const ValueKey('filter-min-amount'));
        await tester.scrollUntilVisible(
          minAmountField,
          -150,
          scrollable: listScrollable.first,
        );
        await tester.pumpAndSettle();
        await tester.enterText(minAmountField, '500');
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(AppStrings.activeFiltersCount(2)),
          -150,
          scrollable: listScrollable.first,
        );
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.activeFiltersCount(2)), findsOneWidget);

        // Sonuç boş olunca açıklayıcı boş durum ve Filtreleri temizle
        await tester.scrollUntilVisible(
          minAmountField,
          150,
          scrollable: listScrollable.first,
        );
        await tester.pumpAndSettle();
        await tester.enterText(minAmountField, '5000');
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(AppStrings.filterEmptyTitle),
          150,
          scrollable: listScrollable.first,
        );
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.filterEmptyTitle), findsOneWidget);
        expect(find.text(AppStrings.filterEmptySubtitle), findsOneWidget);

        await tester.tap(
          find.widgetWithText(FilledButton, AppStrings.clearFilters),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('İnternet Faturası'),
          150,
          scrollable: listScrollable.first,
        );
        await tester.pumpAndSettle();
        expect(find.text('İnternet Faturası'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Akşam Yemeği'),
          150,
          scrollable: listScrollable.first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Akşam Yemeği'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Market Alışverişi'),
          150,
          scrollable: listScrollable.first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Market Alışverişi'), findsOneWidget);
      },
    );

    testWidgets('200% metin olceginde filtre paneli tasma olmadan cizilir', (
      tester,
    ) async {
      final repo = await seedFilterRepo();
      final detail = await repo.getGroupDetail('g1');

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(2.0),
          ),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: SharedGroupDetailScreen(
              initialGroup: detail.group,
              repository: repo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('toggle-filter-panel')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
