# Ortak (v2.0)

**Ortak**, arkadaş grupları ve ev arkadaşları için geliştirilmiş; **Supabase** tabanlı, çok kullanıcılı, cihaz içi fiş tarama destekli modern fintech harcama bölüştürme uygulamasıdır.

## Öne Çıkan Özellikler

- **Çok Kullanıcılı Supabase Altyapısı ve IBAN Gizliliği (RLS):**
  - E-posta/şifre ile kayıt ve giriş, kayıt sırasında otomatik benzersiz `user_code` (`ORT-XXXX`) üretimi.
  - Sıkı Row Level Security (RLS) politikaları sayesinde IBAN, banka adı ve hesap sahibi bilgileri **yalnızca kullanıcının kendisine ve ortak grupta bulunduğu kişilere** görünür.
  - Güvenli `search_user_by_code` ve `get_my_friends` RPC fonksiyonları yabancı aramalarda yalnızca ad ve kullanıcı kodu döndürür.
- **Atomik İşlemler, Sıfır Toplam Değişmezi ve Güvenli Ödeme Onayı:**
  - Harcama + pay yazımı (`create_expense_with_splits`), ödeme onayı (`approve_settlement_request`), ödeme reddi (`reject_settlement_request`) ve üye ayrılma (`leave_or_remove_group_member`) işlemleri tek PostgreSQL transaction'ında RPC olarak çalışır.
  - Ödeme taleplerini yalnızca alacaklı üye onaylayabilir veya reddedebilir; çift onay atomik durum geçişiyle engellenir.
  - Tüm parasal hesaplar istemcide tam sayı kuruş (`int`), veritabanında `numeric(12,2)` ile yapılır; `DEFERRABLE INITIALLY DEFERRED` constraint trigger ile pay toplamının harcama tutarına tam eşitliği zorunludur.
  - Grup üyeleri fiziksel silinmez; bakiyesi kuruş bazında 0 ise `left_at` ile soft leave uygulanır ve geçmiş harcamalar `ON DELETE RESTRICT` ile korunur.
- **Modern Fintech Arayüzü ve 5'li Alt Gezinme Çubuğu:**
  - Aydınlık (`#F7F8FA`, ince çerçeveli beyaz kartlar, `#0F766E` zümrüt yeşili) ve karanlık mod (`shared_preferences` ile kalıcı), tutarlarda `FontFeature.tabularFigures()`.
  - Sekmeler: **Gruplar**, **Akış**, ortada **`+` Hızlı Harcama Ekle**, **Arkadaşlar** ve **Profil**.
- **Ortak Gruplar, Misafir Üyeler ve Canlı Senkronizasyon:**
  - Tüm aktif gruplar üzerinden **Genel Durum** (toplam alacak, borç ve net bakiye) özeti.
  - Aktif / Arşivlenmiş filtreleme, 6 haneli davet kodu + QR kod paylaşımı, arkadaşlardan tek dokunuşla seçim ve uygulamasız **misafir üye** desteği.
  - Supabase Realtime ile harcama, üye ve ödeme taleplerinin anlık güncellenmesi.
- **3 Dokunuşta Harcama Ekleme, Gelişmiş Bölüştürme ve Cihaz İçi OCR:**
  - Büyük puntolu tutar alanı, yatay kategori seçici, **Eşit | Özel Tutar | Yüzde (%)** bölüştürme ve canlı kalan tutar/yüzde doğrulaması (kalan 0 değilken kaydet pasiftir).
  - Cihaz içi `google_mlkit_text_recognition` + Türkçe `ReceiptParser` ile kamera/galeriden fiş tarama; görseller Supabase Storage (`receipts` private bucket) içinde yalnızca grup üyelerine açık saklanır.
- **IBAN Ödeme Paneli, KVKK Açık Rıza ve Veri Dışa Aktarımı:**
  - Kayıt sırasında KVKK aydınlatma metni onayı, IBAN kaydında/değişikliğinde açık rıza onayı ve Profil ekranından **Verilerimi JSON Olarak Dışa Aktar** desteği.
  - Borçlu satırda **Öde** → banka, hesap sahibi, 4'lü blok IBAN, tek tıkla kopyalama ve **Ödemeyi Yaptım (Onaya Gönder)**.
  - Alacaklı satırda **`share_plus` ile "Hatırlat"** (hazır Türkçe mesaj + IBAN paylaşımı).
- **Gelişmiş İstatistikler (`fl_chart`):**
  - **Bu Ay Kendi Toplam Payın** özet kartı, kategori bazlı pasta grafik ve kişi bazlı ödeme sütun grafiği (mahsuplaşma kayıtları hariç).

## Klasör Mimarisi

