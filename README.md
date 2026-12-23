# Harcama Bölüştürme

İnternet bağlantısına ihtiyaç duymadan (%100 offline-first) çalışan, Flutter Material 3 tabanlı ortak harcama, fiş tarama ve borç sadeleştirme uygulaması.

## Amaç ve Çözülen Problem

Ev arkadaşları, tatil grupları veya ortak etkinliklerde kimin ne kadar harcadığını ve kime ne kadar borçlu olduğunu takip etmek zamanla karmaşıklaşır. Bu uygulama tüm verileri yalnızca cihaz içi SQLite veritabanında saklayarak harici sunucu veya hesap gerektirmeden:

- Ortak harcamaları kişi ve kategori bazında kayıt altına alır,
- Fiş fotoğraflarını cihaz içinde okuyup form alanlarını otomatik doldurur,
- Grup içi borç ağını en az sayıda transfer önerisine indirger,
- Ödemeleri harcama geçmişini silmeden mahsuplaşma kaydı olarak işler.

## Ekran Akışı (5 Ekran)

1. **Gruplar Ekranı (`GroupsScreen`)** — Grup kartlarını (üye sayısı ve toplam harcama), yeni grup oluşturma diyaloğunu ve onaylı grup silme akışını içerir.
2. **Grup Detay / Harcamalar (`GroupDetailScreen`)** — Kronolojik harcama listesi, üye yönetimi alt paneli (ekleme/silme), sola kaydırarak onaylı harcama silme ve harcama detayında varsa fiş fotoğrafını yakınlaştırarak görüntüleme (`ReceiptImageViewer`) sağlar.
3. **Harcama Ekleme (`AddExpenseScreen`)** — Başlık, tutar, kategori (`Market`, `Fatura`, `Yemek`, `Ulaşım`, `Diğer`), tarih, ödeyen kişi, ortak üyeler ve eşit/özel pay bölüştürme doğrulamalarını barındırır. Kamera veya galeriden cihaz içi fiş tarama akışı bu ekrandan başlatılır.
4. **Hesaplaşma (`SettlementView`)** — Üstte kişi bazlı net bakiyeleri (alacaklı yeşil, borçlu kırmızı), altta minimum transfer önerilerini gösterir. **Ödendi** butonu onay sonrası `is_settlement = 1` mahsuplaşma kaydı ekler ve borcu geçmişi silmeden sıfırlar.
5. **İstatistik (`StatsScreen`)** — `fl_chart` kullanarak toplam/ortalama/adet özet kartlarını, kategori bazlı pasta grafiğini ve kişi bazlı toplam ödeme sütun grafiğini (mahsuplaşma kayıtları hariç) gösterir.

## Teknik Özellikler

- **SQLite Veritabanı (`sqflite`):** 4 ilişkili tablo (`groups`, `members`, `expenses`, `expense_splits`). Her açılışta `PRAGMA foreign_keys = ON` zorunludur, silme işlemleri `ON DELETE CASCADE` ile tutarlı kalır ve harcama ile paylar tek `db.transaction` içinde atomik kaydedilir.
- **Borç Sadeleştirme (`DebtSimplifier`):** Greedy Net Balance algoritması tüm hesaplamaları kuruş (`int`) üzerinden yapar; yuvarlama artıklarından kaynaklanan sonsuz döngü riski olmadan en fazla `N - 1` transfer üretir. `splitEqually` artık kuruşları ilk katılımcılara dağıtır.
- **Cihaz İçi OCR (`OcrService` + `ReceiptParser`):** `google_mlkit_text_recognition` (Latin script, `close()` garantili) ve `image_picker` ile çalışır. Saf Dart ayrıştırıcısı Türkçe market fişlerinden `TOPLAM` / `GENEL TOPLAM` (yedekte en yüksek parasal tutar), tarih (`GG.AA.YYYY` / `GG/AA/YYYY` / `GG-AA-YYYY`) ve işletme adını çıkarır.
- **Çevrimdışı Çalışma ve İzinler:** Android manifest dosyasında `INTERNET` izni yoktur; yalnızca kamera ve galeri erişimi tanımlıdır.

## Klasör Mimarisi

```text
lib/
├── main.dart            # Uygulama girişi ve Material 3 tema yapılandırması
├── models/              # Immutable domain modelleri (Group, Member, Expense, ExpenseSplit)
├── data/                # SQLite DatabaseHelper, şema ve atomik CRUD/mahsuplaşma metotları
├── services/            # Saf Dart iş mantığı (DebtSimplifier, ReceiptParser, StatsCalculator, formatters) ve OcrService
├── screens/             # Ana ekranlar (GroupsScreen, GroupDetailScreen, AddExpenseScreen, StatsScreen)
└── widgets/             # Yeniden kullanılabilir bileşenler (SettlementView, ReceiptImageViewer)
```

### Kullanılan Paketler

| Paket | Kullanım Amacı |
| --- | --- |
| `material_ui` | Material 3 arayüz bileşenleri |
| `sqflite` / `path` | Yerel SQLite veritabanı ve dosya yolu yönetimi |
| `google_mlkit_text_recognition` | Cihaz içi OCR metin tanıma |
| `image_picker` | Kamera ve galeriden fiş görseli seçimi |
| `fl_chart` | Kategori pasta grafiği ve kişi bazlı ödeme sütun grafiği |
| `intl` | Türkçe para (`₺`) ve tarih (`dd.MM.yyyy`) biçimlendirme |
| `sqflite_common_ffi` *(dev)* | Bellek içi SQLite birim ve widget testleri |

## Kurulum ve Test

```bash
flutter pub get
flutter run
```

Her değişiklik öncesinde zorunlu doğrulama komutları:

```bash
dart format .
flutter analyze
flutter test
```

## GitHub Flow ve CI/CD Süreci

- `main` dalına doğrudan commit/push yapılmaz. Her geliştirme yeni bir dalda (`feat/...`, `fix/...`, `docs/...`, `chore/...`) Conventional Commits standardıyla yapılır ve Pull Request üzerinden squash merge edilir.
- **CI (`.github/workflows/ci.yml`):** `main` hedefli push ve PR'larda `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, `flutter test` ve Android debug APK derlemesini çalıştırır.
- **CD (`.github/workflows/cd.yml`):** `v*.*.*` biçimindeki sürüm etiketlerinde doğrulama adımlarından sonra Android release APK ve AAB üretir, artifact olarak yükler ve GitHub Release yayınlar.
