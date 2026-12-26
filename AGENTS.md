# AGENTS.md — Ortak Projesi Kuralları

Bu dosya, `harcama_bolusturme` (**Ortak**) Flutter + Supabase projesinde çalışan tüm geliştiriciler ve yapay zeka ajanları için bağlayıcı mimari, veri bütünlüğü, gizlilik ve sürüm kontrolü kurallarını tanımlar.

## 1. Ürün ve Mimari İlkeler

- **Backend (Supabase):** Uygulama çok kullanıcılıdır ve kimlik doğrulama, veri saklama, dosya depolama (`receipts` private bucket) ve gerçek zamanlı senkronizasyon için **Supabase** (Auth, PostgreSQL, RLS, RPC, Storage, Realtime) kullanır.
- **Sırlar ve Yapılandırma:** `SUPABASE_URL` ve `SUPABASE_ANON_KEY` değerleri **asla** kaynak koduna gömülmez; `String.fromEnvironment(...)` ile okunur, yerelde `.gitignore` içindeki `dart_defines.json` dosyasından, CD sürecinde GitHub Secrets üzerinden aktarılır. Gerçek IBAN, şifre veya anahtar commit edilmez.
- **Flutter Material 3:** Tüm arayüzler Material 3 tasarım ilkelerine (`AppTheme.light()` / `AppTheme.dark()`, `FontFeature.tabularFigures()`) uygun geliştirilir. Kullanıcıya gösterilen tüm metinler **Türkçe**, sınıf/fonksiyon/değişken adları **İngilizce** olur.
- **Finansal Hesaplamalar (Kuruş Bazlı):**
  - Para tutarlarında **asla `double` eşitlik karşılaştırması veya kayan nokta toleransı** kullanılmaz.
  - İstemcide tüm parasal hesaplar tam sayı kuruş (`int`, `DebtSimplifier.toKurus`), yüzdeler baz puan (`100.00% = 10000`) üzerinden yürütülür.
  - PostgreSQL tarafında tutarlar `numeric(12,2)` olarak saklanır; pay toplamı = harcama toplamı değişmezi `DEFERRABLE INITIALLY DEFERRED` constraint trigger ile korunur.
- **Veri Bütünlüğü ve Yetkilendirme:**
  - Çok adımlı yazma işlemleri (harcama + paylar, ödeme onayı/reddi, üye ayrılma) tek PostgreSQL transaction'ında çalışan RPC fonksiyonları (`create_expense_with_splits`, `approve_settlement_request`, `reject_settlement_request`, `leave_or_remove_group_member`) üzerinden yürütülür.
  - Ödeme onay ve red işlemlerini yalnızca alacaklı (`to_member_id` kullanıcısı) yapabilir; borçlu kendi talebini onaylayamaz ve çift onay atomik durum geçişiyle engellenir.
  - Grup üyeleri fiziksel silinmez; bakiyesi kuruş bazında 0 ise `left_at` alanı ile soft leave uygulanır ve geçmiş harcamalar `ON DELETE RESTRICT` ile korunur.
- **Cihaz İçi OCR (`google_mlkit_text_recognition`):**
  - Fiş/fatura metin okuma işlemleri yalnızca cihaz içi Google ML Kit Text Recognition ve saf Dart `ReceiptParser` ile yapılır.
  - `TextRecognizer` örnekleri iş bitiminde mutlaka `close()` ile serbest bırakılır.
  - Fiş görselleri yalnızca ilgili grup üyelerinin erişebildiği özel `receipts` bucket'ında tutulur.
- **KVKK ve Gizlilik:**
  - Kayıt sırasında KVKK aydınlatma metni onayı zorunludur.
  - IBAN kaydı veya değişikliğinde açık rıza onayı alınır; yabancı aramalarda yalnızca ad soyad ve kullanıcı kodu (`user_code`) döndürülür.
- **Veritabanı Migrasyonları:**
  - `supabase/schema.sql` temel şeması bozulmadan tüm şema/RPC/RLS değişiklikleri `supabase/migrations/` altında sıra numaralı SQL dosyaları (`001_...sql`, `002_...sql`, ...) olarak eklenir.

## 2. Katmanlı Klasör Yapısı

```text
lib/
├── constants/    # Sabit metinler (ör. KVKK aydınlatma ve rıza metinleri)
├── theme/        # Material 3 aydınlık/karanlık fintech tasarım sistemi
├── models/       # Immutable domain modelleri (UI bağımlılığı taşımaz)
├── data/         # OrtakRepository soyutlaması ve SupabaseOrtakRepository
├── services/     # İş mantığı servisleri (DebtSimplifier, StatsCalculator, ReceiptParser, OcrService, IbanHelper, ThemeController, UserDataExportService, SupabaseConfig)
├── screens/      # Tam ekran sayfalar ve ekran seviyesi durum yönetimi
└── widgets/      # Yeniden kullanılabilir, test edilebilir UI bileşenleri
supabase/
├── schema.sql    # Temel PostgreSQL şeması
└── migrations/   # Sıra numaralı SQL migrasyon dosyaları
```

Kurallar:
- `screens/` ve `widgets/` katmanları **doğrudan Supabase çağrısı yapmaz**; tüm veri erişimi `OrtakRepository` üzerinden geçer.
- `models/` katmanı Flutter UI (`material_ui`) bağımlılığı taşımaz.

## 3. Git ve Conventional Commits Kuralları

- **`main` dalına doğrudan commit veya push yapılmaz.** Tüm geliştirmeler yeni bir dalda (`feat/...`, `fix/...`, `chore/...`, `refactor/...`, `test/...`, `docs/...`) yapılır ve Pull Request ile `main` dalına birleştirilir.
- Commit mesajları **Conventional Commits** standardına uyar (`feat:`, `fix:`, `refactor:`, `chore:`, `test:`, `docs:`, `ci:`).

### Otomatik `gh` CLI Geliştirme Akışı

1. `git checkout main && git pull origin main && git checkout -b <dal-adi>` ile güncel `main` dalından yeni dal aç.
2. Geliştirmeyi, gerekiyorsa `supabase/migrations/*.sql` dosyasını ve birim/widget testlerini tamamla.
3. Yerel doğrulamaları çalıştır (`dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test`); sıfır hata ve sıfır uyarı almadan ilerleme.
4. Conventional Commits formatında commit at ve `git push -u origin <dal-adi>` ile gönder.
5. `gh pr create --base main --head <dal-adi> --title "<baslik>" --body "<ozet>"` ile Pull Request aç.
6. `gh pr checks --watch` ile GitHub Actions CI kontrollerini bekle. Kırmızı yanarsa `gh run view <run-id> --log-failed` ile hatayı incele, aynı dalda düzelt, yerel doğrulamalardan geçirip tekrar push'la ve yeşil olana kadar takip et.
7. Tüm CI kontrolleri yeşil olunca `gh pr merge --squash --delete-branch` ile PR'ı birleştir ve uzak dalı sil.
8. `git checkout main && git pull origin main` ile yerel `main` dalını eşitle.

## 4. Zorunlu Doğrulama Adımları

Her görev/değişiklik tamamlandığında, commit veya PR öncesinde aşağıdaki komutların **tamamı** hatasız geçmelidir:

```bash
dart format --set-exit-if-changed .
flutter analyze
flutter test
```

- Testlerin tamamı `FakeOrtakRepository` ile **%100 internetsiz** ortamda çalışabilmelidir.
- `flutter analyze` sıfır hata ve sıfır uyarı (0 issues) ile tamamlanmalıdır.
