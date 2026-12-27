import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/activity_log.dart';
import 'package:harcama_bolusturme/services/activity_feed_formatter.dart';

void main() {
  final now = DateTime(2026, 12, 27, 14, 30);

  group('ActivityFeedFormatter [N7]', () {
    test('goreli zaman araliklarini Turkce dogru uretir', () {
      expect(
        ActivityFeedFormatter.formatRelativeTime(
          now.subtract(const Duration(seconds: 25)),
          now: now,
        ),
        'Az önce',
      );
      expect(
        ActivityFeedFormatter.formatRelativeTime(
          now.subtract(const Duration(minutes: 12)),
          now: now,
        ),
        '12 dk önce',
      );
      expect(
        ActivityFeedFormatter.formatRelativeTime(
          now.subtract(const Duration(hours: 2)),
          now: now,
        ),
        '2 saat önce',
      );
      expect(
        ActivityFeedFormatter.formatRelativeTime(
          DateTime(2026, 4, 14, 9, 0),
          now: now,
        ),
        '14 Nis',
      );
      expect(
        ActivityFeedFormatter.formatRelativeTime(
          DateTime(2025, 4, 14, 9, 0),
          now: now,
        ),
        '14 Nis 2025',
      );
    });

    test('gun basliklarini ve gruplamayi dogru uretir', () {
      final logs = [
        ActivityLog(
          id: 'a1',
          groupId: 'g1',
          actorName: 'Ali Yılmaz',
          actionType: 'expense_added',
          description: 'Ali Yılmaz "Kahve" harcamasını ekledi.',
          amount: 50,
          createdAt: DateTime(2026, 12, 27, 14, 20),
        ),
        ActivityLog(
          id: 'a2',
          groupId: 'g1',
          actorName: 'Ayşe Demir',
          actionType: 'expense_added',
          description: 'Ayşe Demir "Market" harcamasını ekledi.',
          amount: 120,
          createdAt: DateTime(2026, 12, 26, 18, 0),
        ),
        ActivityLog(
          id: 'a3',
          groupId: 'g2',
          actorName: 'Mehmet Kaya',
          actionType: 'expense_added',
          description: 'Mehmet Kaya "Bilet" harcamasını ekledi.',
          amount: 300,
          createdAt: DateTime(2026, 12, 20, 10, 0),
        ),
      ];

      final groups = ActivityFeedFormatter.groupByDay(logs, now: now);
      expect(groups, hasLength(3));
      expect(groups[0].header, 'Bugün');
      expect(groups[0].logs.single.id, 'a1');
      expect(groups[1].header, 'Dün');
      expect(groups[1].logs.single.id, 'a2');
      expect(groups[2].header, '20 Aralık');
      expect(groups[2].logs.single.id, 'a3');
    });

    test('oturumdaki kullanici icin aciklamada ad yerine Sen yazar', () {
      final ownLog = ActivityLog(
        id: 'a1',
        groupId: 'g1',
        actorName: 'Ali Yılmaz',
        actionType: 'expense_added',
        description: 'Ali Yılmaz "Kahve" harcamasını ekledi.',
        amount: 50,
        createdAt: now,
      );
      final otherLog = ActivityLog(
        id: 'a2',
        groupId: 'g1',
        actorName: 'Ayşe Demir',
        actionType: 'expense_added',
        description: 'Ayşe Demir "Market" harcamasını ekledi.',
        amount: 120,
        createdAt: now,
      );

      expect(
        ActivityFeedFormatter.formatDescriptionForUser(
          ownLog,
          currentUserFullName: 'Ali Yılmaz',
        ),
        'Sen "Kahve" harcamasını ekledi.',
      );
      expect(
        ActivityFeedFormatter.formatDescriptionForUser(
          otherLog,
          currentUserFullName: 'Ali Yılmaz',
        ),
        'Ayşe Demir "Market" harcamasını ekledi.',
      );
    });
  });
}
