class ParsedReceipt {
  const ParsedReceipt({
    this.merchantName,
    this.totalAmount,
    this.date,
    required this.rawText,
  });

  final String? merchantName;
  final double? totalAmount;
  final DateTime? date;
  final String rawText;

  bool get hasAnyField =>
      merchantName != null || totalAmount != null || date != null;
}

class ReceiptParser {
  const ReceiptParser._();

  static final RegExp _amountRegex = RegExp(
    r'\*?\s*(\d{1,3}(?:[.,]\d{3})*[.,]\d{2}|\d+[.,]\d{2})\s*(?:TL|₺)?',
    caseSensitive: false,
  );

  static final RegExp _dateRegex = RegExp(
    r'\b(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})\b',
  );

  static const List<String> _primaryTotalKeywords = [
    'GENEL TOPLAM',
    'ÖDENECEK TUTAR',
    'ODENECEK TUTAR',
    'ÖDENECEK',
    'ODENECEK',
    'TOPLAM TUTAR',
    'TOPLAM',
    'TOP.',
  ];

  static final RegExp _topWordRegex = RegExp(r'\bTOP\b');

  static const List<String> _excludedTotalLineKeywords = [
    'TOPKDV',
    'TOP KDV',
    'KDV',
    'ARA TOPLAM',
    'ARATOPLAM',
    'PARA ÜSTÜ',
    'PARA USTU',
    'İNDİRİM',
    'INDIRIM',
  ];

  static const List<String> _noiseMerchantKeywords = [
    'TARİH',
    'TARIH',
    'SAAT',
    'FİŞ',
    'FIS',
    'VKN',
    'VD',
    'V.D',
    'MERSİS',
    'MERSIS',
    'TEL',
    'ADRES',
    'MAĞAZA NO',
    'MAGAZA NO',
    'MAĞAZA:',
    'MAGAZA:',
    'E-ARŞİV',
    'E-ARSIV',
    'BİLGİ FİŞİ',
    'BILGI FISI',
    'TEŞEKKÜR',
    'TESEKKUR',
    'HOŞ GELDİNİZ',
    'HOS GELDINIZ',
    'TOPLAM',
    'KDV',
    'NAKİT',
    'NAKIT',
    'KREDİ',
    'KREDI',
    'BANKA',
    'BARKOD',
  ];

