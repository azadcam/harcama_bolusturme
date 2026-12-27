/// Uygulama genelindeki sade, suçlayıcı olmayan merkezi Türkçe mikro metinler.
abstract final class AppStrings {
  // Uygulama ve sekmeler
  static const String appName = 'Ortak';
  static const String brandLogoSemantics = 'Ortak bölünen sikke logosu';
  static const String navGroups = 'Gruplar';
  static const String navFeed = 'Akış';
  static const String navFriends = 'Arkadaşlar';
  static const String navProfile = 'Profil';
  static const String quickAddExpenseTooltip = 'Hızlı Harcama Ekle';

  // Kişi ekle ve davet paylaşımı
  static const String addPersonTitle = 'Kişi ekle';
  static const String addPersonSubtitle =
      'Son çalışılan kişilerden seçin, kullanıcı kodu ile arayın veya davet paylaşın.';
  static const String recentPeopleTitle = 'Son çalışılan kişiler';
  static const String recentPeopleEmpty =
      'Ortak gruplarınızda henüz başka kayıtlı kişi yok.';
  static const String addByUserCodeTitle = 'Kullanıcı kodu ile ekle';
  static const String userCodeLabel = 'Kullanıcı kodu';
  static const String userCodeHint = 'Örn. ORT-2002';
  static const String userCodeNotFound =
      'Bu kullanıcı kodu ile eşleşen bir kişi bulunamadı.';
  static const String copyUserCodeTooltip = 'Kullanıcı kodunu kopyala';
  static const String qrAndInviteTitle = 'QR kodun ve davet paylaşımı';
  static const String shareInviteButton = 'Davet metnini paylaş';
  static const String shareUserCodeHint =
      'Arkadaşlarınız sizi bu kullanıcı kodu veya QR kod ile ekleyebilir.';
  static const String savedPeopleTitle = 'Kayıtlı kişiler';
  static const String savedPeopleEmptyTitle = 'Henüz kayıtlı kişi yok';
  static const String savedPeopleEmptySubtitle =
      'Yukarıdan kullanıcı kodu arayarak kişi ekleyebilir veya QR kodunuzu paylaşabilirsiniz.';
  static const String addToGroupButton = 'Gruba ekle';
  static const String addToPeopleButton = 'Kişilere ekle';
  static const String addedTag = 'Ekli';
  static const String inGroupTag = 'Grupta';
  static const String searchButton = 'Ara';
  static const String addButton = 'Ekle';
  static const String removePersonTooltip = 'Kişiyi çıkar';
  static String startGroupWithSelected(int count) =>
      'Seçilenlerle Grup Başlat ($count)';
  static String inviteShareText(String fullName, String userCode) =>
      'Ortak uygulamasında $fullName ile harcama paylaşmak için kullanıcı kodu: $userCode';

  // Özet ve bakiye durumları (suçlayıcı olmayan doğal ton)
  static const String overallSummary = 'Genel Durum';
  static const String totalExpenseLabel = 'Toplam harcama';
  static const String totalReceivable = 'Toplam Alacak';
  static const String totalDebt = 'Toplam Borç';
  static const String receivableStatus = 'Alacaklı';
  static const String debtorStatus = 'Ödemen var';
  static const String settledStatus = 'Dengede';
  static const String pendingApprovalStatus = 'Onay Bekliyor';
  static String pendingApprovalsBanner(int count) =>
      'Bekleyen onaylar ($count)';
  static const String pendingApprovalsActionHint =
      'İncelemek ve onaylamak için dokunun';
  static const String pendingGuestClaimsHeader =
      'Bekleyen Misafir Eşleşme Talepleri';
  static const String guestClaimApprovedMessage =
      'Misafir üye hesaba bağlandı.';
  static const String guestClaimRejectedMessage = 'Eşleşme talebi reddedildi.';
  static const String paymentWaiting = 'Ödeme bekleniyor';
  static const String partialPaymentStatus = 'Kısmi Ödeme';
  static const String editedLabel = 'Düzenlendi';

