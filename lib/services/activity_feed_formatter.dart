import '../constants/app_strings.dart';
import '../models/activity_log.dart';

class ActivityDayGroup {
  const ActivityDayGroup({required this.header, required this.logs});

  final String header;
  final List<ActivityLog> logs;
}

/// Akış ekranı için test edilebilir, saf Dart Türkçe göreli zaman, gün
/// başlığı gruplaması ve "Sen" aktör biçimlendiricisi.
abstract final class ActivityFeedFormatter {
  static const List<String> _shortMonths = [
    'Oca',
    'Şub',
    'Mar',
    'Nis',
    'May',
    'Haz',
    'Tem',
    'Ağu',
    'Eyl',
    'Eki',
    'Kas',
    'Ara',
  ];

  static const List<String> _fullMonths = [
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];

  static String formatRelativeTime(
    DateTime timestamp, {
    required DateTime now,
  }) {
    final localTs = timestamp.toLocal();
    final localNow = now.toLocal();
    final diff = localNow.difference(localTs);

    if (diff.isNegative || diff.inSeconds < 60) {
      return AppStrings.justNow;
    }
    if (diff.inMinutes < 60) {
      return AppStrings.minutesAgo(diff.inMinutes);
    }
    if (diff.inHours < 24) {
      return AppStrings.hoursAgo(diff.inHours);
    }

    final month = _shortMonths[localTs.month - 1];
    if (localTs.year == localNow.year) {
      return '${localTs.day} $month';
    }
    return '${localTs.day} $month ${localTs.year}';
  }

  static String formatDayHeader(DateTime timestamp, {required DateTime now}) {
    final localTs = timestamp.toLocal();
    final localNow = now.toLocal();
    final tsDay = DateTime(localTs.year, localTs.month, localTs.day);
    final nowDay = DateTime(localNow.year, localNow.month, localNow.day);
    final dayDiff = nowDay.difference(tsDay).inDays;

    if (dayDiff <= 0) {
      return AppStrings.today;
    }
    if (dayDiff == 1) {
      return AppStrings.yesterday;
    }

    final month = _fullMonths[localTs.month - 1];
    if (localTs.year == localNow.year) {
      return '${localTs.day} $month';
    }
    return '${localTs.day} $month ${localTs.year}';
  }

  static List<ActivityDayGroup> groupByDay(
    List<ActivityLog> logs, {
    required DateTime now,
  }) {
    if (logs.isEmpty) return const [];
    final sorted = List<ActivityLog>.from(logs)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final groups = <ActivityDayGroup>[];
    String? currentHeader;
    var bucket = <ActivityLog>[];

    for (final log in sorted) {
      final header = formatDayHeader(log.createdAt, now: now);
      if (currentHeader == null) {
        currentHeader = header;
        bucket = [log];
      } else if (header == currentHeader) {
        bucket.add(log);
      } else {
        groups.add(ActivityDayGroup(header: currentHeader, logs: bucket));
        currentHeader = header;
        bucket = [log];
      }
    }

    if (currentHeader != null && bucket.isNotEmpty) {
      groups.add(ActivityDayGroup(header: currentHeader, logs: bucket));
    }
    return groups;
  }

  static String formatDescriptionForUser(
    ActivityLog log, {
    required String? currentUserFullName,
  }) {
    final description = log.description.trim();
    final actor = log.actorName.trim();
    final me = currentUserFullName?.trim() ?? '';

    if (me.isEmpty || actor.isEmpty) return description;
    if (actor.toLowerCase() != me.toLowerCase()) return description;

    if (description.toLowerCase().startsWith(actor.toLowerCase())) {
      return '${AppStrings.youLabel}${description.substring(actor.length)}';
    }
    return description;
  }
}
