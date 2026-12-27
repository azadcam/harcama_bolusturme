abstract final class IbanHelper {
  static final RegExp _turkishIbanPattern = RegExp(r'^TR\d{24}$');
  static final BigInt _mod97Divisor = BigInt.from(97);

  /// Boşluk, tire ve küçük harfleri temizleyerek IBAN'ı normalize eder.
  static String normalize(String input) {
    return input.replaceAll(RegExp(r'[\s\-]+'), '').toUpperCase();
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
