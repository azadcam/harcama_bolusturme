abstract final class IbanHelper {
  /// Boşluk, tire ve küçük harfleri temizleyerek IBAN'ı normalize eder.
  static String normalize(String input) {
    return input.replaceAll(RegExp(r'[\s\-]+'), '').toUpperCase();
  }

  /// Türk IBAN formatı: `TR` + 24 rakam (toplam 26 karakter).
  static bool isValidTurkishIban(String input) {
    final normalized = normalize(input);
    return RegExp(r'^TR\d{24}$').hasMatch(normalized);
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
}