  // Aksiyonlar
  static const String pay = 'Öde';
  static const String recordPayment = 'Ödemeyi kaydet';
  static const String recordGuestPaymentTitle = 'Misafir Ödemesini Kaydet';
  static const String recordPartialPayment = 'Kısmi Ödemeyi Kaydet';
  static const String amountToRecordLabel = 'Kaydedilecek Tutar (₺)';
  static const String amountToRecordShort = 'Kaydedilecek';
  static const String fullPaymentLabel = 'Tam Ödeme';
  static const String guestPaymentRecorded =
      'Misafir ödemesi kaydedildi ve bakiye güncellendi.';
  static const String guestPartialPaymentRecorded =
      'Kısmi misafir ödemesi kaydedildi ve bakiye güncellendi.';
  static const String paymentAmountPositiveError =
      'Ödeme tutarı 0,00 ₺ değerinden büyük olmalıdır.';
  static const String completedSettlementsTitle = 'Tamamlanan Ödemeler';
  static const String cancelSettlement = 'Ödemeyi iptal et';
  static const String cancelSettlementConfirmTitle = 'Ödemeyi İptal Et';
  static const String cancelSettlementConfirmBody =
      'Bu ödeme kaydını iptal etmek istiyor musunuz? Bakiyeler ödeme öncesindeki hâline döner.';
  static const String settlementCancelled =
      'Ödeme kaydı iptal edildi ve bakiyeler güncellendi.';
  static const String cancel = 'Vazgeç';
  static const String remind = 'Hatırlat';
  static const String approve = 'Onayla';
  static const String reject = 'Reddet';
  static const String retry = 'Tekrar Dene';
  static const String copyIban = "IBAN'ı Kopyala";
  static const String copyAmount = 'Tutarı Kopyala';
  static const String copied = 'Kopyalandı';

  // Ödeme yöntemi, not ve dekont
  static const String paymentMethodLabel = 'Ödeme yöntemi';
  static const String paymentMethodCash = 'Nakit';
  static const String paymentMethodTransfer = 'Havale/EFT';
  static const String paymentMethodOther = 'Diğer';
  static const String paymentNoteLabel = 'Not (opsiyonel)';
  static const String paymentNoteHint =
      'Örn. Banka açıklaması veya elden teslim';
  static const String addPaymentReceipt = 'Dekont ekle';
  static const String changePaymentReceipt = 'Dekontu değiştir';
  static const String removePaymentReceipt = 'Dekontu kaldır';
  static const String paymentReceiptSelected = 'Dekont seçildi';
  static const String viewPaymentReceipt = 'Dekontu gör';
  static const String paymentReceiptTitle = 'Ödeme Dekontu';
  static const String paymentReceiptUnavailable =
      'Dekont görüntüsü şu anda açılamadı.';
  static const String pickFromCamera = 'Kamera ile Çek';
  static const String pickFromGallery = 'Galeriden Seç';

  // Uyarılar ve bilgilendirmeler
  static const String ibanNameMatchWarning =
      'Transfer öncesi alıcı adının banka ekranıyla eşleştiğini kontrol edin.';
  static const String allSettled = 'Tüm hesaplar dengede!';
  static const String remainingDebtLabel = 'Kalan borç';
  static const String lastUsedGroup = 'Son kullanılan';

  // Harcama bölüşüm modları
  static const String splitEqual = 'Eşit';
  static const String splitCustom = 'Özel Tutar';
  static const String splitPercent = 'Yüzde (%)';
  static const String splitPreviewTitle = 'Kişi Başı Pay Önizlemesi';
  static const String equalSplitEnterAmountHint =
      'Kişi başı eşit pay önizlemesi için tutar girin.';
  static const String equalSplitSelectParticipantHint =
      'Pay önizlemesi için en az bir katılımcı seçin.';

