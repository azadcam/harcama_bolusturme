import 'dart:convert';

import '../models/friendship.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';
import 'debt_simplifier.dart';
import 'iban_helper.dart';

class UserDataExportService {
  const UserDataExportService._();

  /// E-posta adresini güvenli dışa aktarım için maskeler
  /// (örn. `ali@example.com` -> `a***@e***.com`).
  static String maskEmail(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return '';
    final atIndex = trimmed.indexOf('@');
    if (atIndex <= 0 || atIndex == trimmed.length - 1) {
      return '***';
    }
    final local = trimmed.substring(0, atIndex);
    final domain = trimmed.substring(atIndex + 1);
    final maskedLocal = '${local[0]}***';
    final dotIndex = domain.lastIndexOf('.');
    if (dotIndex <= 0 || dotIndex == domain.length - 1) {
      return '$maskedLocal@${domain[0]}***';
    }
    final domainName = domain.substring(0, dotIndex);
    final tld = domain.substring(dotIndex);
    return '$maskedLocal@${domainName[0]}***$tld';
  }

  static String buildExportJson({
    required UserProfile profile,
    required List<SharedGroupDetailData> groups,
    required List<Friendship> friends,
    DateTime? exportedAt,
    bool maskSensitiveData = true,
  }) {
    final timestamp = (exportedAt ?? DateTime.now()).toUtc().toIso8601String();
    final exportedEmail = maskSensitiveData
        ? maskEmail(profile.email)
        : profile.email;
    final exportedIban = profile.iban == null
        ? null
        : (maskSensitiveData ? IbanHelper.mask(profile.iban!) : profile.iban);

    final payload = <String, dynamic>{
      'exported_at': timestamp,
      'profile': {
        'id': profile.id,
        'full_name': profile.fullName,
        'email': exportedEmail,
        'user_code': profile.userCode,
        'iban': exportedIban,
        'bank_name': profile.bankName,
        'iban_holder_name': profile.ibanHolderName,
        'created_at': profile.createdAt.toUtc().toIso8601String(),
      },
      'friends': friends
          .map(
            (f) => {
              'friend_id': f.friendId,
              'full_name': f.fullName,
              'user_code': f.userCode,
            },
          )
          .toList(),
      'groups': groups.map((g) {
        final regularExpenses = g.expenses
            .where((e) => !e.isSettlement)
            .toList();
        final totalKurus = regularExpenses.fold<int>(
          0,
          (sum, e) => sum + DebtSimplifier.toKurus(e.totalAmount),
        );
        return {
          'id': g.group.id,
          'name': g.group.name,
          'invite_code': g.group.inviteCode,
          'is_archived': g.group.isArchived,
          'active_member_count': g.members.where((m) => m.isActive).length,
          'total_member_count': g.members.length,
          'expense_count': regularExpenses.length,
          'total_expense': DebtSimplifier.fromKurus(totalKurus),
        };
      }).toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }
}
