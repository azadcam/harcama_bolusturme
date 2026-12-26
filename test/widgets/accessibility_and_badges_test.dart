import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:harcama_bolusturme/screens/activity_feed_screen.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:harcama_bolusturme/widgets/shared_settlement_view.dart';
import 'package:harcama_bolusturme/widgets/status_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Erisilebilirlik, rozetler ve merkezi Turkce dil [T3 + T4 + T5]', () {
    testWidgets(
      'OrtakStatusBadge her durumda ikon, metin ve Semantics etiketi icerir',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Column(
                children: [
                  OrtakStatusBadge.receivable(),
                  OrtakStatusBadge.debt(),
                  OrtakStatusBadge.settled(),
                  OrtakStatusBadge.pending(),
                  OrtakStatusBadge.partial(),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(Icon), findsNWidgets(5));
        expect(find.text('Alacaklı'), findsOneWidget);
        expect(find.text('Ödemen var'), findsOneWidget);
        expect(find.text('Dengede'), findsOneWidget);
        expect(find.text('Onay Bekliyor'), findsOneWidget);
        expect(find.text('Kısmi Ödeme'), findsOneWidget);

        expect(find.bySemanticsLabel('Durum: Alacaklı'), findsOneWidget);
        expect(find.bySemanticsLabel('Durum: Ödemen var'), findsOneWidget);
        expect(find.bySemanticsLabel('Durum: Onay Bekliyor'), findsOneWidget);
      },
    );

    testWidgets('200% metin olceginde ana ekranlar tasma olmadan cizilir', (
      tester,
    ) async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');
      await repo.createSettlementRequest(
        groupId: 'g1',
        fromMemberId: 'm1-g1',
        toMemberId: 'm2-g1',
        amount: 40,
      );
      final detail = await repo.getGroupDetail('g1');

      Widget wrap200(Widget child) => MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          textScaler: TextScaler.linear(2.0),
        ),
        child: child,
      );

      // HomeShell (Gruplar + alt bar)
      await tester.pumpWidget(
        wrap200(
          HarcamaBolusturmeApp(
            repository: repo,
            themeController: ThemeController(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Alt gezinme + butonu en az 48x48 dp
      final quickAddSize = tester.getSize(find.byTooltip('Hızlı Harcama Ekle'));
      expect(quickAddSize.width, greaterThanOrEqualTo(48));
      expect(quickAddSize.height, greaterThanOrEqualTo(48));

      // SharedGroupDetailScreen
      await tester.pumpWidget(
        wrap200(
          MaterialApp(
            theme: AppTheme.light(),
            home: SharedGroupDetailScreen(
              initialGroup: detail.group,
              repository: repo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // SharedSettlementView
      await tester.pumpWidget(
        wrap200(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SharedSettlementView(
                data: detail,
                repository: repo,
                onChanged: () async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // ActivityFeedScreen (alacaklı görünümü)
      repo.switchCurrentUser('u2');
      await tester.pumpWidget(
        wrap200(
          MaterialApp(
            theme: AppTheme.light(),
            home: ActivityFeedScreen(repository: repo),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