  // Üye rol ve durum etiketleri
  static const String selfTag = '(Ben)';
  static const String guestTag = '(misafir)';
  static const String leftTag = '(Ayrıldı)';

  // Akış zaman ve grup etiketleri
  static const String youLabel = 'Sen';
  static const String justNow = 'Az önce';
  static const String today = 'Bugün';
  static const String yesterday = 'Dün';
  static const String defaultGroupLabel = 'Grup';
  static String minutesAgo(int minutes) => '$minutes dk önce';
  static String hoursAgo(int hours) => '$hours saat önce';

  // Şifre sıfırlama
  static const String forgotPassword = 'Şifremi unuttum';
  static const String resetPasswordTitle = 'Şifre Sıfırlama';
  static const String resetPasswordDescription =
      'Kayıtlı e-posta adresinizi girin; şifre sıfırlama bağlantısını gönderelim.';
  static const String sendResetLink = 'Sıfırlama Bağlantısı Gönder';
  static const String resetLinkSent =
      'Şifre sıfırlama bağlantısı e-posta adresinize gönderildi. Gelen kutunuzu ve spam klasörünü kontrol edin.';
  static const String setNewPasswordTitle = 'Yeni Şifre Belirle';
  static const String setNewPasswordDescription =
      'Hesabınız için en az 6 karakterden oluşan yeni bir şifre belirleyin.';
  static const String newPasswordLabel = 'Yeni Şifre';
  static const String confirmNewPasswordLabel = 'Yeni Şifre (Tekrar)';
  static const String updatePasswordButton = 'Şifreyi Güncelle';
  static const String passwordMinLengthError =
      'Şifre en az 6 karakter olmalıdır.';
  static const String passwordMismatchError = 'Şifreler birbiriyle eşleşmiyor.';
  static const String passwordUpdatedMessage =
      'Şifreniz güncellendi. Yeni şifrenizle devam edebilirsiniz.';
  static const String invalidEmailError = 'Geçerli bir e-posta adresi girin.';

  // Profil ve ödeme bilgileri (sade Türkçe, jargonsuz)
  static const String profileAndPaymentTitle = 'Profil ve Ödeme Bilgileri';
  static const String ibanLabel = 'IBAN';
  static const String savedIbanLabel = 'Kayıtlı IBAN';
  static const String ibanChangeHint = 'Değiştirmek için yeni IBAN girin';
  static const String ibanStatusValid = 'Geçerli IBAN';
  static const String ibanStatusInvalidCheckDigit = 'Hatalı kontrol hanesi';
  static const String ibanStatusInvalidFormat =
      'Geçersiz IBAN biçimi (TR + 24 rakam)';
  static String ibanStatusIncomplete(int remaining) =>
      'Eksik hane ($remaining hane daha girin)';
  static String ibanSuggestedBank(String bankName) =>
      'Önerilen banka: $bankName';
  static const String showIban = 'Göster';
  static const String hideIban = 'Gizle';
  static const String downloadMyData = 'Verilerimi indir';
  static const String dataPrivacyTitle = 'Veri ve Gizlilik';
  static const String dataPrivacySubtitle =
      'Profil, kişi ve grup özetlerinizi güvenli dosya olarak indirin.';
  static const String dataExportReadyMessage =
      'Verileriniz indirilmek üzere hazırlandı.';
  static const String exportFileSubject = 'Ortak Verilerim';
  static const String exportFileName = 'ortak_verilerim.json';

