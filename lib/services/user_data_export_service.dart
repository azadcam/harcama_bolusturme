import 'dart:convert';

import '../models/friendship.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';
import 'debt_simplifier.dart';

class UserDataExportService {
  const UserDataExportService._();

  static String buildExportJson({
    required UserProfile profile,
    required List<SharedGroupDetailData> groups,
    required List<Friendship> friends,
    DateTime? exportedAt,
  }) {
    final timestamp = (exportedAt ?? DateTime.now()).toUtc().toIso8601String();

    final payload = <String, dynamic>{
      'exported_at': timestamp,
      'profile': {
        'id': profile.id,
        'full_name': profile.fullName,
        'email': profile.email,
        'user_code': profile.userCode,
        'iban': profile.iban,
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
