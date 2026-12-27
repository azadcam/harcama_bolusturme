import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/models/user_profile.dart';
import 'package:harcama_bolusturme/services/recent_people_helper.dart';

void main() {
  group('RecentPeopleHelper [N5]', () {
    test(
      'kendisini ve misafirleri haric tutup en son etkilesime gore siralar',
      () {
        final older = DateTime(2026, 11, 1);
        final newer = DateTime(2026, 12, 20);

        final u1 = UserProfile(
          id: 'u1',
          fullName: 'Ali Yılmaz',
          email: 'a@example.com',
          userCode: 'ORT-1001',
          createdAt: older,
        );
        final u2 = UserProfile(
          id: 'u2',
          fullName: 'Ayşe Demir',
          email: 'b@example.com',
          userCode: 'ORT-2002',
          createdAt: older,
        );
        final u3 = UserProfile(
          id: 'u3',
          fullName: 'Mehmet Kaya',
          email: 'c@example.com',
          userCode: 'ORT-3003',
          createdAt: older,
        );

        final g1 = SharedGroupDetailData(
          group: SharedGroup(
            id: 'g1',
            name: 'Eski Grup',
            inviteCode: 'AAA111',
            createdBy: 'u1',
            createdAt: older,
          ),
          members: [
            SharedGroupMember(
              id: 'm1',
              groupId: 'g1',
              userId: 'u1',
              displayName: 'Ali Yılmaz',
              joinedAt: older,
            ),
            SharedGroupMember(
              id: 'm2',
              groupId: 'g1',
              userId: 'u2',
              displayName: 'Ayşe Demir',
              joinedAt: older,
            ),
            SharedGroupMember(
              id: 'mg',
              groupId: 'g1',
              displayName: 'Can Misafir',
              isGuest: true,
              joinedAt: newer,
            ),
          ],
          expenses: const [],
          splits: const [],
          settlementRequests: const [],
          memberProfiles: {'u1': u1, 'u2': u2},
        );

        final g2 = SharedGroupDetailData(
          group: SharedGroup(
            id: 'g2',
            name: 'Yeni Grup',
            inviteCode: 'BBB222',
            createdBy: 'u1',
            createdAt: newer,
          ),
          members: [
            SharedGroupMember(
              id: 'm3',
              groupId: 'g2',
              userId: 'u1',
              displayName: 'Ali Yılmaz',
              joinedAt: newer,
            ),
            SharedGroupMember(
              id: 'm4',
              groupId: 'g2',
              userId: 'u3',
              displayName: 'Mehmet Kaya',
              joinedAt: newer,
            ),
            SharedGroupMember(
              id: 'm5',
              groupId: 'g2',
              userId: 'u2',
              displayName: 'Ayşe Demir',
              joinedAt: older,
            ),
          ],
          expenses: const [],
          splits: const [],
          settlementRequests: const [],
          memberProfiles: {'u1': u1, 'u2': u2, 'u3': u3},
        );

        final recent = RecentPeopleHelper.extract(
          groups: [g1, g2],
          currentUserId: 'u1',
        );
        expect(recent, hasLength(2));
        expect(recent.map((e) => e.userId), containsAll(['u2', 'u3']));
        final ayse = recent.firstWhere((e) => e.userId == 'u2');
        expect(ayse.userCode, 'ORT-2002');
        expect(ayse.sharedGroupNames, ['Eski Grup', 'Yeni Grup']);
      },
    );
  });
}
