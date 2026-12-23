# AGENTS.md — Harcama Bölüştürme Projesi Kuralları

Bu dosya, `harcama_bolusturme` Flutter projesinde çalışan tüm geliştiriciler ve yapay zeka ajanları için bağlayıcı mimari, kalite ve sürüm kontrolü kurallarını tanımlar.

## 1. Ürün ve Mimari İlkeler

- **Offline-First (Çevrimdışı Öncelikli):** Uygulama tamamen cihaz içinde, internet bağlantısına ihtiyaç duymadan çalışır. Harici sunucu, bulut API veya uzaktan telemetri bağımlılığı eklenmez.
- **Flutter Material 3:** Tüm arayüzler Material 3 tasarım ilkelerine (`ThemeData`, `ColorScheme.fromSeed`, tutarlı tipografi ve erişilebilir dokunma alanları) uygun geliştirilir.
- **Yerel Veritabanı (`sqflite`):**
  - Kalıcı veri saklama yalnızca yerel SQLite (`sqflite`) ile yapılır.
  - Veritabanı her açıldığında `onConfigure` içinde **`PRAGMA foreign_keys = ON`** çalıştırılması zorunludur.
  - Şema değişiklikleri versiyonlu migration adımlarıyla (`onCreate` / `onUpgrade`) yönetilir.
- **Cihaz İçi OCR (`google_mlkit_text_recognition`):**
  - Fiş/fatura metin okuma işlemleri yalnızca cihaz içi Google ML Kit Text Recognition ile yapılır; görüntüler veya metinler harici bir servise gönderilmez.
  - `TextRecognizer` örnekleri iş bitiminde mutlaka `close()` ile serbest bırakılır.
- **Para ve Tarih Biçimlendirme:**
  - Tutar hesaplamalarında kayan nokta yuvarlama hatalarına karşı dikkatli olunur (mümkünse kuruş/int tabanlı veya tutarlı yuvarlama uygulanır) ve biçimlendirmelerde `intl` paketi kullanılır.

## 2. Katmanlı Klasör Yapısı

Kod organizasyonu `lib/` altında aşağıdaki katmanlı yapıya uymalıdır:

- `lib/models/` — Immutable veri modelleri, `toMap()` / `fromMap()` dönüşümleri ve domain tipleri.
- `lib/data/` — SQLite veritabanı yardımcısı (`DatabaseHelper`), tablo şemaları ve repository/DAO sınıfları (`foreign_keys = ON` burada garanti edilir).
- `lib/services/` — İş mantığı servisleri (ör. cihaz içi OCR servisi, fiş ayrıştırıcı, harcama bölüştürme/borç sadeleştirme hesaplayıcıları).
- `lib/screens/` — Tam ekran sayfalar ve ekran seviyesi durum yönetimi.
- `lib/widgets/` — Yeniden kullanılabilir, küçük ve test edilebilir UI bileşenleri.

Kurallar:
- `screens/` ve `widgets/` katmanları doğrudan ham SQL sorgusu yazmaz; `data/` veya `services/` üzerinden konuşur.
- `models/` katmanı Flutter UI (`material`) bağımlılığı taşımaz.

## 3. Git ve Conventional Commits Kuralları

- **`main` dalına doğrudan commit veya push yapılmaz.** Tüm geliştirmeler yeni bir dalda (`feat/...`, `fix/...`, `chore/...`, `refactor/...`, `test/...`, `docs/...`) yapılır ve Pull Request ile `main` dalına birleştirilir.
- Commit mesajları **Conventional Commits** standardına uymalıdır:
  - `feat: ...` (yeni özellik)
  - `fix: ...` (hata düzeltmesi)
  - `chore: ...` (yapılandırma, bağımlılık, bakım işleri)
  - `refactor: ...` (davranış değiştirmeyen kod iyileştirmesi)
  - `test: ...` (test ekleme veya güncelleme)
  - `docs: ...` (dokümantasyon değişiklikleri)
  - `ci: ...` (CI/CD iş akışı değişiklikleri)

## 4. Zorunlu Doğrulama Adımları

Her görev/değişiklik tamamlandığında, commit veya PR öncesinde aşağıdaki üç komutun **tamamı** hatasız geçmelidir:

```bash
dart format .
flutter analyze
flutter test
```

- `dart format .` sonrası biçimlendirme farkı bırakılmamalıdır.
- `flutter analyze` sıfır hata ve sıfır uyarı (0 issues) ile tamamlanmalıdır.
- `flutter test` mevcut tüm testleri geçmeli; yeni eklenen iş mantığı (özellikle bölüştürme, ayrıştırma ve veritabanı katmanı) birim testlerle kapsanmalıdır.
