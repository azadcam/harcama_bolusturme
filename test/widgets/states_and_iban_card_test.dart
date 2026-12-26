import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/user_profile.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:harcama_bolusturme/widgets/iban_payment_card.dart';
import 'package:harcama_bolusturme/widgets/ortak_state_views.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('Ortak durum bilesenleri ve gelismis IBAN karti [T9 + T16]', () {
    testWidgets(
      'OrtakEmptyState aksiyon butonunu calistirir ve OrtakSkeletonLoader cizilir',
      (tester) async {
        var tapped = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: OrtakEmptyState(
                icon: Icons.groups_outlined,
                title: 'Liste boş',
                subtitle: 'İlk kaydı oluşturarak başlayın.',
                actionLabel: 'Yeni Ekle',
                onAction: () => tapped = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Liste boş'), findsOneWidget);
        expect(find.text('Yeni Ekle'), findsOneWidget);
        await tester.tap(find.text('Yeni Ekle'));
        await tester.pump();
        expect(tapped, isTrue);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: OrtakSkeletonLoader(itemCount: 3)),
          ),
        );
        await tester.pump();
        expect(find.byType(Card), findsNWidgets(3));
      },
    );

    testWidgets(
      'IbanPaymentCard 4lu IBAN, uyari metni ve kopyalama onayini gosterir',
      (tester) async {
        final profile = UserProfile(
          id: 'u2',
          fullName: 'Ayşe Demir',
          email: 'ayse@example.com',
          userCode: 'ORT-2002',
          iban: 'TR340006200123456789012345',
          bankName: 'Garanti BBVA',
          ibanHolderName: 'Ayşe Demir',
          createdAt: DateTime(2026, 12, 26),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: IbanPaymentCard(
                  creditorProfile: profile,
                  amountKurus: 12550,
                  amountEnabled: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Garanti BBVA'), findsOneWidget);
        expect(find.text('Ayşe Demir'), findsOneWidget);
        expect(find.text('TR34 0006 2001 2345 6789 0123 45'), findsOneWidget);
        expect(
          find.text(
            'Transfer öncesi alıcı adının banka ekranıyla eşleştiğini kontrol edin.',
          ),
          findsOneWidget,
        );

        await tester.tap(find.text("IBAN'ı Kopyala"));
        await tester.pump();
        expect(find.text('Kopyalandı'), findsOneWidget);
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);

        await tester.tap(find.text('Tutarı Kopyala'));
        await tester.pump();
        expect(find.text('Kopyalandı'), findsNWidgets(2));

        // 2 sn sonra kopyalandı onaylarının temizlendiğini doğrula (timer sızıntısı yok).
        await tester.pump(const Duration(seconds: 3));
        expect(find.text("IBAN'ı Kopyala"), findsOneWidget);
        expect(find.text('Tutarı Kopyala'), findsOneWidget);
      },
    );
  });
}
