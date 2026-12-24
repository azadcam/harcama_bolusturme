# Ortak (v2.0)

**Ortak**, arkadaş grupları ve ev arkadaşları için geliştirilmiş; **Supabase** tabanlı, çok kullanıcılı, cihaz içi fiş tarama destekli modern fintech harcama bölüştürme uygulamasıdır.

## Öne Çıkan Özellikler

- **Çok Kullanıcılı Supabase Altyapısı ve IBAN Gizliliği (RLS):**
  - E-posta/şifre ile kayıt ve giriş, kayıt sırasında otomatik benzersiz `user_code` (`ORT-XXXX`) üretimi.
  - Sıkı Row Level Security (RLS) politikaları sayesinde IBAN, banka adı ve hesap sahibi bilgileri **yalnızca kullanıcının kendisine ve ortak grupta bulunduğu kişilere** görünür.
  - Güvenli `search_user_by_code` ve `get_my_friends` RPC fonksiyonları yabancı aramalarda yalnızca ad ve kullanıcı kodu döndürür.
- **Modern Fintech Arayüzü ve 5'li Alt Gezinme Çubuğu:**
  - Aydınlık (`#F7F8FA`, ince çerçeveli beyaz kartlar, `#0F766E` zümrüt yeşili) ve karanlık mod (`shared_preferences` ile kalıcı), tutarlarda `FontFeature.tabularFigures()`.
  - Sekmeler: **Gruplar**, **Akış**, ortada **`+` Hızlı Harcama Ekle**, **Arkadaşlar** ve **Profil**.
- **Ortak Gruplar, Misafir Üyeler ve Canlı Senkronizasyon:**
  - Tüm aktif gruplar üzerinden **Genel Durum** (toplam alacak, borç ve net bakiye) özeti.
  - Aktif / Arşivlenmiş filtreleme, 6 haneli davet kodu + QR kod paylaşımı, arkadaşlardan tek dokunuşla seçim ve uygulamasız **misafir üye** desteği.
  - Supabase Realtime ile harcama, üye ve ödeme taleplerinin anlık güncellenmesi.
- **3 Dokunuşta Harcama Ekleme, Gelişmiş Bölüştürme ve OCR:**
  - Büyük puntolu tutar alanı, yatay kategori seçici, **Eşit | Özel Tutar | Yüzde (%)** bölüştürme (`DebtSimplifier` kuruş tabanlı hesaplama).
  - Cihaz içi `google_mlkit_text_recognition` + Türkçe `ReceiptParser` ile kamera/galeriden fiş tarama; görseller Supabase Storage (`receipts` private bucket) içinde yalnızca grup üyelerine açık saklanır.
- **IBAN Ödeme Paneli ve İki Aşamalı Ödeme Onayı:**
  - Borçlu satırda **Öde** → banka, hesap sahibi, 4'lü blok IBAN, tek tıkla kopyalama ve **Ödemeyi Yaptım (Onaya Gönder)**.
  - Alacaklı **Akış** veya **Hesaplaşma** ekranından **Onayla** dediğinde `is_settlement = true` kaydı oluşur ve geçmiş silinmeden borç sıfırlanır; **Reddet** talebi kapatır.
  - Alacaklı satırda **`share_plus` ile "Hatırlat"** (hazır Türkçe mesaj + IBAN paylaşımı).
- **Gelişmiş İstatistikler (`fl_chart`):**
  - **Bu Ay Kendi Toplam Payın** özet kartı, kategori bazlı pasta grafik ve kişi bazlı ödeme sütun grafiği (mahsuplaşma kayıtları hariç).

## Klasör Mimarisi

```text
lib/
├── main.dart                # Supabase başlatma, hata yakalama ve tema bağlantısı
├── theme/app_theme.dart     # Fintech aydınlık/karanlık tasarım sistemi
├── models/                  # Domain modelleri (profil, arkadaş, grup, harcama, talep, log)
├── data/                    # OrtakRepository soyutlaması, SupabaseOrtakRepository ve yerel DatabaseHelper
├── services/                # DebtSimplifier, ReceiptParser, OcrService, StatsCalculator, IbanHelper, ThemeController
├── screens/                 # Auth, HomeShell, Gruplar, Grup Detay, Harcama Ekle, Akış, Arkadaşlar, Profil, İstatistik
└── widgets/                 # Settlement görünümü, IBAN ödeme paneli, fiş görüntüleyici, iskelet yükleme/avatar
supabase/schema.sql          # Tek seferde çalıştırılabilir PostgreSQL şeması, trigger, RPC, RLS ve Storage politikaları
```

## Kurulum (Supabase + Yerel Geliştirme)

1. `supabase/schema.sql` dosyasını Supabase SQL Editor içinde tek seferde çalıştırın.
2. Proje kökünde (git tarafından yok sayılan) `dart_defines.json` dosyası oluşturun:
   ```json
   {
     "SUPABASE_URL": "<proje-supabase-url>",
     "SUPABASE_ANON_KEY": "<proje-publishable-key>"
   }
   ```
3. Bağımlılıkları yükleyip çalıştırın:
   ```bash
   flutter pub get
   flutter run --dart-define-from-file=dart_defines.json
   ```

## Test ve CI/CD

Tüm birim ve widget testleri `FakeOrtakRepository` ve bellek içi SQLite (`sqflite_common_ffi`) ile **%100 internetsiz** çalışır:

```bash
dart format .
flutter analyze
flutter test
```

- **CI (`.github/workflows/ci.yml`):** Format kontrolü, statik analiz, testler ve Android debug APK derlemesi.
- **CD (`.github/workflows/cd.yml`):** `v*.*.*` etiketlerinde `SUPABASE_URL` ve `SUPABASE_ANON_KEY` GitHub Secrets değerlerini `--dart-define` ile aktararak release APK/AAB üretir ve GitHub Release yayınlar.
- Yerel release uyumluluğu için `android/app/build.gradle.kts` içinde `isMinifyEnabled = false` ve `isShrinkResources = false` korunmaktadır.