  static ParsedReceipt parse(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      return const ParsedReceipt(rawText: '');
    }

    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    return ParsedReceipt(
      merchantName: _extractMerchantName(lines),
      totalAmount: _extractTotalAmount(lines),
      date: _extractDate(lines),
      rawText: rawText,
    );
  }

  static String _toTurkishUpper(String input) {
    return input
        .replaceAll('i', 'İ')
        .replaceAll('ı', 'I')
        .replaceAll('ş', 'Ş')
        .replaceAll('ğ', 'Ğ')
        .replaceAll('ü', 'Ü')
        .replaceAll('ö', 'Ö')
        .replaceAll('ç', 'Ç')
        .toUpperCase();
  }

  static double? _parseMonetaryToken(String token) {
    var cleaned = token.replaceAll('*', '').replaceAll(' ', '');
    final lastComma = cleaned.lastIndexOf(',');
    final lastDot = cleaned.lastIndexOf('.');

    if (lastComma >= 0 && lastDot >= 0) {
      if (lastComma > lastDot) {
        // 1.250,50
        cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // 1,250.50
        cleaned = cleaned.replaceAll(',', '');
      }
    } else if (lastComma >= 0) {
      cleaned = cleaned.replaceAll(',', '.');
    }

    final value = double.tryParse(cleaned);
    if (value == null || !value.isFinite || value <= 0) return null;
    return (value * 100).round() / 100.0;
  }

  static List<double> _extractAmountsFromLine(String line) {
    // Tarih ve saat desenlerini tutar eşleşmesinden önce temizle
    final sanitized = line
        .replaceAll(_dateRegex, ' ')
        .replaceAll(RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?\b'), ' ');

    final amounts = <double>[];
    for (final match in _amountRegex.allMatches(sanitized)) {
      final token = match.group(1);
      if (token == null) continue;
      final value = _parseMonetaryToken(token);
      if (value != null && value < 1000000) {
        amounts.add(value);
      }
    }
    return amounts;
  }

  static bool _isExcludedTotalLine(String upperLine) {
    for (final excluded in _excludedTotalLineKeywords) {
      if (upperLine.contains(excluded)) return true;
    }
    return false;
  }

  static double? _extractTotalAmount(List<String> lines) {
    // 1. Öncelikli toplam anahtar kelimelerini sondan başa veya öncelik sırasıyla ara
    for (final keyword in _primaryTotalKeywords) {
      final candidates = <double>[];
      for (var i = 0; i < lines.length; i++) {
        final upper = _toTurkishUpper(lines[i]);
        if (!upper.contains(keyword)) continue;
        if (_isExcludedTotalLine(upper)) continue;

        final sameLineAmounts = _extractAmountsFromLine(lines[i]);
        if (sameLineAmounts.isNotEmpty) {
          candidates.add(sameLineAmounts.last);
          continue;
        }

        if (i + 1 < lines.length) {
          final nextUpper = _toTurkishUpper(lines[i + 1]);
          if (!_isExcludedTotalLine(nextUpper)) {
            final nextLineAmounts = _extractAmountsFromLine(lines[i + 1]);
            if (nextLineAmounts.isNotEmpty) {
              candidates.add(nextLineAmounts.last);
            }
          }
        }
      }
      if (candidates.isNotEmpty) {
        return candidates.last;
      }
    }

    // 2. Bağımsız "TOP" kelimesi
    for (var i = lines.length - 1; i >= 0; i--) {
      final upper = _toTurkishUpper(lines[i]);
      if (!_topWordRegex.hasMatch(upper) || _isExcludedTotalLine(upper)) {
        continue;
      }
      final sameLineAmounts = _extractAmountsFromLine(lines[i]);
      if (sameLineAmounts.isNotEmpty) {
        return sameLineAmounts.last;
      }
      if (i + 1 < lines.length) {
        final nextLineAmounts = _extractAmountsFromLine(lines[i + 1]);
        if (nextLineAmounts.isNotEmpty) {
          return nextLineAmounts.last;
        }
      }
    }

    // 3. Yedek: KDV / para üstü hariç en yüksek parasal tutar
    double? maxAmount;
    for (final line in lines) {
      final upper = _toTurkishUpper(line);
      if (upper.contains('PARA ÜSTÜ') || upper.contains('PARA USTU')) continue;
      for (final amount in _extractAmountsFromLine(line)) {
        if (maxAmount == null || amount > maxAmount) {
          maxAmount = amount;
        }
      }
    }
    return maxAmount;
  }

  static DateTime? _extractDate(List<String> lines) {
    for (final line in lines) {
      for (final match in _dateRegex.allMatches(line)) {
        final day = int.tryParse(match.group(1) ?? '');
        final month = int.tryParse(match.group(2) ?? '');
        var year = int.tryParse(match.group(3) ?? '');
        if (day == null || month == null || year == null) continue;

        if (year < 100) {
          year += 2000;
        }
        if (year < 2000 || year > 2100) continue;
        if (month < 1 || month > 12) continue;
        if (day < 1 || day > 31) continue;

        final parsed = DateTime(year, month, day);
        if (parsed.year == year && parsed.month == month && parsed.day == day) {
          return parsed;
        }
      }
    }
    return null;
  }

  static String? _extractMerchantName(List<String> lines) {
    final limit = lines.length < 6 ? lines.length : 6;
    for (var i = 0; i < limit; i++) {
      final line = lines[i].trim();
      if (line.length < 2) continue;

      final upper = _toTurkishUpper(line);
      final isNoise = _noiseMerchantKeywords.any(upper.contains);
      if (isNoise) continue;
      if (_dateRegex.hasMatch(line)) continue;

      final letterCount = RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]')
          .allMatches(line)
          .length;
      final digitCount = RegExp(r'\d').allMatches(line).length;
      if (letterCount < 2 || digitCount > letterCount) continue;

      return line;
    }
    return null;
  }
}
