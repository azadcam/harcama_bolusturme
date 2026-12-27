import '../models/shared_group.dart';

class RecentCollaborator {
  const RecentCollaborator({
    required this.userId,
    required this.displayName,
    required this.userCode,
    required this.sharedGroupNames,
    required this.lastInteractionAt,
  });

  final String userId;
  final String displayName;
  final String userCode;
  final List<String> sharedGroupNames;
  final DateTime lastInteractionAt;
}

/// Mevcut gruplardan oturumdaki kullanıcı dışındaki kayıtlı üyeleri çıkarıp
/// en son etkileşim tarihine göre sıralar.
abstract final class RecentPeopleHelper {
  static List<RecentCollaborator> extract({
    required List<SharedGroupDetailData> groups,
    required String? currentUserId,
  }) {
    final map = <String, _CollaboratorAccumulator>{};

    for (final detail in groups) {
      var groupLastAt = detail.group.createdAt;
      for (final e in detail.expenses) {
        if (e.date.isAfter(groupLastAt)) {
          groupLastAt = e.date;
        }
        if (e.createdAt.isAfter(groupLastAt)) {
          groupLastAt = e.createdAt;
        }
      }

      for (final member in detail.members) {
        final uid = member.userId;
        if (uid == null || uid.isEmpty || uid == currentUserId) continue;

        final profile = detail.memberProfiles[uid];
        final displayName =
            profile != null && profile.fullName.trim().isNotEmpty
            ? profile.fullName.trim()
            : member.displayName.trim();
        final userCode = profile?.userCode ?? '';
        final memberLastAt = member.joinedAt.isAfter(groupLastAt)
            ? member.joinedAt
            : groupLastAt;

        final existing = map[uid];
        if (existing == null) {
          map[uid] = _CollaboratorAccumulator(
            userId: uid,
            displayName: displayName,
            userCode: userCode,
            sharedGroupNames: {detail.group.name},
            lastInteractionAt: memberLastAt,
          );
        } else {
          existing.sharedGroupNames.add(detail.group.name);
          if (memberLastAt.isAfter(existing.lastInteractionAt)) {
            existing.lastInteractionAt = memberLastAt;
            if (displayName.isNotEmpty) {
              existing.displayName = displayName;
            }
            if (userCode.isNotEmpty) {
              existing.userCode = userCode;
            }
          }
        }
      }
    }

    final list = map.values
        .map(
          (acc) => RecentCollaborator(
            userId: acc.userId,
            displayName: acc.displayName,
            userCode: acc.userCode,
            sharedGroupNames: acc.sharedGroupNames.toList()..sort(),
            lastInteractionAt: acc.lastInteractionAt,
          ),
        )
        .toList();

    list.sort((a, b) {
      final dateCmp = b.lastInteractionAt.compareTo(a.lastInteractionAt);
      if (dateCmp != 0) return dateCmp;
      return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    });
    return list;
  }
}

class _CollaboratorAccumulator {
  _CollaboratorAccumulator({
    required this.userId,
    required this.displayName,
    required this.userCode,
    required this.sharedGroupNames,
    required this.lastInteractionAt,
  });

  final String userId;
  String displayName;
  String userCode;
  final Set<String> sharedGroupNames;
  DateTime lastInteractionAt;
}