```text
lib/
├── main.dart                # Supabase başlatma, hata yakalama ve tema bağlantısı
├── constants/               # privacy_texts.dart (KVKK aydınlatma ve IBAN rıza metinleri)
├── theme/app_theme.dart     # Fintech aydınlık/karanlık tasarım sistemi
├── models/                  # Domain modelleri (profil, arkadaş, grup, harcama, kategori, talep, log)
├── data/                    # OrtakRepository soyutlaması ve SupabaseOrtakRepository
├── services/                # DebtSimplifier, StatsCalculator, ReceiptParser, OcrService, IbanHelper, ThemeController, UserDataExportService
├── screens/                 # Auth, HomeShell, Gruplar, Grup Detay, Harcama Ekle, Akış, Arkadaşlar, Profil, İstatistik
└── widgets/                 # SharedSettlementView, IBAN ödeme paneli, fiş görüntüleyici, iskelet yükleme/avatar
supabase/
├── schema.sql               # Temel PostgreSQL şeması, trigger, RPC, RLS ve Storage politikaları
└── migrations/
    ├── 001_d2_atomic_rpcs.sql
    ├── 002_d5_settlement_security.sql
    ├── 003_d3_split_sum_constraint.sql
    ├── 004_d1_member_soft_leave.sql
    ├── 005_d4_expense_permissions.sql
    ├── 006_g4_receipt_storage_policy.sql
    ├── 007_d7_regenerate_invite_code.sql
    ├── 008_f5_expense_edit_history.sql
    ├── 009_f3_partial_settlement.sql
    ├── 010_f6_leave_transfer_archive.sql
    ├── 011_f1_claim_guest_member.sql
    ├── 012_f2_recurring_expenses.sql
    ├── 013_f18_record_guest_settlement.sql
    ├── 014_f19_cancel_settlement.sql
    ├── 015_n2_payment_method_and_receipt.sql
    └── 016_t8_restore_expense.sql
```

## Kurulum (Supabase + Yerel Geliştirme)

1. `supabase/schema.sql` dosyasını Supabase SQL Editor içinde çalıştırın.
2. Ardından `supabase/migrations/` altındaki dosyaları sırasıyla çalıştırın:
   1. `supabase/migrations/001_d2_atomic_rpcs.sql`
   2. `supabase/migrations/002_d5_settlement_security.sql`
   3. `supabase/migrations/003_d3_split_sum_constraint.sql`
   4. `supabase/migrations/004_d1_member_soft_leave.sql`
   5. `supabase/migrations/005_d4_expense_permissions.sql`
   6. `supabase/migrations/006_g4_receipt_storage_policy.sql`
   7. `supabase/migrations/007_d7_regenerate_invite_code.sql`
   8. `supabase/migrations/008_f5_expense_edit_history.sql`
   9. `supabase/migrations/009_f3_partial_settlement.sql`
   10. `supabase/migrations/010_f6_leave_transfer_archive.sql`
   11. `supabase/migrations/011_f1_claim_guest_member.sql`
   12. `supabase/migrations/012_f2_recurring_expenses.sql`
   13. `supabase/migrations/013_f18_record_guest_settlement.sql`
   14. `supabase/migrations/014_f19_cancel_settlement.sql`
   15. `supabase/migrations/015_n2_payment_method_and_receipt.sql`
   16. `supabase/migrations/016_t8_restore_expense.sql`
3. Proje kökünde (git tarafından yok sayılan) `dart_defines.json` dosyası oluşturun:
   ```json
   {
     "SUPABASE_URL": "<proje-supabase-url>",
     "SUPABASE_ANON_KEY": "<proje-publishable-key>"
   }
   ```
4. Bağımlılıkları yükleyip çalıştırın:
   ```bash
   flutter pub get
   flutter run --dart-define-from-file=dart_defines.json
   ```

## Şifre Sıfırlama (Supabase URL Configuration)

Şifre sıfırlama e-postasındaki bağlantının Android uygulamasında **Yeni Şifre Belirle** ekranını açabilmesi için Supabase panelinde aşağıdaki ayarı yapın:

1. Supabase Dashboard → **Authentication → URL Configuration** bölümünü açın.
2. **Redirect URLs** listesine `ortak://reset-callback` adresini ekleyip kaydedin.
3. E-posta şablonunda (Reset Password) bağlantının bu redirect URL'yi kullanabildiğinden emin olun.

## Test ve CI/CD

Tüm birim ve widget testleri `FakeOrtakRepository` ile **%100 internetsiz** çalışır:

```bash
dart format --set-exit-if-changed .
flutter analyze
flutter test
```

- **CI (`.github/workflows/ci.yml`):** Format kontrolü, statik analiz, testler ve Android debug APK derlemesi.
- **CD (`.github/workflows/cd.yml`):** `v*.*.*` etiketlerinde `SUPABASE_URL` ve `SUPABASE_ANON_KEY` GitHub Secrets değerlerini `--dart-define` ile aktararak release APK/AAB üretir ve GitHub Release yayınlar.
- Yerel release uyumluluğu için `android/app/build.gradle.kts` içinde `isMinifyEnabled = false` ve `isShrinkResources = false` korunmaktadır.
