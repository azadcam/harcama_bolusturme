import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/services/receipt_parser.dart';

void main() {
  group('ReceiptParser', () {
    test('BIM benzeri gurultulu fisi dogru ayristirir', () {
      const receipt = '''
BİM BİRLEŞİK MAĞAZALAR A.Ş.
TEŞEKKÜRLER
TARİH: 18.12.2026   SAAT: 19:42
FİŞ NO: 0145
SÜT 1L             %1   *32,50
EKMEK              %1   *10,00
KAHVE             %10  *203,25
TOPKDV                   *21,15
TOPLAM                 *245,75
KREDİ KARTI            *245,75
VKN: 1234567890
''';

      final parsed = ReceiptParser.parse(receipt);
      expect(parsed.merchantName, 'BİM BİRLEŞİK MAĞAZALAR A.Ş.');
      expect(parsed.totalAmount, 245.75);
      expect(parsed.date, DateTime(2026, 12, 18));
    });

    test('A101 benzeri alt satira tasan GENEL TOPLAM tutarini yakalar', () {
      const receipt = '''
*** HOŞ GELDİNİZ ***
A101 YENİ MAĞAZACILIK A.Ş.
MERSİS: 000102030405
04/11/2026 14:15
MAKARNA             *24,90
ZEYTİNYAĞI         *349,50
ARA TOPLAM          374,40
GENEL TOPLAM
374,40 TL
''';

      final parsed = ReceiptParser.parse(receipt);
      expect(parsed.merchantName, 'A101 YENİ MAĞAZACILIK A.Ş.');
      expect(parsed.totalAmount, 374.40);
      expect(parsed.date, DateTime(2026, 11, 4));
    });

    test('Migros benzeri nokta ondalikli ve binlik ayracli tutari cozer', () {
      const dotReceipt = '''
MİGROS TİCARET A.Ş.
23-12-2026
TEMİZLİK SETİ      149.90
TOPLAM             149.90
''';
      final dotParsed = ReceiptParser.parse(dotReceipt);
      expect(dotParsed.merchantName, 'MİGROS TİCARET A.Ş.');
      expect(dotParsed.totalAmount, 149.90);
      expect(dotParsed.date, DateTime(2026, 12, 23));

      const thousandReceipt = '''
MİGROS JET
15.10.2026
TOPLAM 1.250,50 TL
''';
      final thousandParsed = ReceiptParser.parse(thousandReceipt);
      expect(thousandParsed.totalAmount, 1250.50);
    });

    test('TOPLAM kelimesi bozuksa en yuksek tutari yedek olarak secer', () {
      const receipt = '''
ŞOK MARKETLER
12.09.26
PEYNİR          115,00
ÇAY             189,90
EKMEK            12,50
T0PL4M          317,40
''';

      final parsed = ReceiptParser.parse(receipt);
      expect(parsed.merchantName, 'ŞOK MARKETLER');
      expect(parsed.totalAmount, 317.40);
      expect(parsed.date, DateTime(2026, 9, 12));
    });

    test('bos veya okunamayan metinlerde hata firlatmadan null doner', () {
      final empty = ReceiptParser.parse('   \n  ');
      expect(empty.merchantName, isNull);
      expect(empty.totalAmount, isNull);
      expect(empty.date, isNull);
      expect(empty.hasAnyField, isFalse);

      final garbage = ReceiptParser.parse('123456\n### ***\n999999999');
      expect(garbage.merchantName, isNull);
      expect(garbage.totalAmount, isNull);
      expect(garbage.date, isNull);
    });
  });
}
