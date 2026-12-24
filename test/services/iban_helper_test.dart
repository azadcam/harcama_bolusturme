import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/services/iban_helper.dart';

void main() {
  group('IbanHelper', () {
    test('bosluk ve tireleri temizleyip buyuk harfe cevirir', () {
      expect(
        IbanHelper.normalize('tr33 0006-1005 1978 6457 8413 26'),
        'TR330006100519786457841326',
      );
    });

    test('gecerli Turk IBAN formatini dogrular', () {
      expect(
        IbanHelper.isValidTurkishIban('TR33 0006 1005 1978 6457 8413 26'),
        isTrue,
      );
      expect(
        IbanHelper.isValidTurkishIban('tr330006100519786457841326'),
        isTrue,
      );
    });

    test('gecersiz IBAN formatlarini reddeder', () {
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
  });
}
