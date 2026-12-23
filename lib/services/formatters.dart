import 'package:intl/intl.dart';

final NumberFormat _currencyFormatter = NumberFormat('#,##0.00', 'tr_TR');
final DateFormat _dateFormatter = DateFormat('dd.MM.yyyy');

String formatCurrency(double amount) {
  final normalized = amount.abs() < 0.005 ? 0.0 : amount;
  return '${_currencyFormatter.format(normalized)} ₺';
}

String formatDate(DateTime date) => _dateFormatter.format(date);

double? parseAmount(String input) {
  var cleaned = input
      .trim()
      .replaceAll('₺', '')
      .replaceAll('TL', '')
      .replaceAll('tl', '')
      .replaceAll(' ', '');
  if (cleaned.isEmpty) return null;

  final lastComma = cleaned.lastIndexOf(',');
  final lastDot = cleaned.lastIndexOf('.');

  if (lastComma >= 0 && lastDot >= 0) {
    if (lastComma > lastDot) {
      // Türk formatı: 1.250,50
      cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
    } else {
      // İngiliz formatı: 1,250.50
      cleaned = cleaned.replaceAll(',', '');
    }
  } else if (lastComma >= 0) {
    cleaned = cleaned.replaceAll(',', '.');
  }

  final value = double.tryParse(cleaned);
  if (value == null || !value.isFinite) return null;
  return value;
}
