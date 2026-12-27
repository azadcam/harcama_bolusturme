import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/constants/app_strings.dart';
import 'package:harcama_bolusturme/screens/profile_screen.dart';
import 'package:harcama_bolusturme/services/theme_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Metin tonu, jargon temizligi ve maskeli IBAN [T5]', () {
    testWidgets(
      'Profil ekraninda sade Turkce basliklar, varsayilan maskeli IBAN ve >=48dp Goster/Gizle calisir',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');

        await tester.pumpWidget(
          MaterialApp(
            home: ProfileScreen(
              repository: repo,
              themeController: ThemeController(),
              onSignedOut: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        final listScrollable = find.byType(Scrollable).first;

        // Teknik jargonlar kaldırılmış olmalı
        expect(find.textContaining('Aktif IBAN'), findsNothing);
        expect(find.textContaining('JSON'), findsNothing);
        expect(find.byTooltip('ID kopyala'), findsNothing);
        expect(find.byTooltip(AppStrings.copyUserCodeTooltip), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text(AppStrings.profileAndPaymentTitle),
          200,
          scrollable: listScrollable,
        );
        expect(find.text(AppStrings.profileAndPaymentTitle), findsOneWidget);
        expect(find.text(AppStrings.savedIbanLabel), findsOneWidget);

        // Varsayılan maskeli IBAN; açık IBAN ekranda yok
        expect(find.text('TR** **** **** **** **** **13 26'), findsOneWidget);
        expect(find.text('TR33 0006 1005 1978 6457 8413 26'), findsNothing);

        // Göster düğmesi >= 48 dp ve geçiş çalışıyor
        final showBtn = find.widgetWithText(TextButton, AppStrings.showIban);
        await tester.scrollUntilVisible(
          showBtn,
          200,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();
        expect(showBtn, findsOneWidget);
        expect(tester.getSize(showBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(showBtn);
        await tester.pumpAndSettle();
        expect(find.text('TR33 0006 1005 1978 6457 8413 26'), findsOneWidget);
        expect(find.text(AppStrings.hideIban), findsOneWidget);

        await tester.tap(find.widgetWithText(TextButton, AppStrings.hideIban));
        await tester.pumpAndSettle();
        expect(find.text('TR** **** **** **** **** **13 26'), findsOneWidget);
        expect(find.text('TR33 0006 1005 1978 6457 8413 26'), findsNothing);

        // Verilerimi indir düğmesi
        await tester.scrollUntilVisible(
          find.text(AppStrings.downloadMyData),
          200,
          scrollable: listScrollable,
        );
        expect(find.text(AppStrings.downloadMyData), findsOneWidget);
      },
    );

    testWidgets(
      'Verilerimi indir dosya olarak paylasilir ve icinde acik IBAN veya e-posta bulunmaz',
      (tester) async {
        final repo = FakeOrtakRepository(signedInInitially: true);
        repo.seedSampleGroup(groupId: 'g1', name: 'Ev Arkadaşları');

        XFile? capturedFile;
        String? capturedContent;

        await tester.pumpWidget(
          MaterialApp(
            home: ProfileScreen(
              repository: repo,
              themeController: ThemeController(),
              onSignedOut: () {},
              onExportFile: (file, content) async {
                capturedFile = file;
                capturedContent = content;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final listScrollable = find.byType(Scrollable).first;
        final downloadBtn = find.text(AppStrings.downloadMyData);
        await tester.scrollUntilVisible(
          downloadBtn,
          200,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(downloadBtn);
        await tester.pumpAndSettle();

        expect(capturedFile, isNotNull);
        expect(capturedFile!.name, AppStrings.exportFileName);
        expect(capturedFile!.mimeType, 'application/json');
        expect(capturedContent, isNotNull);

        final writtenBytes = File(capturedFile!.path).readAsBytesSync();
        final writtenText = utf8.decode(writtenBytes);
        expect(writtenText, isNot(contains('TR330006100519786457841326')));
        expect(
          writtenText,
          isNot(contains('TR33 0006 1005 1978 6457 8413 26')),
        );
        expect(writtenText, isNot(contains('ali@example.com')));

        expect(capturedContent, isNot(contains('TR330006100519786457841326')));
        expect(
          capturedContent,
          isNot(contains('TR33 0006 1005 1978 6457 8413 26')),
        );
        expect(capturedContent, isNot(contains('ali@example.com')));

        final decoded = jsonDecode(capturedContent!) as Map<String, dynamic>;
        final profileJson = decoded['profile'] as Map<String, dynamic>;
        expect(profileJson['iban'], 'TR** **** **** **** **** **13 26');
        expect(profileJson['email'], 'a***@e***.com');
      },
    );
  });
}
