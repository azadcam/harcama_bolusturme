class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.userCode,
    this.iban,
    this.bankName,
    this.ibanHolderName,
    required this.createdAt,
  });

  final String id;
  final String fullName;
  final String email;
  final String userCode;
  final String? iban;
  final String? bankName;
  final String? ibanHolderName;
  final DateTime createdAt;

  bool get hasIban => iban != null && iban!.trim().isNotEmpty;

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      id: map['id'] as String,
      fullName: (map['full_name'] as String? ?? '').trim(),
      email: (map['email'] as String? ?? '').trim(),
      userCode: (map['user_code'] as String? ?? '').trim(),
      iban: map['iban'] as String?,
      bankName: map['bank_name'] as String?,
      ibanHolderName: map['iban_holder_name'] as String?,
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toUpdateMap() {
    return {
      'full_name': fullName,
      'iban': iban,
      'bank_name': bankName,
      'iban_holder_name': ibanHolderName,
    };
  }

  UserProfile copyWith({
    String? fullName,
    String? email,
    String? userCode,
    String? iban,
    bool clearIban = false,
    String? bankName,
    bool clearBankName = false,
    String? ibanHolderName,
    bool clearIbanHolderName = false,
  }) {
    return UserProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      userCode: userCode ?? this.userCode,
      iban: clearIban ? null : (iban ?? this.iban),
      bankName: clearBankName ? null : (bankName ?? this.bankName),
      ibanHolderName: clearIbanHolderName
          ? null
          : (ibanHolderName ?? this.ibanHolderName),
      createdAt: createdAt,
    );
  }
}

/// Güvenli `search_user_by_code` RPC çıktısı — IBAN veya e-posta içermez.
class PublicUserLookup {
  const PublicUserLookup({
    required this.id,
    required this.fullName,
    required this.userCode,
  });

  final String id;
  final String fullName;
  final String userCode;

  factory PublicUserLookup.fromMap(Map<String, dynamic> map) {
    return PublicUserLookup(
      id: map['id'] as String,
      fullName: (map['full_name'] as String? ?? '').trim(),
      userCode: (map['user_code'] as String? ?? '').trim(),
    );
  }
}
