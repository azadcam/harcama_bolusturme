enum PaymentMethod {
  cash('cash', 'Nakit'),
  transfer('transfer', 'Havale/EFT'),
  other('other', 'Diğer');

  const PaymentMethod(this.value, this.label);

  final String value;
  final String label;

  static PaymentMethod fromValue(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'cash' => PaymentMethod.cash,
      'other' => PaymentMethod.other,
      _ => PaymentMethod.transfer,
    };
  }
}
