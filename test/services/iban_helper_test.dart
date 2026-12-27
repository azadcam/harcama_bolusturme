import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/services/iban_helper.dart';

void main() {
  group('IbanHelper (ISO 13616 mod-97)', () {
    test('bosluk ve tireleri temizleyip buyuk harfe cevirir', () {
      expect(
        IbanHelper.normalize('tr33 0006-1005 1978 6457 8413 26'),
        'TR330006100519786457841326',
      );
    });

    test('mod-97 ile uretilmis gecerli test IBANlarini dogrular', () {
      expect(
        IbanHelper.isValidTurkishIban('TR33 0006 1005 1978 6457 8413 26'),
        isTrue,
      );
      expect(
        IbanHelper.isValidTurkishIban('tr340006200123456789012345'),
        isTrue,
      );
      expect(
        IbanHelper.isValidTurkishIban('TR02 0006 1005 1978 6457 8413 99'),
        isTrue,
      );
      expect(
        IbanHelper.isValidTurkishIban('TR200000000000000000000001'),
        isTrue,
      );
    });

    test('tek haneli yazim ve yer degistirme hatalarini reddeder', () {
      // Kontrol basamağı hatası (TR33 -> TR34)
      expect(
        IbanHelper.isValidTurkishIban('TR340006100519786457841326'),
        isFalse,
      );
      // Son basamak hatası (26 -> 27)
      expect(
        IbanHelper.isValidTurkishIban('TR330006100519786457841327'),
        isFalse,
      );
      // Yer değiştirme hatası (26 -> 62)
      expect(
        IbanHelper.isValidTurkishIban('TR330006100519786457841362'),
        isFalse,
      );
      // ISO 7064 kontrol basamağı aralığı dışı (99 -> mod97=1 olsa da geçersiz)
      expect(
        IbanHelper.isValidTurkishIban('TR990006100519786457841399'),
        isFalse,
      );
      // Doğru uzunlukta ve aralıkta ama geçersiz mod-97 kalanı
      expect(
        IbanHelper.isValidTurkishIban('TR550006100519786457841399'),
        isFalse,
      );
    });

    test('gecersiz bicim ve ulke kodlarini reddeder', () {
      expect(IbanHelper.isValidTurkishIban('DE89370400440532013000'), isFalse);
      expect(IbanHelper.isValidTurkishIban('TR12345'), isFalse);
      expect(
        IbanHelper.isValidTurkishIban('TR33000610051978645784132A'),
        isFalse,
      );
      expect(IbanHelper.isValidTurkishIban(''), isFalse);
    });

    test('4lu bloklar halinde bicimlendirir', () {
      expect(
        IbanHelper.format('TR330006100519786457841326'),
        'TR33 0006 1005 1978 6457 8413 26',
      );
      expect(IbanHelper.format(''), '');
    });

    test('IBAN numarasini son 4 hane gorunecek sekilde maskeler', () {
      expect(
        IbanHelper.mask('TR330006100519786457841326'),
        'TR** **** **** **** **** **13 26',
      );
      expect(
        IbanHelper.mask('tr33 0006 1005 1978 6457 8413 26'),
        'TR** **** **** **** **** **13 26',
      );
      expect(IbanHelper.mask('TR1234'), 'TR****');
      expect(IbanHelper.mask(''), '');
    });
  });

  group('IbanHelper banka adi onerisi ve canli durum [N6]', () {
    String buildSyntheticTrIban(
      String bankCode, {
      String account = '0000000000000001',
    }) {
      final bban = '${bankCode}0$account';
      // T=29, R=27, kontrol hanesi başlangıçta 00
      final numeric = BigInt.parse('${bban}292700');
      final check = (98 - (numeric % BigInt.from(97)).toInt())
          .toString()
          .padLeft(2, '0');
      return 'TR$check$bban';
    }

    test('yaygin Turk bankalarinin 5 haneli kodlarini dogru onerir', () {
      const expected = <String, String>{
        '00010': 'Ziraat Bankası',
        '00012': 'Halkbank',
        '00015': 'VakıfBank',
        '00032': 'TEB',
        '00046': 'Akbank',
        '00062': 'Garanti BBVA',
        '00064': 'İş Bankası',
        '00067': 'Yapı Kredi',
        '00099': 'ING',
        '00103': 'Fibabanka',
        '00111': 'QNB',
        '00134': 'DenizBank',
        '00146': 'Odea Bank',
        '00157': 'Enpara / QNB',
        '00205': 'Kuveyt Türk',
        '00206': 'Türkiye Finans',
      };

      expected.forEach((code, bankName) {
        final syntheticIban = buildSyntheticTrIban(code);
        expect(IbanHelper.isValidTurkishIban(syntheticIban), isTrue);
        expect(IbanHelper.extractBankCode(syntheticIban), code);
        expect(IbanHelper.suggestBankName(syntheticIban), bankName);
      });
    });

    test('bilinmeyen banka kodu, yabanci veya eksik IBAN icin null doner', () {
      final unknown = buildSyntheticTrIban('00999');
      expect(IbanHelper.isValidTurkishIban(unknown), isTrue);
      expect(IbanHelper.extractBankCode(unknown), '00999');
      expect(IbanHelper.suggestBankName(unknown), isNull);

      expect(IbanHelper.suggestBankName('DE89370400440532013000'), isNull);
      expect(IbanHelper.suggestBankName('TR12000'), isNull);
      expect(IbanHelper.suggestBankName(''), isNull);
    });

    test('inspectTurkishIban canli dogrulama durumlarini ayirt eder', () {
      expect(IbanHelper.inspectTurkishIban(''), IbanValidationStatus.empty);
      expect(
        IbanHelper.inspectTurkishIban('T'),
        IbanValidationStatus.incomplete,
      );
      expect(
        IbanHelper.inspectTurkishIban('TR33 0006'),
        IbanValidationStatus.incomplete,
      );
      expect(
        IbanHelper.inspectTurkishIban('DE89370400440532013000'),
        IbanValidationStatus.invalidFormat,
      );
      expect(
        IbanHelper.inspectTurkishIban('TR33000610051978645784132A'),
        IbanValidationStatus.invalidFormat,
      );
      expect(
        IbanHelper.inspectTurkishIban('TR340006100519786457841326'),
        IbanValidationStatus.invalidCheckDigit,
      );
      expect(
        IbanHelper.inspectTurkishIban(buildSyntheticTrIban('00064')),
        IbanValidationStatus.valid,
      );
    });
  });
}
