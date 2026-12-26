import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/models/user_profile.dart';
import 'package:harcama_bolusturme/services/member_display_helper.dart';

void main() {
  final now = DateTime(2026, 1, 1);

  group('MemberDisplayHelper [P1]', () {
    test('ayni isimli Ben ve misafir uyelerini etiketle ayirir', () {
      final me = SharedGroupMember(
        id: 'm-me',
        groupId: 'g1',
        userId: 'u1',
        displayName: 'azad',
        joinedAt: now,
      );
      final guest = SharedGroupMember(
        id: 'm-guest',
        groupId: 'g1',
        displayName: 'azad',
        isGuest: true,
        joinedAt: now.add(const Duration(minutes: 1)),
      );

      final labels = MemberDisplayHelper.buildLabels(
        members: [me, guest],
        currentUserId: 'u1',
      );

      expect(labels[me.id], 'azad (Ben)');
      expect(labels[guest.id], 'azad (misafir)');
    });

    test('ayni isimli iki misafir ve iki kayitli uyeye benzersiz ayirt edici ekler', () {
      final guest1 = SharedGroupMember(
        id: 'm-g1',
        groupId: 'g1',
        displayName: 'azad',
        isGuest: true,
        joinedAt: now,
      );
      final guest2 = SharedGroupMember(
        id: 'm-g2',
        groupId: 'g1',
        displayName: 'Azad',
        isGuest: true,
        joinedAt: now.add(const Duration(minutes: 1)),
      );
      final reg1 = SharedGroupMember(
        id: 'm-r1',
        groupId: 'g1',
        userId: 'u10',
        displayName: 'Mehmet',
        joinedAt: now,
      );
      final reg2 = SharedGroupMember(
        id: 'm-r2',
        groupId: 'g1',
        userId: 'u20',
        displayName: 'Mehmet',
        joinedAt: now.add(const Duration(minutes: 2)),
      );
      final profiles = {
        'u10': UserProfile(
          id: 'u10',
          fullName: 'Mehmet Kaya',
          email: 'm1@example.com',
          userCode: 'ORT-1010',
          createdAt: now,
        ),
        'u20': UserProfile(
          id: 'u20',
          fullName: 'Mehmet Kaya',
          email: 'm2@example.com',
          userCode: 'ORT-2020',
          createdAt: now,
        ),
      };

      final labels = MemberDisplayHelper.buildLabels(
        members: [guest1, guest2, reg1, reg2],
        currentUserId: 'u-other',
        profiles: profiles,
      );

      expect(labels[guest1.id], 'azad (misafir) #1');
      expect(labels[guest2.id], 'Azad (misafir) #2');
      expect(labels[reg1.id], 'Mehmet Kaya (ORT-1010)');
      expect(labels[reg2.id], 'Mehmet Kaya (ORT-2020)');
    });

    test('ayni isimli uyelere liste sirasindan bagimsiz farkli ve deterministik renk atar', () {
      final me = SharedGroupMember(
        id: 'm-me',
        groupId: 'g1',
        userId: 'u1',
        displayName: 'azad',
        joinedAt: now,
      );
      final guest = SharedGroupMember(
        id: 'm-guest',
        groupId: 'g1',
        displayName: 'azad',
        isGuest: true,
        joinedAt: now.add(const Duration(minutes: 1)),
      );

      final forward = MemberDisplayHelper.assignColorIndices(
        members: [me, guest],
        paletteLength: 5,
      );
      final reversed = MemberDisplayHelper.assignColorIndices(
        members: [guest, me],
        paletteLength: 5,
      );

      expect(forward[me.id], reversed[me.id]);
      expect(forward[guest.id], reversed[guest.id]);
      expect(forward[me.id], isNot(equals(forward[guest.id])));
    });
  });
}