  // Kişi ekstresi ("Neden bu tutar?")
  static const String whyThisAmount = 'Neden bu tutar?';
  static const String memberStatementTitle = 'Kişi Ekstresi';
  static const String statementPaidExpenses = 'Ödediği harcamalar';
  static const String statementOwnShares = 'Harcama payları';
  static const String statementSentPayments = 'Yaptığı ödemeler';
  static const String statementReceivedPayments = 'Aldığı ödemeler';
  static const String statementHowCalculatedTitle = 'Bu tutar nasıl oluştu?';
  static const String statementChainTitle = 'Sadeleştirilmiş Borç Zinciri';
  static const String statementChainExplanation =
      'Her üyenin net bakiyesi (ödediği harcamalar + yaptığı ödemeler − kendi payları − aldığı ödemeler) üzerinden hesaplanır. Önerilen transferler en az ödeme sayısıyla tüm net bakiyeleri sıfıra indirir.';
  static const String statementBreakdownTitle = 'Kalem Kalem Döküm';
  static const String statementRunningBalance = 'Kümülatif bakiye';
  static const String statementEmpty =
      'Bu üye için aktif harcama veya ödeme kaydı yok.';
  static const String statementEntryPaid = 'Harcama ödedi';
  static const String statementEntryShare = 'Harcama payı';
  static const String statementEntrySentPayment = 'Ödeme yaptı';
  static const String statementEntryReceivedPayment = 'Ödeme aldı';
  static const String statementGroupBalancesTitle = 'Grup Net Bakiyeleri';
  static const String statementTransfersTitle = 'Önerilen Transfer Zinciri';
  static const String statementNoTransfers =
      'Tüm hesaplar dengede; transfer gerekmiyor.';

  // Harcama arama ve filtreleme
  static const String expenseSearchHint = 'Harcama veya not ara...';
  static const String filterButtonLabel = 'Filtrele';
  static const String clearFilters = 'Filtreleri temizle';
  static const String filterPersonLabel = 'Kişi';
  static const String filterCategoryLabel = 'Kategori';
  static const String filterDateRangeLabel = 'Tarih aralığı';
  static const String filterAmountRangeLabel = 'Tutar aralığı (₺)';
  static const String filterMinAmountHint = 'Min ₺';
  static const String filterMaxAmountHint = 'Max ₺';
  static const String filterAllOption = 'Tümü';
  static const String filterSelectDateRange = 'Tarih seç';
  static const String filterPresetLast7Days = 'Son 7 gün';
  static const String filterPresetLast30Days = 'Son 30 gün';
  static const String filterPresetThisMonth = 'Bu ay';
  static const String filterEmptyTitle = 'Eşleşen harcama bulunamadı';
  static const String filterEmptySubtitle =
      'Arama veya filtre kriterlerini değiştirip tekrar deneyin.';
  static String activeFiltersCount(int count) => '$count aktif filtre';

  // İlk kullanım (Onboarding) ve boş ana sayfa
  static const String onboardingSkip = 'Atla';
  static const String onboardingNext = 'İleri';
  static const String onboardingStart = 'Başla';
  static const String onboardingStep1Title =
      'Grup oluştur ve arkadaşlarını ekle';
  static const String onboardingStep1Subtitle =
      'Ev, tatil veya etkinlik gruplarını saniyeler içinde aç; davet koduyla veya misafir olarak herkesi ekle.';
  static const String onboardingStep2Title =
      'Harcamaları saniyeler içinde bölüştür';
  static const String onboardingStep2Subtitle =
      'Eşit, özel tutar veya yüzdeyle paylaştır; kuruş hassasiyetiyle kalan farkı anında gör.';
  static const String onboardingStep3Title =
      'IBAN ve şeffaf hesaplaşmayla kolayca kapat';
  static const String onboardingStep3Subtitle =
      'En az transferle borçları sadeleştir, IBAN ve ödeme onayıyla güvenle kapat.';
  static const String emptyActiveGroupsTitle = 'Henüz aktif grubun yok';
  static const String emptyActiveGroupsSubtitle =
      'Ev arkadaşların, tatil veya ortak masraflar için ilk grubunu oluştur ya da davet koduyla katıl.';
  static const String createFirstGroup = 'İlk grubunu oluştur';
  static const String joinByCode = 'Kodla katıl';

  // Silme sonrası geri alma
  static const String expenseDeletedMessage = 'Harcama silindi';
  static const String undoAction = 'Geri al';
  static const String expenseRestoredMessage = 'Harcama geri alındı.';
}
