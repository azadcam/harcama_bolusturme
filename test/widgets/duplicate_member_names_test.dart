import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/models/user_profile.dart';
import 'package:harcama_bolusturme/screens/shared_add_expense_screen.dart';
import 'package:harcama_bolusturme/screens/shared_group_detail_screen.dart';
import 'package:harcama_bolusturme/screens/shared_groups_screen.dart';
import 'package:harcama_bolusturme/theme/app_theme.dart';
import 'package:harcama_bolusturme/widgets/fintech_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_ortak_repository.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<({FakeOrtakRepository repo, SharedGroupDetailData detail})>
  seedDuplicateAzadGroup() async {
    final repo = FakeOrtakRepository(signedInInitially: true);
    final now = DateTime.now();
    repo.profiles['u1'] = UserProfile(
      id: 'u1',
      fullName: 'azad',
      email: 'azad@example.com',
      userCode: 'ORT-1001',
      createdAt: now,
    );
    final group = SharedGroup(
      id: 'g-azad',
      name: 'Ev Hesabı',
      inviteCode: 'AZAD01',
      createdBy: 'u1',
      createdAt: now,
    );
    final me = SharedGroupMember(
      id: 'm-azad-me',
      groupId: 'g-azad',
      userId: 'u1',
      displayName: 'azad',
      joinedAt: now,
    );
    final guest = SharedGroupMember(
      id: 'm-azad-guest',
      groupId: 'g-azad',
      displayName: 'azad',
      isGuest: true,
      joinedAt: now.add(const Duration(minutes: 1)),
    );
    repo.groups.add(group);
    repo.members.addAll([me, guest]);
    repo.expenses.add(
      SharedExpense(
        id: 'e-azad-1',
        groupId: 'g-azad',
        payerMemberId: guest.id,
        title: 'Kahvaltı',
        totalAmount: 100,
        category: 'Yemek',
        date: now,
        createdBy: 'u1',
        createdAt: now,
      ),
    );
    repo.splits.addAll([
      SharedExpenseSplit(
        id: 's-azad-1',
        expenseId: 'e-azad-1',
        memberId: me.id,
        shareAmount: 50,
      ),
      SharedExpenseSplit(
        id: 's-azad-2',
        expenseId: 'e-azad-1',
        memberId: guest.id,
        shareAmount: 50,
      ),
    ]);
    final detail = await repo.getGroupDetail('g-azad');
    return (repo: repo, detail: detail);
  }

  group('Ayni isimli uyeler ayrimi [P1]', () {
    testWidgets(
      'katilimci ciplerinde ve odeyen seciminde iki azad acikca ayrilir ve farkli avatar rengi alir',
      (tester) async {
        final seeded = await seedDuplicateAzadGroup();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SharedAddExpenseScreen(
              group: seeded.detail.group,
              members: seeded.detail.members,
              repository: seeded.repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(FilterChip, 'azad (Ben)'), findsOneWidget);
        expect(
          find.widgetWithText(FilterChip, 'azad (misafir)'),
          findsOneWidget,
        );

        final meAvatar = tester.widget<MemberAvatar>(
          find.byKey(const ValueKey('participant-avatar-m-azad-me')),
        );
        final guestAvatar = tester.widget<MemberAvatar>(
          find.byKey(const ValueKey('participant-avatar-m-azad-guest')),
        );
        expect(meAvatar.colorIndex, isNot(equals(guestAvatar.colorIndex)));
      },
    );

    testWidgets(
      'ana sayfa grup karti avatarlarinda ve grup detayinda iki azad ayrisir',
      (tester) async {
        final seeded = await seedDuplicateAzadGroup();

        // Ana sayfa grup kartı avatarları
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SharedGroupsScreen(repository: seeded.repo),
          ),
        );
        await tester.pumpAndSettle();

        final stackMeAvatar = tester.widget<MemberAvatar>(
          find.byKey(const ValueKey('avatar-m-azad-me')),
        );
        final stackGuestAvatar = tester.widget<MemberAvatar>(
          find.byKey(const ValueKey('avatar-m-azad-guest')),
        );
        expect(
          stackMeAvatar.colorIndex,
          isNot(equals(stackGuestAvatar.colorIndex)),
        );

        // Grup detayı (Harcamalar + Hesaplaşma + Üyeler)
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: SharedGroupDetailScreen(
              initialGroup: seeded.detail.group,
              repository: seeded.repo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('azad (misafir)'), findsOneWidget);

        // Hesaplaşma sekmesi
        await tester.tap(find.text('Hesaplaşma'));
        await tester.pumpAndSettle();
        expect(find.text('azad (Ben)'), findsWidgets);
        expect(find.text('azad (misafir)'), findsWidgets);

        final settleMe = tester.widget<MemberAvatar>(
          find.byKey(const ValueKey('settlement-avatar-m-azad-me')),
        );
        final settleGuest = tester.widget<MemberAvatar>(
          find.byKey(const ValueKey('settlement-avatar-m-azad-guest')),
        );
        expect(settleMe.colorIndex, isNot(equals(settleGuest.colorIndex)));
      },
    );
  });
}
