import '../constants/app_strings.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';

/// Aynı isimli grup üyelerini etiket ve deterministik avatar rengiyle
/// ayırt eden saf Dart yardımcı servisi.
abstract final class MemberDisplayHelper {
  static String normalizeName(String name) {
    final collapsed = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    return collapsed.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
  }

  static String fullNameFor(
    SharedGroupMember member, {
    Map<String, UserProfile>? profiles,
  }) {
    final userId = member.userId;
    if (userId != null) {
      final profileName = profiles?[userId]?.fullName.trim();
      if (profileName != null && profileName.isNotEmpty) {
        return profileName;
      }
    }
    return member.displayName.trim();
  }

  static bool isSelf(SharedGroupMember member, String? currentUserId) {
    return currentUserId != null &&
        member.userId != null &&
        member.userId == currentUserId;
  }

  /// Grup içindeki her üye için benzersiz ve okunabilir etiket üretir:
  /// - Mevcut kullanıcı: `Ad (Ben)`
  /// - Misafir üye: `Ad (misafir)`
  /// - Hâlâ çakışan etiket varsa: profil kodu (`(ORT-XXXX)`) veya `#1`, `#2`
  static Map<String, String> buildLabels({
    required List<SharedGroupMember> members,
    String? currentUserId,
    Map<String, UserProfile>? profiles,
    bool includeLeftTag = false,
  }) {
    final baseById = <String, String>{};
    final groupsByNormalizedBase = <String, List<SharedGroupMember>>{};

    for (final member in members) {
      final name = fullNameFor(member, profiles: profiles);
      final base = isSelf(member, currentUserId)
          ? '$name ${AppStrings.selfTag}'
          : member.isGuest
          ? '$name ${AppStrings.guestTag}'
          : name;
      baseById[member.id] = base;
      final key = normalizeName(base);
      groupsByNormalizedBase.putIfAbsent(key, () => []).add(member);
    }

    final result = <String, String>{};
    for (final entry in groupsByNormalizedBase.entries) {
      final group = entry.value;
      if (group.length == 1) {
        final member = group.single;
        final base = baseById[member.id]!;
        result[member.id] = includeLeftTag && member.hasLeft
            ? '$base ${AppStrings.leftTag}'
            : base;
        continue;
      }

      final sorted = List<SharedGroupMember>.from(group)
        ..sort((a, b) {
          final timeCmp = a.joinedAt.compareTo(b.joinedAt);
          return timeCmp != 0 ? timeCmp : a.id.compareTo(b.id);
        });

      final usedLabels = <String>{};
      for (var i = 0; i < sorted.length; i++) {
        final member = sorted[i];
        final base = baseById[member.id]!;
        final code = member.userId == null
            ? null
            : profiles?[member.userId!]?.userCode.trim();
        var candidate = (code != null && code.isNotEmpty)
            ? '$base ($code)'
            : '$base #${i + 1}';
        if (!usedLabels.add(normalizeName(candidate))) {
          candidate = '$base #${i + 1}';
          usedLabels.add(normalizeName(candidate));
        }
        result[member.id] = includeLeftTag && member.hasLeft
            ? '$candidate ${AppStrings.leftTag}'
            : candidate;
      }
    }

    return result;
  }

  static String labelFor(
    SharedGroupMember member, {
    required List<SharedGroupMember> members,
    String? currentUserId,
    Map<String, UserProfile>? profiles,
    bool includeLeftTag = false,
  }) {
    final labels = buildLabels(
      members: members.any((m) => m.id == member.id)
          ? members
          : [...members, member],
      currentUserId: currentUserId,
      profiles: profiles,
      includeLeftTag: includeLeftTag,
    );
    return labels[member.id] ?? fullNameFor(member, profiles: profiles);
  }

  /// 32-bit FNV-1a platform bağımsız deterministik hash.
  static int stableHash(String input) {
    var hash = 0x811c9dc5;
    for (final codeUnit in input.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  /// Liste sırasından bağımsız olarak her üyeye deterministik bir palet
  /// indeksi atar. Aynı gruptaki (özellikle aynı isimli) üyelere mümkün
  /// olduğunca farklı renkler verilir.
  static Map<String, int> assignColorIndices({
    required List<SharedGroupMember> members,
    required int paletteLength,
  }) {
    if (paletteLength <= 0 || members.isEmpty) {
      return {for (final m in members) m.id: 0};
    }

    final sorted = List<SharedGroupMember>.from(members)
      ..sort((a, b) => a.id.compareTo(b.id));

    final usedGlobal = <int>{};
    final usedByName = <String, Set<int>>{};
    final result = <String, int>{};

    for (final member in sorted) {
      final normName = normalizeName(member.displayName);
      final nameUsed = usedByName.putIfAbsent(normName, () => <int>{});
      final baseIdx = stableHash(member.id) % paletteLength;

      int? chosen;
      if (usedGlobal.length < paletteLength) {
        for (var offset = 0; offset < paletteLength; offset++) {
          final candidate = (baseIdx + offset) % paletteLength;
          if (!usedGlobal.contains(candidate)) {
            chosen = candidate;
            break;
          }
        }
      }
      if (chosen == null && nameUsed.length < paletteLength) {
        for (var offset = 0; offset < paletteLength; offset++) {
          final candidate = (baseIdx + offset) % paletteLength;
          if (!nameUsed.contains(candidate)) {
            chosen = candidate;
            break;
          }
        }
      }
      chosen ??= baseIdx;

      result[member.id] = chosen;
      usedGlobal.add(chosen);
      nameUsed.add(chosen);
    }

    return result;
  }

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}
