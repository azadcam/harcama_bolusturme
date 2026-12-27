enum IbanValidationStatus {
  empty,
  incomplete,
  invalidFormat,
  invalidCheckDigit,
  valid,
}

abstract final class IbanHelper {
  static final RegExp _turkishIbanPattern = RegExp(r'^TR\d{24}$');
  static final RegExp _turkishBankCodePattern = RegExp(r'^TR\d{7}');
  static final RegExp _turkishPartialDigitsPattern = RegExp(r'^TR\d*$');
  static final BigInt _mod97Divisor = BigInt.from(97);

  /// Türkiye Bankalar Birliği / TCMB 5 haneli banka kodlarından banka adı
  /// eşleşmesi (TR + 2 kontrol hanesinden sonraki 5 rakam).
  static const Map<String, String> turkishBankCodes = {
    '00010': 'Ziraat Bankası',
    '00012': 'Halkbank',
    '00015': 'VakıfBank',
    '00032': 'TEB',
    '00046': 'Akbank',
    '00059': 'Şekerbank',
    '00062': 'Garanti BBVA',
    '00064': 'İş Bankası',
    '00067': 'Yapı Kredi',
    '00099': 'ING',
    '00103': 'Fibabanka',
    '00111': 'QNB',
    '00123': 'HSBC',
    '00124': 'Alternatif Bank',
    '00125': 'Burgan Bank',
    '00134': 'DenizBank',
    '00135': 'Anadolubank',
    '00143': 'Aktif Bank',
    '00146': 'Odea Bank',
    '00157': 'Enpara / QNB',
    '00203': 'Albaraka Türk',
    '00205': 'Kuveyt Türk',
    '00206': 'Türkiye Finans',
    '00209': 'Ziraat Katılım',
    '00210': 'Vakıf Katılım',
    '00211': 'Emlak Katılım',
  };

  /// Boşluk, tire ve küçük harfleri temizleyerek IBAN'ı normalize eder.
  static String normalize(String input) {
    return input.replaceAll(RegExp(r'[\s\-]+'), '').toUpperCase();
  }

  /// Geçerli prefix'e sahip Türk IBAN'ından 5 haneli banka kodunu çıkarır.
  static String? extractBankCode(String iban) {
    final normalized = normalize(iban);
    if (!_turkishBankCodePattern.hasMatch(normalized)) {
      return null;
    }
    return normalized.substring(4, 9);
  }

  /// Türk IBAN'ındaki 5 haneli banka koduna göre banka adı önerir.
  /// Banka kodu tanınmıyorsa veya IBAN yeterince uzun değilse `null` döner.
  static String? suggestBankName(String iban) {
    final bankCode = extractBankCode(iban);
    if (bankCode == null) return null;
    return turkishBankCodes[bankCode];
  }

  /// Türk IBAN girişini canlı geri bildirim için sınıflandırır.
  static IbanValidationStatus inspectTurkishIban(String input) {
    final normalized = normalize(input);
    if (normalized.isEmpty) {
      return IbanValidationStatus.empty;
    }
    if (normalized.length == 1) {
      return normalized == 'T'
          ? IbanValidationStatus.incomplete
          : IbanValidationStatus.invalidFormat;
    }
    if (!normalized.startsWith('TR') ||
        !_turkishPartialDigitsPattern.hasMatch(normalized) ||
        normalized.length > 26) {
      return IbanValidationStatus.invalidFormat;
    }
    if (normalized.length < 26) {
      return IbanValidationStatus.incomplete;
    }
    return isValidTurkishIban(normalized)
        ? IbanValidationStatus.valid
        : IbanValidationStatus.invalidCheckDigit;
  }

  /// Türk IBAN formatını (`TR` + 24 rakam) ve ISO 13616 mod-97 kontrol
  /// basamağını doğrular.
  static bool isValidTurkishIban(String input) {
    final normalized = normalize(input);
    if (!_turkishIbanPattern.hasMatch(normalized)) {
      return false;
    }

    // ISO 7064 mod 97-10 kontrol basamağı yalnızca 02..98 aralığında olabilir.
    final checkDigits = int.parse(normalized.substring(2, 4));
    if (checkDigits < 2 || checkDigits > 98) {
      return false;
    }

    final rearranged = normalized.substring(4) + normalized.substring(0, 4);
    final numericBuffer = StringBuffer();
    for (final codeUnit in rearranged.codeUnits) {
      if (codeUnit >= 65 && codeUnit <= 90) {
        // 'A' (65) -> 10 .. 'Z' (90) -> 35
        numericBuffer.write(codeUnit - 55);
      } else {
        numericBuffer.writeCharCode(codeUnit);
      }
    }

    final value = BigInt.tryParse(numericBuffer.toString());
    if (value == null) return false;
    return value % _mod97Divisor == BigInt.one;
  }

  /// IBAN'ı 4'lü bloklar hâlinde biçimlendirir (örn. `TR33 0006 1005 ...`).
  static String format(String input) {
    final normalized = normalize(input);
    if (normalized.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < normalized.length; i++) {
      if (i > 0 && i % 4 == 0) {
        buffer.write(' ');
      }
      buffer.write(normalized[i]);
    }
    return buffer.toString();
  }

  /// IBAN'ı yalnızca ülke kodu ve son 4 hanesi görünür olacak şekilde
  /// maskeler (örn. `TR** **** **** **** **** **13 26`).
  static String mask(String input) {
    final normalized = normalize(input);
    if (normalized.isEmpty) return '';
    if (normalized.length <= 6) {
      final keepPrefix = normalized.length >= 2 ? 2 : 1;
      return normalized.substring(0, keepPrefix) +
          '*' * (normalized.length - keepPrefix);
    }
    final prefix = normalized.substring(0, 2);
    final suffix = normalized.substring(normalized.length - 4);
    final maskedMiddle = '*' * (normalized.length - 6);
    return format('$prefix$maskedMiddle$suffix');
  }
}
