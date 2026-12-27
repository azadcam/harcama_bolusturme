import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/main.dart';
import 'package:harcama_bolusturme/screens/add_person_screen.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Alt menu sadelestirme ve Kisi ekle [N5]', () {
    testWidgets(
      'alt menude Arkadaslar yok; Gruplar, Akis (+rozet), + ve Profil var',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');
        await repo.createSettlementRequest(
          groupId: 'g1',
          fromMemberId: 'm1-g1',
          toMemberId: 'm2-g1',
          amount: 50,
        );
        repo.switchCurrentUser('u2');

        await tester.pumpWidget(
          HarcamaBolusturmeApp(
            repository: repo,
            themeController: ThemeController(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.navGroups), findsOneWidget);
        expect(find.text(AppStrings.navFeed), findsOneWidget);
        expect(find.text(AppStrings.navProfile), findsOneWidget);
        expect(
          find.byTooltip(AppStrings.quickAddExpenseTooltip),
          findsOneWidget,
        );
        expect(find.text(AppStrings.navFriends), findsNothing);

        // N4 Akış rozeti korunur
        final visibleBadges = tester
            .widgetList<Badge>(find.byType(Badge))
            .where((b) => b.isLabelVisible)
            .toList();
        expect(visibleBadges, hasLength(1));
        expect(find.text('1'), findsOneWidget);
      },
    );

    testWidgets(
      'Kisi ekle sayfasinda son calisilan kisiler en ustte, ardindan Kullanici kodu, QR ve davet paylasimi var',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');
        String? sharedText;

        await tester.pumpWidget(
          MaterialApp(
            home: AddPersonScreen(
              repository: repo,
              onShareInvite: (text) async {
                sharedText = text;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final recentFinder = find.text(AppStrings.recentPeopleTitle);
        final codeFinder = find.text(AppStrings.addByUserCodeTitle);
        final qrFinder = find.text(AppStrings.qrAndInviteTitle);

        expect(recentFinder, findsOneWidget);
        expect(find.text('Ayşe Demir'), findsOneWidget);
        expect(codeFinder, findsOneWidget);
        expect(qrFinder, findsOneWidget);
        expect(find.byType(QrImageView), findsOneWidget);

        // Bölüm sırası: Son çalışılan kişiler -> Kullanıcı kodu -> QR/davet
        expect(
          tester.getTopLeft(recentFinder).dy,
          lessThan(tester.getTopLeft(codeFinder).dy),
        );
        expect(
          tester.getTopLeft(codeFinder).dy,
          lessThan(tester.getTopLeft(qrFinder).dy),
        );

        // "ID" jargonu kullanılmamalı
        expect(find.textContaining('ID ile'), findsNothing);

        // Davet paylaşımı
        final shareBtn = find.widgetWithText(
          OutlinedButton,
          AppStrings.shareInviteButton,
        );
        await tester.scrollUntilVisible(
          shareBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(tester.getSize(shareBtn).height, greaterThanOrEqualTo(48));
        await tester.tap(shareBtn);
        await tester.pumpAndSettle();
        expect(sharedText, contains('ORT-1001'));
      },
    );

    testWidgets('Grup olusturma ekranindan Kisi ekle sayfasina ulasilabilir', (
      tester,
    ) async {
      final repo = FakeOrtakRepository(signedInInitially: true);
      repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');

      await tester.pumpWidget(
        HarcamaBolusturmeApp(
          repository: repo,
          themeController: ThemeController(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Yeni grup oluştur'));
      await tester.pumpAndSettle();

      final addPersonBtn = find.widgetWithText(
        TextButton,
        AppStrings.addPersonTitle,
      );
      expect(addPersonBtn, findsOneWidget);
      expect(tester.getSize(addPersonBtn).height, greaterThanOrEqualTo(48));
      await tester.tap(addPersonBtn);
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.recentPeopleTitle), findsOneWidget);
    });

    testWidgets(
      'Grup uyeleri panelinden Kisi ekle ile mevcut gruba kisi eklenebilir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');
        final existing = await repo.getGroupDetail('g1');

        await tester.pumpWidget(
          MaterialApp(
            home: AddPersonScreen(
              repository: repo,
              targetGroupId: 'g1',
              existingMemberUserIds: existing.members
                  .map((m) => m.userId)
                  .whereType<String>()
                  .toSet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'ORT-3003');
        await tester.tap(find.text(AppStrings.searchButton));
        await tester.pumpAndSettle();

        await tester.tap(
          find.widgetWithText(FilledButton, AppStrings.addToGroupButton),
        );
        await tester.pumpAndSettle();

        final updated = await repo.getGroupDetail('g1');
        expect(updated.members.any((m) => m.userId == 'u3'), isTrue);
      },
    );
  });
}
