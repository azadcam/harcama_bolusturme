import 'dart:async';

import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/models/activity_log.dart';
import 'package:harcama_bolusturme/models/expense.dart';
import 'package:harcama_bolusturme/models/expense_history.dart';
import 'package:harcama_bolusturme/models/friendship.dart';
import 'package:harcama_bolusturme/models/guest_claim_request.dart';
import 'package:harcama_bolusturme/models/payment_method.dart';
import 'package:harcama_bolusturme/models/recurring_expense.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/models/user_profile.dart';
import 'package:harcama_bolusturme/services/debt_simplifier.dart';
import 'package:harcama_bolusturme/services/iban_helper.dart';
import 'package:harcama_bolusturme/services/recurring_period_calculator.dart';

class FakeOrtakRepository implements OrtakRepository {
  FakeOrtakRepository({bool signedInInitially = false}) {
    final now = DateTime.now();
    profiles['u1'] = UserProfile(
      id: 'u1',
      fullName: 'Ali Yılmaz',
      email: 'ali@example.com',
      userCode: 'ORT-1001',
      iban: 'TR330006100519786457841326',
      bankName: 'Ziraat Bankası',
      ibanHolderName: 'Ali Yılmaz',
      createdAt: now,
    );
    profiles['u2'] = UserProfile(
      id: 'u2',
      fullName: 'Ayşe Demir',
      email: 'ayse@example.com',
      userCode: 'ORT-2002',
      iban: 'TR340006200123456789012345',
      bankName: 'Garanti BBVA',
      ibanHolderName: 'Ayşe Demir',
      createdAt: now,
    );
    profiles['u3'] = UserProfile(
      id: 'u3',
      fullName: 'Mehmet Kaya',
      email: 'mehmet@example.com',
      userCode: 'ORT-3003',
      createdAt: now,
    );

    if (signedInInitially) {
      _currentUserId = 'u1';
    }
  }

  final Map<String, UserProfile> profiles = {};
  final List<Friendship> friendships = [];
  final List<SharedGroup> groups = [];
  final List<SharedGroupMember> members = [];
  final List<SharedExpense> expenses = [];
  final List<SharedExpenseSplit> splits = [];
  final List<SettlementRequestInfo> settlementRequests = [];
  final List<ActivityLog> activityLogs = [];
  final List<ExpenseHistoryEntry> expenseHistory = [];
  final List<GuestClaimRequest> guestClaimRequests = [];
  final List<RecurringExpense> recurringExpenses = [];

  final _authController = StreamController<String?>.broadcast();
  final _authEventController =
      StreamController<OrtakAuthStateChange>.broadcast();
  final Map<String, StreamController<void>> _groupStreams = {};
  int _counter = 100;
  String? _currentUserId;

  String? lastResetEmail;
  String? lastResetRedirectTo;
  OrtakException? resetPasswordError;
  String? lastUpdatedPassword;
  OrtakException? updatePasswordError;

  String _nextId(String prefix) => '$prefix-${++_counter}';

  void seedSampleGroup({
    String groupId = 'g1',
    String name = 'Ev Arkadaşları',
    String inviteCode = 'EV2026',
    bool withExpense = true,
  }) {
    final now = DateTime.now();
    groups.add(
      SharedGroup(
        id: groupId,
        name: name,
        inviteCode: inviteCode,
        createdBy: 'u1',
        createdAt: now,
      ),
    );
    final m1 = SharedGroupMember(
      id: 'm1-$groupId',
      groupId: groupId,
      userId: 'u1',
      displayName: 'Ali Yılmaz',
      joinedAt: now,
    );
    final m2 = SharedGroupMember(
      id: 'm2-$groupId',
      groupId: groupId,
      userId: 'u2',
      displayName: 'Ayşe Demir',
      joinedAt: now,
    );
    members.addAll([m1, m2]);

    if (withExpense) {
      expenses.add(
        SharedExpense(
          id: 'e1-$groupId',
          groupId: groupId,
          payerMemberId: m2.id,
          title: 'Market Alışverişi',
          totalAmount: 200,
          category: 'Market',
          date: now,
          createdBy: 'u2',
          createdAt: now,
        ),
      );
      splits.addAll([
        SharedExpenseSplit(
          id: 's1-$groupId',
          expenseId: 'e1-$groupId',
          memberId: m1.id,
          shareAmount: 100,
        ),
        SharedExpenseSplit(
          id: 's2-$groupId',
          expenseId: 'e1-$groupId',
          memberId: m2.id,
          shareAmount: 100,
        ),
      ]);
      activityLogs.add(
        ActivityLog(
          id: 'a1-$groupId',
          groupId: groupId,
          actorName: 'Ayşe Demir',
          actionType: 'expense_added',
          description: 'Ayşe Demir "Market Alışverişi" harcamasını ekledi.',
          amount: 200,
          createdAt: now,
        ),
      );
    }
  }

  void switchCurrentUser(String userId) {
    _currentUserId = userId;
    _authController.add(_currentUserId);
  }

  @override
  String? get currentUserId => _currentUserId;

  @override
  bool get isSignedIn => _currentUserId != null;

  void emitPasswordRecovery({String? userId}) {
    if (userId != null) {
      _currentUserId = userId;
      _authController.add(_currentUserId);
    }
    _authEventController.add(
      OrtakAuthStateChange(
        event: OrtakAuthEvent.passwordRecovery,
        userId: userId ?? _currentUserId,
      ),
    );
  }

  @override
  Stream<String?> authStateChanges() => _authController.stream;

  @override
  Stream<OrtakAuthStateChange> authEvents() => _authEventController.stream;

  @override
  Future<void> resetPasswordForEmail(
    String email, {
    String redirectTo = OrtakRepository.passwordResetRedirectTo,
  }) async {
    final trimmed = email.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
      throw const OrtakException(
        'Geçerli bir e-posta adresi girin.',
        type: OrtakErrorType.validation,
      );
    }
    if (resetPasswordError != null) {
      throw resetPasswordError!;
    }
    lastResetEmail = trimmed;
    lastResetRedirectTo = redirectTo;
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    if (newPassword.length < 6) {
      throw const OrtakException(
        'Şifre en az 6 karakter olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }
    if (updatePasswordError != null) {
      throw updatePasswordError!;
    }
    lastUpdatedPassword = newPassword;
    _authEventController.add(
      OrtakAuthStateChange(
        event: OrtakAuthEvent.userUpdated,
        userId: _currentUserId,
      ),
    );
  }

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    final match = profiles.values
        .where((p) => p.email.toLowerCase() == normalized)
        .firstOrNull;
    if (match == null) {
      throw const OrtakException('E-posta veya şifre hatalı.');
    }
    _currentUserId = match.id;
    _authController.add(_currentUserId);
    return match;
  }

  @override
  Future<UserProfile?> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final id = _nextId('u');
    final profile = UserProfile(
      id: id,
      fullName: fullName.trim(),
      email: email.trim(),
      userCode: 'ORT-${4000 + _counter}',
      createdAt: DateTime.now(),
    );
    profiles[id] = profile;
    _currentUserId = id;
    _authController.add(_currentUserId);
    return profile;
  }

  @override
  Future<void> signOut() async {
    _currentUserId = null;
    _authController.add(null);
    _authEventController.add(
      const OrtakAuthStateChange(event: OrtakAuthEvent.signedOut),
    );
  }

  @override
  Future<UserProfile?> getMyProfile() async {
    final uid = _currentUserId;
    if (uid == null) return null;
    return profiles[uid];
  }

  @override
  Future<UserProfile> updateMyProfile({
    required String fullName,
    String? iban,
    String? bankName,
    String? ibanHolderName,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açık değil.');
    final current = profiles[uid]!;
    final normalizedIban = iban == null || iban.trim().isEmpty
        ? null
        : IbanHelper.normalize(iban);
    if (normalizedIban != null &&
        !IbanHelper.isValidTurkishIban(normalizedIban)) {
      throw const OrtakException(
        'Geçersiz IBAN. TR ile başlayan ve mod-97 kontrolünü geçen 26 haneli bir IBAN girin.',
      );
    }
    final updated = current.copyWith(
      fullName: fullName.trim(),
      iban: normalizedIban,
      clearIban: normalizedIban == null,
      bankName: bankName?.trim().isEmpty ?? true ? null : bankName!.trim(),
      clearBankName: bankName?.trim().isEmpty ?? true,
      ibanHolderName: ibanHolderName?.trim().isEmpty ?? true
          ? null
          : ibanHolderName!.trim(),
      clearIbanHolderName: ibanHolderName?.trim().isEmpty ?? true,
    );
    profiles[uid] = updated;
    return updated;
  }

  @override
  Future<PublicUserLookup?> searchUserByCode(String userCode) async {
    final target = userCode.trim().toUpperCase();
    final profile = profiles.values
        .where((p) => p.userCode.toUpperCase() == target)
        .firstOrNull;
    if (profile == null) return null;
    return PublicUserLookup(
      id: profile.id,
      fullName: profile.fullName,
      userCode: profile.userCode,
    );
  }

  @override
  Future<List<Friendship>> getFriends() async => List.of(friendships);

  @override
  Future<void> addFriendByUserId(String friendUserId) async {
    if (friendships.any((f) => f.friendId == friendUserId)) {
      throw const OrtakException('Bu kullanıcı zaten arkadaş listenizde.');
    }
    final profile = profiles[friendUserId];
    if (profile == null) throw const OrtakException('Kullanıcı bulunamadı.');
    friendships.add(
      Friendship(
        id: _nextId('f'),
        friendId: profile.id,
        fullName: profile.fullName,
        userCode: profile.userCode,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> removeFriend(String friendshipId) async {
    friendships.removeWhere((f) => f.id == friendshipId);
  }

  @override
  Future<List<SharedGroupDetailData>> getGroupsWithDetails({
    bool includeArchived = true,
  }) async {
    final uid = _currentUserId;
    if (uid == null) return const [];
    final myGroupIds = members
        .where((m) => m.userId == uid && m.isActive)
        .map((m) => m.groupId)
        .toSet();
    final list = groups
        .where(
          (g) =>
              myGroupIds.contains(g.id) && (includeArchived || !g.isArchived),
        )
        .toList();
    final result = <SharedGroupDetailData>[];
    for (final group in list) {
      result.add(await getGroupDetail(group.id));
    }
    return result;
  }

  @override
  Future<SharedGroupDetailData> getGroupDetail(String groupId) async {
    final group = groups.firstWhere((g) => g.id == groupId);
    final groupMembers = members.where((m) => m.groupId == groupId).toList();
    final groupExpenses =
        expenses.where((e) => e.groupId == groupId && !e.isDeleted).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final expenseIds = groupExpenses.map((e) => e.id).toSet();
    final groupSplits = splits
        .where((s) => expenseIds.contains(s.expenseId))
        .toList();
    final groupRequests =
        settlementRequests.where((r) => r.groupId == groupId).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final groupHistory =
        expenseHistory.where((h) => h.groupId == groupId).toList()
          ..sort((a, b) => b.changedAt.compareTo(a.changedAt));
    final groupClaims =
        guestClaimRequests.where((c) => c.groupId == groupId).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final groupRecurring =
        recurringExpenses.where((r) => r.groupId == groupId).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final memberProfiles = <String, UserProfile>{
      for (final m in groupMembers)
        if (m.userId != null && profiles.containsKey(m.userId))
          m.userId!: profiles[m.userId]!,
      for (final c in groupClaims)
        if (profiles.containsKey(c.requesterUserId))
          c.requesterUserId: profiles[c.requesterUserId]!,
    };
    return SharedGroupDetailData(
      group: group,
      members: groupMembers,
      expenses: groupExpenses,
      splits: groupSplits,
      settlementRequests: groupRequests,
      memberProfiles: memberProfiles,
      expenseHistory: groupHistory,
      guestClaimRequests: groupClaims,
      recurringExpenses: groupRecurring,
    );
  }

  @override
  Future<SharedGroup> createGroup({
    required String name,
    required List<GroupMemberDraft> initialMembers,
  }) async {
    final uid = _currentUserId!;
    final me = profiles[uid]!;
    final group = SharedGroup(
      id: _nextId('g'),
      name: name.trim(),
      inviteCode: 'K${10000 + _counter}'.substring(0, 6),
      createdBy: uid,
      createdAt: DateTime.now(),
    );
    groups.insert(0, group);
    members.add(
      SharedGroupMember(
        id: _nextId('m'),
        groupId: group.id,
        userId: uid,
        displayName: me.fullName,
        joinedAt: DateTime.now(),
      ),
    );
    for (final draft in initialMembers) {
      if (draft.userId == uid) continue;
      members.add(
        SharedGroupMember(
          id: _nextId('m'),
          groupId: group.id,
          userId: draft.userId,
          displayName: draft.displayName,
          isGuest: draft.isGuest || draft.userId == null,
          joinedAt: DateTime.now(),
        ),
      );
    }
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: group.id,
        actorName: me.fullName,
        actionType: 'group_created',
        description: '${me.fullName} "${group.name}" grubunu oluşturdu.',
        createdAt: DateTime.now(),
      ),
    );
    return group;
  }

  @override
  Future<SharedGroup> joinGroupByInviteCode(String inviteCode) async {
    final code = inviteCode.trim().toUpperCase();
    final group = groups
        .where((g) => g.inviteCode.toUpperCase() == code)
        .firstOrNull;
    if (group == null) {
      throw const OrtakException('Bu davet koduna sahip bir grup bulunamadı.');
    }
    final uid = _currentUserId!;
    final existingIdx = members.indexWhere(
      (m) => m.groupId == group.id && m.userId == uid,
    );
    if (existingIdx < 0) {
      final me = profiles[uid]!;
      members.add(
        SharedGroupMember(
          id: _nextId('m'),
          groupId: group.id,
          userId: uid,
          displayName: me.fullName,
          joinedAt: DateTime.now(),
        ),
      );
      _notifyGroup(group.id);
    } else if (members[existingIdx].hasLeft) {
      members[existingIdx] = members[existingIdx].copyWith(clearLeftAt: true);
      _notifyGroup(group.id);
    }
    return group;
  }

  @override
  Future<String> regenerateInviteCode(String groupId) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    final index = groups.indexWhere((g) => g.id == groupId);
    if (index < 0) throw const OrtakException('Grup bulunamadı.');
    final group = groups[index];
    if (group.createdBy != uid) {
      throw const OrtakException(
        'Davet kodunu yalnızca grup kurucusu yenileyebilir.',
      );
    }

    String newCode;
    do {
      _counter++;
      newCode = 'R${(10000 + _counter) % 90000 + 10000}'.substring(0, 6);
    } while (newCode == group.inviteCode ||
        groups.any((g) => g.inviteCode == newCode));

    groups[index] = group.copyWith(inviteCode: newCode);
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'invite_code_regenerated',
        description: '${me?.fullName ?? 'Üye'} grup davet kodunu yeniledi.',
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
    return newCode;
  }

  @override
  Future<void> transferGroupOwnership({
    required String groupId,
    required String newOwnerUserId,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    final index = groups.indexWhere((g) => g.id == groupId);
    if (index < 0) throw const OrtakException('Grup bulunamadı.');
    final group = groups[index];
    if (group.createdBy != uid) {
      throw const OrtakException(
        'Kuruculuğu yalnızca mevcut grup kurucusu devredebilir.',
        type: OrtakErrorType.permission,
      );
    }
    if (newOwnerUserId == uid) {
      throw const OrtakException(
        'Kuruculuk devri için farklı bir aktif üye seçin.',
        type: OrtakErrorType.validation,
      );
    }
    final target = members
        .where(
          (m) =>
              m.groupId == groupId &&
              m.userId == newOwnerUserId &&
              m.isActive &&
              !m.isGuest,
        )
        .firstOrNull;
    if (target == null) {
      throw const OrtakException(
        'Kuruculuk yalnızca aktif ve kayıtlı bir grup üyesine devredilebilir.',
        type: OrtakErrorType.validation,
      );
    }

    groups[index] = SharedGroup(
      id: group.id,
      name: group.name,
      inviteCode: group.inviteCode,
      createdBy: newOwnerUserId,
      isArchived: group.isArchived,
      createdAt: group.createdAt,
    );
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'ownership_transferred',
        description:
            '${me?.fullName ?? 'Üye'}, grup kuruculuğunu ${target.displayName} kişisine devretti.',
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> setGroupArchived({
    required String groupId,
    required bool isArchived,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    final index = groups.indexWhere((g) => g.id == groupId);
    if (index < 0) throw const OrtakException('Grup bulunamadı.');
    final group = groups[index];
    if (group.createdBy != uid) {
      throw const OrtakException(
        'Grubu yalnızca grup kurucusu arşivleyebilir.',
        type: OrtakErrorType.permission,
      );
    }

    if (isArchived) {
      final hasPending = settlementRequests.any(
        (r) => r.groupId == groupId && r.isPending,
      );
      if (hasPending) {
        throw const OrtakException(
          'Grupta bekleyen ödeme talepleri bulunduğu için grup arşivlenemez.',
          type: OrtakErrorType.validation,
        );
      }

      final groupMembers = members.where((m) => m.groupId == groupId).toList();
      final groupExpenses = expenses
          .where((e) => e.groupId == groupId && !e.isDeleted)
          .toList();
      final expenseIds = groupExpenses.map((e) => e.id).toSet();
      final groupSplits = splits
          .where((s) => expenseIds.contains(s.expenseId))
          .toList();
      final summary = DebtSimplifier.simplify(
        members: groupMembers,
        expenses: groupExpenses,
        splits: groupSplits,
      );
      final hasUnsettled = summary.netBalancesKurusByMemberId.values.any(
        (kurus) => kurus != 0,
      );
      if (hasUnsettled) {
        throw const OrtakException(
          'Grupta kapatılmamış bakiyeler bulunduğu için grup arşivlenemez. Önce tüm borçları sıfırlayın.',
          type: OrtakErrorType.validation,
        );
      }
    }

    groups[index] = group.copyWith(isArchived: isArchived);
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: isArchived ? 'group_archived' : 'group_unarchived',
        description: isArchived
            ? '${me?.fullName ?? 'Üye'} grubu arşivledi.'
            : '${me?.fullName ?? 'Üye'} grubu arşivden çıkardı.',
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> addGroupMember({
    required String groupId,
    required GroupMemberDraft draft,
  }) async {
    members.add(
      SharedGroupMember(
        id: _nextId('m'),
        groupId: groupId,
        userId: draft.userId,
        displayName: draft.displayName,
        isGuest: draft.isGuest || draft.userId == null,
        joinedAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> removeGroupMember({
    required String groupId,
    required String memberId,
  }) async {
    final index = members.indexWhere(
      (m) => m.groupId == groupId && m.id == memberId,
    );
    if (index < 0) {
      throw const OrtakException('Üye bu grupta bulunamadı.');
    }
    final target = members[index];
    if (target.hasLeft) {
      throw const OrtakException('Bu üye zaten gruptan ayrılmış.');
    }

    final hasPending = settlementRequests.any(
      (r) =>
          r.groupId == groupId &&
          r.isPending &&
          (r.fromMemberId == memberId || r.toMemberId == memberId),
    );
    if (hasPending) {
      throw const OrtakException(
        'Bu üyenin bekleyen ödeme talebi bulunduğu için gruptan ayrılamaz.',
      );
    }

    final groupMembers = members.where((m) => m.groupId == groupId).toList();
    final groupExpenses = expenses
        .where((e) => e.groupId == groupId && !e.isDeleted)
        .toList();
    final expenseIds = groupExpenses.map((e) => e.id).toSet();
    final groupSplits = splits
        .where((s) => expenseIds.contains(s.expenseId))
        .toList();
    final summary = DebtSimplifier.simplify(
      members: groupMembers,
      expenses: groupExpenses,
      splits: groupSplits,
    );
    final netKurus = summary.netBalancesKurusByMemberId[memberId] ?? 0;
    if (netKurus > 0) {
      final amt = DebtSimplifier.fromKurus(netKurus).toStringAsFixed(2);
      throw OrtakException(
        'Bu üyenin grupta $amt TL alacağı olduğu için çıkarılamaz. '
        'Önce hesaplaşmayı tamamlayın.',
      );
    }
    if (netKurus < 0) {
      final amt = DebtSimplifier.fromKurus(-netKurus).toStringAsFixed(2);
      throw OrtakException(
        'Bu üyenin grupta $amt TL borcu olduğu için çıkarılamaz. '
        'Önce hesaplaşmayı tamamlayın.',
      );
    }

    final group = groups.where((g) => g.id == groupId).firstOrNull;
    if (target.userId != null && target.userId == group?.createdBy) {
      final hasOtherActive = members.any(
        (m) => m.groupId == groupId && m.isActive && m.id != memberId,
      );
      if (hasOtherActive) {
        throw const OrtakException(
          'Grupta başka aktif üyeler varken kurucu gruptan ayrılamaz. '
          'Önce kuruculuğu başka bir üyeye devredin.',
          type: OrtakErrorType.validation,
        );
      }
    }

    members[index] = target.copyWith(leftAt: DateTime.now());
    final me = _currentUserId == null ? null : profiles[_currentUserId!];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'member_left',
        description: '${target.displayName} gruptan ayrıldı.',
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<String?> uploadReceiptImage({
    required String groupId,
    required String localFilePath,
  }) async {
    return localFilePath;
  }

  @override
  Future<String?> resolveReceiptUrl(String? storedPathOrUrl) async =>
      storedPathOrUrl;

  final List<String> uploadedPaymentReceiptPaths = [];

  @override
  Future<String?> uploadPaymentReceiptImage({
    required String groupId,
    required String localFilePath,
  }) async {
    final normalized = localFilePath.trim();
    if (normalized.isEmpty) return null;
    final objectPath = '$groupId/receipt_${++_counter}.jpg';
    uploadedPaymentReceiptPaths.add(objectPath);
    return objectPath;
  }

  @override
  Future<String?> resolvePaymentReceiptUrl(String? storedPathOrUrl) async =>
      storedPathOrUrl;

  @override
  Future<void> addExpenseWithSplits({
    required String groupId,
    required String payerMemberId,
    required String title,
    required double totalAmount,
    required String category,
    required SplitType splitType,
    required DateTime date,
    String? receiptImageUrl,
    required List<ExpenseSplitDraft> splits,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw const OrtakException('Harcama başlığı boş olamaz.');
    }
    final totalKurus = DebtSimplifier.toKurus(totalAmount);
    if (totalKurus <= 0) {
      throw const OrtakException('Harcama tutarı sıfırdan büyük olmalıdır.');
    }
    if (splits.isEmpty) {
      throw const OrtakException('En az bir pay kaydı gereklidir.');
    }
    final groupMemberIds = members
        .where((m) => m.groupId == groupId)
        .map((m) => m.id)
        .toSet();
    if (!groupMemberIds.contains(payerMemberId)) {
      throw const OrtakException('Ödeyen üye bu gruba ait değil.');
    }

    var sumKurus = 0;
    for (final s in splits) {
      if (!groupMemberIds.contains(s.memberId)) {
        throw const OrtakException(
          'Paylar içinde bu gruba ait olmayan üye bulunuyor.',
        );
      }
      final shareKurus = DebtSimplifier.toKurus(s.shareAmount);
      if (shareKurus < 0) {
        throw const OrtakException('Pay tutarları negatif olamaz.');
      }
      sumKurus += shareKurus;
    }
    if (sumKurus != totalKurus) {
      throw OrtakException(
        'Payların toplamı harcama tutarına tam eşit olmalıdır '
        '(fark: ${totalKurus - sumKurus} kuruş).',
      );
    }

    final expenseId = _nextId('e');
    final me = profiles[_currentUserId!];
    expenses.insert(
      0,
      SharedExpense(
        id: expenseId,
        groupId: groupId,
        payerMemberId: payerMemberId,
        title: trimmedTitle,
        totalAmount: DebtSimplifier.fromKurus(totalKurus),
        category: category,
        splitType: splitType,
        date: date,
        receiptImageUrl: receiptImageUrl,
        createdBy: _currentUserId,
        createdAt: DateTime.now(),
      ),
    );
    for (final s in splits) {
      this.splits.add(
        SharedExpenseSplit(
          id: _nextId('s'),
          expenseId: expenseId,
          memberId: s.memberId,
          shareAmount: DebtSimplifier.fromKurus(
            DebtSimplifier.toKurus(s.shareAmount),
          ),
          sharePercent: s.sharePercent,
        ),
      );
    }
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'expense_added',
        description:
            '${me?.fullName ?? 'Üye'} "$trimmedTitle" harcamasını ekledi.',
        amount: DebtSimplifier.fromKurus(totalKurus),
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> updateExpenseWithSplits({
    required String groupId,
    required String expenseId,
    required String payerMemberId,
    required String title,
    required double totalAmount,
    required String category,
    required SplitType splitType,
    required DateTime date,
    String? receiptImageUrl,
    required List<ExpenseSplitDraft> splits,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');

    final index = expenses.indexWhere(
      (e) => e.id == expenseId && e.groupId == groupId,
    );
    if (index < 0 || expenses[index].isDeleted) {
      throw const OrtakException('Harcama bulunamadı veya iptal edilmiş.');
    }
    final old = expenses[index];
    if (old.isSettlement) {
      throw const OrtakException('Mahsuplaşma kayıtları düzenlenemez.');
    }

    final group = groups.where((g) => g.id == groupId).firstOrNull;
    final oldPayer = members
        .where((m) => m.id == old.payerMemberId)
        .firstOrNull;
    final isAuthorized =
        old.createdBy == uid ||
        group?.createdBy == uid ||
        (oldPayer?.userId != null && oldPayer!.userId == uid);
    if (!isAuthorized) {
      throw const OrtakException(
        'Bu harcamayı yalnızca ekleyen, ödeyen veya grup kurucusu düzenleyebilir.',
        type: OrtakErrorType.permission,
      );
    }

    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw const OrtakException(
        'Harcama başlığı boş olamaz.',
        type: OrtakErrorType.validation,
      );
    }
    final totalKurus = DebtSimplifier.toKurus(totalAmount);
    if (totalKurus <= 0) {
      throw const OrtakException(
        'Harcama tutarı sıfırdan büyük olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }
    if (splits.isEmpty) {
      throw const OrtakException(
        'En az bir pay kaydı gereklidir.',
        type: OrtakErrorType.validation,
      );
    }
    final groupMemberMap = {
      for (final m in members.where((m) => m.groupId == groupId)) m.id: m,
    };
    if (!groupMemberMap.containsKey(payerMemberId)) {
      throw const OrtakException(
        'Ödeyen üye bu gruba ait değil.',
        type: OrtakErrorType.validation,
      );
    }

    var sumKurus = 0;
    for (final s in splits) {
      if (!groupMemberMap.containsKey(s.memberId)) {
        throw const OrtakException(
          'Paylar içinde bu gruba ait olmayan üye bulunuyor.',
          type: OrtakErrorType.validation,
        );
      }
      final shareKurus = DebtSimplifier.toKurus(s.shareAmount);
      if (shareKurus < 0) {
        throw const OrtakException(
          'Pay tutarları negatif olamaz.',
          type: OrtakErrorType.validation,
        );
      }
      sumKurus += shareKurus;
    }
    if (sumKurus != totalKurus) {
      throw OrtakException(
        'Payların toplamı harcama tutarına tam eşit olmalıdır '
        '(fark: ${totalKurus - sumKurus} kuruş).',
        type: OrtakErrorType.validation,
      );
    }

    String splitsSignature(Iterable<({String memberId, int kurus})> items) {
      final list = items.map((i) => '${i.memberId}:${i.kurus}').toList()
        ..sort();
      return list.join('|');
    }

    final oldSplitsSig = splitsSignature(
      this.splits
          .where((s) => s.expenseId == expenseId)
          .map(
            (s) => (
              memberId: s.memberId,
              kurus: DebtSimplifier.toKurus(s.shareAmount),
            ),
          ),
    );
    final newSplitsSig = splitsSignature(
      splits.map(
        (s) => (
          memberId: s.memberId,
          kurus: DebtSimplifier.toKurus(s.shareAmount),
        ),
      ),
    );

    final now = DateTime.now();
    final me = profiles[uid];
    final actorName = me?.fullName ?? 'Üye';
    final oldTotalKurus = DebtSimplifier.toKurus(old.totalAmount);

    expenses[index] = old.copyWith(
      payerMemberId: payerMemberId,
      title: trimmedTitle,
      totalAmount: DebtSimplifier.fromKurus(totalKurus),
      category: category,
      splitType: splitType,
      date: date,
      receiptImageUrl: receiptImageUrl,
      clearReceiptImageUrl: receiptImageUrl == null,
      updatedAt: now,
    );

    this.splits.removeWhere((s) => s.expenseId == expenseId);
    for (final s in splits) {
      this.splits.add(
        SharedExpenseSplit(
          id: _nextId('s'),
          expenseId: expenseId,
          memberId: s.memberId,
          shareAmount: DebtSimplifier.fromKurus(
            DebtSimplifier.toKurus(s.shareAmount),
          ),
          sharePercent: s.sharePercent,
        ),
      );
    }

    var changedCount = 0;
    void recordHistory(String field, String oldVal, String newVal) {
      expenseHistory.insert(
        0,
        ExpenseHistoryEntry(
          id: _nextId('eh'),
          expenseId: expenseId,
          groupId: groupId,
          changedBy: uid,
          changerName: actorName,
          fieldName: field,
          oldValue: oldVal,
          newValue: newVal,
          changedAt: now,
        ),
      );
      changedCount++;
    }

    if (old.title != trimmedTitle) {
      recordHistory('title', old.title, trimmedTitle);
    }
    if (oldTotalKurus != totalKurus) {
      recordHistory(
        'total_amount',
        DebtSimplifier.fromKurus(oldTotalKurus).toStringAsFixed(2),
        DebtSimplifier.fromKurus(totalKurus).toStringAsFixed(2),
      );
    }
    if (old.category != category) {
      recordHistory('category', old.category, category);
    }
    if (old.payerMemberId != payerMemberId) {
      recordHistory(
        'payer_member_id',
        groupMemberMap[old.payerMemberId]?.displayName ?? 'Üye',
        groupMemberMap[payerMemberId]?.displayName ?? 'Üye',
      );
    }
    if (old.splitType != splitType) {
      recordHistory('split_type', old.splitType.value, splitType.value);
    }
    final oldDateOnly =
        '${old.date.day.toString().padLeft(2, '0')}.${old.date.month.toString().padLeft(2, '0')}.${old.date.year}';
    final newDateOnly =
        '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
    if (oldDateOnly != newDateOnly) {
      recordHistory('date', oldDateOnly, newDateOnly);
    }
    if (changedCount == 0 && oldSplitsSig != newSplitsSig) {
      recordHistory('splits', 'Önceki dağılım', 'Güncel dağılım');
    }

    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: actorName,
        actionType: 'expense_edited',
        description: '$actorName "$trimmedTitle" harcamasını düzenledi.',
        amount: DebtSimplifier.fromKurus(totalKurus),
        createdAt: now,
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> deleteExpense({
    required String groupId,
    required String expenseId,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');

    final index = expenses.indexWhere(
      (e) => e.id == expenseId && e.groupId == groupId,
    );
    if (index < 0 || expenses[index].isDeleted) {
      throw const OrtakException(
        'Harcama bulunamadı veya zaten iptal edilmiş.',
      );
    }

    final expense = expenses[index];
    final group = groups.where((g) => g.id == groupId).firstOrNull;
    final payerMember = members
        .where((m) => m.id == expense.payerMemberId)
        .firstOrNull;
    final isAuthorized =
        expense.createdBy == uid ||
        group?.createdBy == uid ||
        (payerMember?.userId != null && payerMember!.userId == uid);

    if (!isAuthorized) {
      throw const OrtakException(
        'Bu harcamayı yalnızca ekleyen, ödeyen veya grup kurucusu iptal edebilir.',
      );
    }

    expenses[index] = expense.copyWith(
      deletedAt: DateTime.now(),
      deletedBy: uid,
    );
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'expense_deleted',
        description:
            '${me?.fullName ?? 'Üye'} "${expense.title}" harcamasını iptal etti.',
        amount: expense.totalAmount,
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> restoreExpense({
    required String groupId,
    required String expenseId,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');

    final index = expenses.indexWhere(
      (e) => e.id == expenseId && e.groupId == groupId,
    );
    if (index < 0) {
      throw const OrtakException('Harcama bulunamadı.');
    }

    final expense = expenses[index];
    if (expense.isSettlement) {
      throw const OrtakException(
        'Bu işlem yalnızca harcama kayıtları için kullanılabilir.',
      );
    }
    if (!expense.isDeleted || expense.deletedAt == null) {
      throw const OrtakException('Bu harcama zaten aktif.');
    }

    final group = groups.where((g) => g.id == groupId).firstOrNull;
    final isAuthorized = expense.deletedBy == uid || group?.createdBy == uid;
    if (!isAuthorized) {
      throw const OrtakException(
        'Bu harcamayı yalnızca iptal eden kişi veya grup kurucusu geri alabilir.',
        type: OrtakErrorType.permission,
      );
    }

    if (DateTime.now().difference(expense.deletedAt!) >
        const Duration(minutes: 5)) {
      throw const OrtakException(
        'Harcama geri alma süresi (5 dakika) doldu.',
        type: OrtakErrorType.validation,
      );
    }

    expenses[index] = expense.copyWith(clearDeleted: true);
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'expense_restored',
        description:
            '${me?.fullName ?? 'Üye'} "${expense.title}" harcamasını geri aldı.',
        amount: expense.totalAmount,
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> createSettlementRequest({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required double amount,
    PaymentMethod paymentMethod = PaymentMethod.transfer,
    String? paymentNote,
    String? paymentReceiptPath,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    if (fromMemberId == toMemberId) {
      throw const OrtakException(
        'Kendinize ödeme talebi oluşturamazsınız.',
        type: OrtakErrorType.validation,
      );
    }
    final fromMember = members
        .where((m) => m.groupId == groupId && m.id == fromMemberId)
        .firstOrNull;
    final toMember = members
        .where((m) => m.groupId == groupId && m.id == toMemberId)
        .firstOrNull;
    if (fromMember == null || toMember == null) {
      throw const OrtakException(
        'Üye bu grupta bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    if (fromMember.userId == null || fromMember.userId != uid) {
      throw const OrtakException(
        'Yalnızca kendi borcunuz için ödeme bildirimi oluşturabilirsiniz.',
        type: OrtakErrorType.permission,
      );
    }

    final amountKurus = DebtSimplifier.toKurus(amount);
    if (amountKurus <= 0) {
      throw const OrtakException(
        'Ödeme tutarı sıfırdan büyük olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }

    final groupMembers = members.where((m) => m.groupId == groupId).toList();
    final groupExpenses = expenses
        .where((e) => e.groupId == groupId && !e.isDeleted)
        .toList();
    final expenseIds = groupExpenses.map((e) => e.id).toSet();
    final groupSplits = splits
        .where((s) => expenseIds.contains(s.expenseId))
        .toList();
    final summary = DebtSimplifier.simplify(
      members: groupMembers,
      expenses: groupExpenses,
      splits: groupSplits,
    );

    final debtorBalKurus =
        summary.netBalancesKurusByMemberId[fromMemberId] ?? 0;
    final creditorBalKurus =
        summary.netBalancesKurusByMemberId[toMemberId] ?? 0;
    final debtorDebtKurus = debtorBalKurus < 0 ? -debtorBalKurus : 0;
    final creditorCreditKurus = creditorBalKurus > 0 ? creditorBalKurus : 0;

    final pendingFromKurus = settlementRequests
        .where(
          (r) =>
              r.groupId == groupId &&
              r.isPending &&
              r.fromMemberId == fromMemberId,
        )
        .fold<int>(0, (sum, r) => sum + DebtSimplifier.toKurus(r.amount));
    final pendingToKurus = settlementRequests
        .where(
          (r) =>
              r.groupId == groupId && r.isPending && r.toMemberId == toMemberId,
        )
        .fold<int>(0, (sum, r) => sum + DebtSimplifier.toKurus(r.amount));

    final remainingLimitKurus = [
      debtorDebtKurus - pendingFromKurus,
      creditorCreditKurus - pendingToKurus,
    ].reduce((a, b) => a < b ? a : b);

    if (remainingLimitKurus <= 0) {
      throw const OrtakException(
        'Aktif bir açık borç bulunmuyor.',
        type: OrtakErrorType.validation,
      );
    }
    if (amountKurus > remainingLimitKurus) {
      throw OrtakException(
        'Ödeme tutarı kalan borç tutarından '
        '(${DebtSimplifier.fromKurus(remainingLimitKurus).toStringAsFixed(2)} TL) büyük olamaz.',
        type: OrtakErrorType.validation,
      );
    }

    final isPartial = amountKurus < remainingLimitKurus;
    final normalizedNote = paymentNote?.trim().isEmpty == true
        ? null
        : paymentNote?.trim();
    final normalizedReceipt = paymentReceiptPath?.trim().isEmpty == true
        ? null
        : paymentReceiptPath?.trim();
    final me = profiles[uid];
    settlementRequests.insert(
      0,
      SettlementRequestInfo(
        id: _nextId('sr'),
        groupId: groupId,
        fromMemberId: fromMemberId,
        toMemberId: toMemberId,
        amount: DebtSimplifier.fromKurus(amountKurus),
        status: 'pending',
        createdAt: DateTime.now(),
        paymentMethod: paymentMethod,
        paymentNote: normalizedNote,
        paymentReceiptPath: normalizedReceipt,
      ),
    );
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'settlement_requested',
        description: isPartial
            ? '${me?.fullName ?? 'Üye'} kısmi ödeme yaptığını bildirdi (onay bekliyor).'
            : '${me?.fullName ?? 'Üye'} ödeme yaptığını bildirdi.',
        amount: DebtSimplifier.fromKurus(amountKurus),
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> approveSettlementRequest(String requestId) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');

    final index = settlementRequests.indexWhere((r) => r.id == requestId);
    if (index < 0) throw const OrtakException('Ödeme talebi bulunamadı.');
    final req = settlementRequests[index];

    final fromMember = members
        .where((m) => m.id == req.fromMemberId)
        .firstOrNull;
    final toMember = members.where((m) => m.id == req.toMemberId).firstOrNull;
    if (fromMember?.userId == uid) {
      throw const OrtakException(
        'Kendi oluşturduğunuz ödeme talebini onaylayamazsınız.',
      );
    }
    if (toMember?.userId == null || toMember!.userId != uid) {
      throw const OrtakException(
        'Bu ödeme talebini yalnızca alacaklı üye onaylayabilir.',
      );
    }
    if (!req.isPending) {
      throw const OrtakException('Bu ödeme talebi zaten işleme alınmış.');
    }

    final groupMembers = members
        .where((m) => m.groupId == req.groupId)
        .toList();
    final groupExpenses = expenses
        .where((e) => e.groupId == req.groupId && !e.isDeleted)
        .toList();
    final expenseIds = groupExpenses.map((e) => e.id).toSet();
    final groupSplits = splits
        .where((s) => expenseIds.contains(s.expenseId))
        .toList();
    final summary = DebtSimplifier.simplify(
      members: groupMembers,
      expenses: groupExpenses,
      splits: groupSplits,
    );
    final debtorBal = summary.netBalancesKurusByMemberId[req.fromMemberId] ?? 0;
    final creditorBal = summary.netBalancesKurusByMemberId[req.toMemberId] ?? 0;
    final openDebtKurus = [
      debtorBal < 0 ? -debtorBal : 0,
      creditorBal > 0 ? creditorBal : 0,
    ].reduce((a, b) => a < b ? a : b);
    final reqKurus = DebtSimplifier.toKurus(req.amount);
    if (reqKurus <= 0 || reqKurus > openDebtKurus) {
      throw const OrtakException(
        'Ödeme tutarı güncel kalan borçtan büyük olduğu için onaylanamıyor.',
        type: OrtakErrorType.validation,
      );
    }
    final isPartial = reqKurus < openDebtKurus;

    final expenseId = _nextId('e');
    expenses.insert(
      0,
      SharedExpense(
        id: expenseId,
        groupId: req.groupId,
        payerMemberId: req.fromMemberId,
        title: isPartial ? 'Kısmi Borç Ödemesi' : 'Borç Ödemesi',
        totalAmount: DebtSimplifier.fromKurus(reqKurus),
        category: ExpenseCategories.settlement,
        splitType: SplitType.custom,
        date: DateTime.now(),
        isSettlement: true,
        createdBy: uid,
        createdAt: DateTime.now(),
        paymentMethod: req.paymentMethod,
        paymentNote: req.paymentNote,
        paymentReceiptPath: req.paymentReceiptPath,
      ),
    );
    splits.add(
      SharedExpenseSplit(
        id: _nextId('s'),
        expenseId: expenseId,
        memberId: req.toMemberId,
        shareAmount: DebtSimplifier.fromKurus(reqKurus),
      ),
    );
    settlementRequests[index] = SettlementRequestInfo(
      id: req.id,
      groupId: req.groupId,
      fromMemberId: req.fromMemberId,
      toMemberId: req.toMemberId,
      amount: DebtSimplifier.fromKurus(reqKurus),
      status: 'approved',
      createdAt: req.createdAt,
      resolvedAt: DateTime.now(),
      paymentMethod: req.paymentMethod,
      paymentNote: req.paymentNote,
      paymentReceiptPath: req.paymentReceiptPath,
    );
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: req.groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'settlement_approved',
        description: isPartial
            ? '${me?.fullName ?? 'Üye'} kısmi ödeme talebini onayladı.'
            : '${me?.fullName ?? 'Üye'} ödeme talebini onayladı.',
        amount: DebtSimplifier.fromKurus(reqKurus),
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(req.groupId);
  }

  @override
  Future<void> rejectSettlementRequest(String requestId) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');

    final index = settlementRequests.indexWhere((r) => r.id == requestId);
    if (index < 0) throw const OrtakException('Ödeme talebi bulunamadı.');
    final req = settlementRequests[index];

    final fromMember = members
        .where((m) => m.id == req.fromMemberId)
        .firstOrNull;
    final toMember = members.where((m) => m.id == req.toMemberId).firstOrNull;
    if (fromMember?.userId == uid) {
      throw const OrtakException(
        'Kendi oluşturduğunuz ödeme talebini reddedemezsiniz.',
      );
    }
    if (toMember?.userId == null || toMember!.userId != uid) {
      throw const OrtakException(
        'Bu ödeme talebini yalnızca alacaklı üye reddedebilir.',
      );
    }
    if (!req.isPending) {
      throw const OrtakException('Bu ödeme talebi zaten işleme alınmış.');
    }

    settlementRequests[index] = SettlementRequestInfo(
      id: req.id,
      groupId: req.groupId,
      fromMemberId: req.fromMemberId,
      toMemberId: req.toMemberId,
      amount: req.amount,
      status: 'rejected',
      createdAt: req.createdAt,
      resolvedAt: DateTime.now(),
      paymentMethod: req.paymentMethod,
      paymentNote: req.paymentNote,
      paymentReceiptPath: req.paymentReceiptPath,
    );
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: req.groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'settlement_rejected',
        description: '${me?.fullName ?? 'Üye'} ödeme talebini reddetti.',
        amount: req.amount,
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(req.groupId);
  }

  @override
  Future<String> recordGuestSettlement({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required double amount,
    PaymentMethod paymentMethod = PaymentMethod.transfer,
    String? paymentNote,
    String? paymentReceiptPath,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    if (fromMemberId == toMemberId) {
      throw const OrtakException(
        'Aynı üye için ödeme kaydı oluşturulamaz.',
        type: OrtakErrorType.validation,
      );
    }
    final group = groups.where((g) => g.id == groupId).firstOrNull;
    if (group == null) {
      throw const OrtakException(
        'Grup bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    final fromMember = members
        .where((m) => m.groupId == groupId && m.id == fromMemberId)
        .firstOrNull;
    final toMember = members
        .where((m) => m.groupId == groupId && m.id == toMemberId)
        .firstOrNull;
    if (fromMember == null || toMember == null) {
      throw const OrtakException(
        'Üye bu grupta bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    if (fromMember.hasLeft || toMember.hasLeft) {
      throw const OrtakException(
        'Ayrılmış üye için ödeme kaydedilemez.',
        type: OrtakErrorType.validation,
      );
    }
    if (!fromMember.isGuest || fromMember.userId != null) {
      throw const OrtakException(
        'Bu işlem yalnızca misafir borçlular için kullanılabilir.',
        type: OrtakErrorType.validation,
      );
    }
    if (toMember.userId != null) {
      if (toMember.userId != uid) {
        throw const OrtakException(
          'Misafir ödemesini yalnızca ilgili alacaklı üye kaydedebilir.',
          type: OrtakErrorType.permission,
        );
      }
    } else if (group.createdBy != uid) {
      throw const OrtakException(
        'Misafir alacaklı adına ödemeyi yalnızca grup kurucusu kaydedebilir.',
        type: OrtakErrorType.permission,
      );
    }

    final amountKurus = DebtSimplifier.toKurus(amount);
    if (amountKurus <= 0) {
      throw const OrtakException(
        'Ödeme tutarı sıfırdan büyük olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }

    final groupMembers = members.where((m) => m.groupId == groupId).toList();
    final groupExpenses = expenses
        .where((e) => e.groupId == groupId && !e.isDeleted)
        .toList();
    final expenseIds = groupExpenses.map((e) => e.id).toSet();
    final groupSplits = splits
        .where((s) => expenseIds.contains(s.expenseId))
        .toList();
    final summary = DebtSimplifier.simplify(
      members: groupMembers,
      expenses: groupExpenses,
      splits: groupSplits,
    );

    final debtorBal = summary.netBalancesKurusByMemberId[fromMemberId] ?? 0;
    final creditorBal = summary.netBalancesKurusByMemberId[toMemberId] ?? 0;
    final debtorDebt = debtorBal < 0 ? -debtorBal : 0;
    final creditorCredit = creditorBal > 0 ? creditorBal : 0;
    final pendingFrom = settlementRequests
        .where(
          (r) =>
              r.groupId == groupId &&
              r.isPending &&
              r.fromMemberId == fromMemberId,
        )
        .fold<int>(0, (sum, r) => sum + DebtSimplifier.toKurus(r.amount));
    final pendingTo = settlementRequests
        .where(
          (r) =>
              r.groupId == groupId && r.isPending && r.toMemberId == toMemberId,
        )
        .fold<int>(0, (sum, r) => sum + DebtSimplifier.toKurus(r.amount));
    final openDebtKurus = [
      debtorDebt - pendingFrom,
      creditorCredit - pendingTo,
    ].reduce((a, b) => a < b ? a : b);

    if (openDebtKurus <= 0) {
      throw const OrtakException(
        'Aktif bir açık borç bulunmuyor.',
        type: OrtakErrorType.validation,
      );
    }
    if (amountKurus > openDebtKurus) {
      throw OrtakException(
        'Ödeme tutarı kalan borç tutarından '
        '(${DebtSimplifier.fromKurus(openDebtKurus).toStringAsFixed(2)} TL) büyük olamaz.',
        type: OrtakErrorType.validation,
      );
    }

    final isPartial = amountKurus < openDebtKurus;
    final normalizedNote = paymentNote?.trim().isEmpty == true
        ? null
        : paymentNote?.trim();
    final normalizedReceipt = paymentReceiptPath?.trim().isEmpty == true
        ? null
        : paymentReceiptPath?.trim();
    final expenseId = _nextId('e');
    expenses.insert(
      0,
      SharedExpense(
        id: expenseId,
        groupId: groupId,
        payerMemberId: fromMemberId,
        title: isPartial ? 'Kısmi Misafir Ödemesi' : 'Misafir Ödemesi',
        totalAmount: DebtSimplifier.fromKurus(amountKurus),
        category: ExpenseCategories.settlement,
        splitType: SplitType.custom,
        date: DateTime.now(),
        isSettlement: true,
        createdBy: uid,
        createdAt: DateTime.now(),
        paymentMethod: paymentMethod,
        paymentNote: normalizedNote,
        paymentReceiptPath: normalizedReceipt,
      ),
    );
    splits.add(
      SharedExpenseSplit(
        id: _nextId('s'),
        expenseId: expenseId,
        memberId: toMemberId,
        shareAmount: DebtSimplifier.fromKurus(amountKurus),
      ),
    );
    final actorName = profiles[uid]?.fullName ?? 'Üye';
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: actorName,
        actionType: 'guest_settlement_recorded',
        description: isPartial
            ? '$actorName, ${fromMember.displayName} için kısmi misafir ödemesi kaydetti.'
            : '$actorName, ${fromMember.displayName} için misafir ödemesi kaydetti.',
        amount: DebtSimplifier.fromKurus(amountKurus),
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
    return expenseId;
  }

  @override
  Future<void> cancelSettlement({
    required String groupId,
    required String expenseId,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');

    final index = expenses.indexWhere(
      (e) => e.id == expenseId && e.groupId == groupId,
    );
    if (index < 0 || expenses[index].isDeleted) {
      throw const OrtakException(
        'Ödeme kaydı bulunamadı veya zaten iptal edilmiş.',
        type: OrtakErrorType.notFound,
      );
    }

    final expense = expenses[index];
    if (!expense.isSettlement) {
      throw const OrtakException(
        'Bu işlem yalnızca ödeme kayıtları için kullanılabilir.',
        type: OrtakErrorType.validation,
      );
    }

    final isCreditorUser = splits
        .where((s) => s.expenseId == expense.id)
        .any(
          (s) => members.any(
            (m) => m.id == s.memberId && m.userId != null && m.userId == uid,
          ),
        );
    if (expense.createdBy != uid && !isCreditorUser) {
      throw const OrtakException(
        'Bu ödeme kaydını yalnızca ödemeyi kaydeden alacaklı iptal edebilir.',
        type: OrtakErrorType.permission,
      );
    }

    expenses[index] = expense.copyWith(
      deletedAt: DateTime.now(),
      deletedBy: uid,
    );
    final actorName = profiles[uid]?.fullName ?? 'Üye';
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: actorName,
        actionType: 'settlement_cancelled',
        description: '$actorName "${expense.title}" ödeme kaydını iptal etti.',
        amount: expense.totalAmount,
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> requestGuestClaim({
    required String groupId,
    required String guestMemberId,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    final isActiveMember = members.any(
      (m) => m.groupId == groupId && m.userId == uid && m.isActive,
    );
    if (!isActiveMember) {
      throw const OrtakException(
        'Bu talep için grubun aktif üyesi olmalısınız.',
        type: OrtakErrorType.permission,
      );
    }
    final guest = members
        .where((m) => m.groupId == groupId && m.id == guestMemberId)
        .firstOrNull;
    if (guest == null) {
      throw const OrtakException(
        'Misafir üye bu grupta bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    if (!guest.isGuest || guest.userId != null) {
      throw const OrtakException(
        'Bu üye zaten gerçek bir kullanıcı hesabına bağlı.',
        type: OrtakErrorType.validation,
      );
    }
    if (guest.hasLeft) {
      throw const OrtakException(
        'Ayrılmış bir misafir üye için eşleşme talebi açılamaz.',
        type: OrtakErrorType.validation,
      );
    }
    final hasPending = guestClaimRequests.any(
      (c) => c.guestMemberId == guestMemberId && c.isPending,
    );
    if (hasPending) {
      throw const OrtakException(
        'Bu misafir üye için zaten bekleyen bir eşleşme talebi var.',
        type: OrtakErrorType.validation,
      );
    }

    guestClaimRequests.insert(
      0,
      GuestClaimRequest(
        id: _nextId('gcr'),
        groupId: groupId,
        guestMemberId: guestMemberId,
        requesterUserId: uid,
        status: 'pending',
        createdAt: DateTime.now(),
      ),
    );
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'guest_claim_requested',
        description:
            '${me?.fullName ?? 'Üye'}, "${guest.displayName}" misafir kaydı için eşleşme talebi gönderdi.',
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(groupId);
  }

  @override
  Future<void> approveGuestClaim(String claimId) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    final claimIdx = guestClaimRequests.indexWhere((c) => c.id == claimId);
    if (claimIdx < 0) {
      throw const OrtakException(
        'Eşleşme talebi bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    final claim = guestClaimRequests[claimIdx];
    final group = groups.where((g) => g.id == claim.groupId).firstOrNull;
    if (group?.createdBy != uid) {
      throw const OrtakException(
        'Misafir eşleşme talebini yalnızca grup kurucusu onaylayabilir.',
        type: OrtakErrorType.permission,
      );
    }
    if (!claim.isPending) {
      throw const OrtakException(
        'Bu eşleşme talebi zaten işleme alınmış.',
        type: OrtakErrorType.validation,
      );
    }

    final guestIdx = members.indexWhere(
      (m) => m.groupId == claim.groupId && m.id == claim.guestMemberId,
    );
    if (guestIdx < 0 ||
        !members[guestIdx].isGuest ||
        members[guestIdx].userId != null) {
      throw const OrtakException(
        'Misafir üye kaydı zaten bağlanmış veya bulunamadı.',
        type: OrtakErrorType.validation,
      );
    }

    final existingIdx = members.indexWhere(
      (m) =>
          m.groupId == claim.groupId &&
          m.userId == claim.requesterUserId &&
          m.id != claim.guestMemberId,
    );
    if (existingIdx >= 0) {
      final existingId = members[existingIdx].id;
      final hasRefs =
          expenses.any((e) => e.payerMemberId == existingId) ||
          splits.any((s) => s.memberId == existingId) ||
          settlementRequests.any(
            (r) => r.fromMemberId == existingId || r.toMemberId == existingId,
          );
      if (hasRefs) {
        throw const OrtakException(
          'Kullanıcının mevcut üye kaydında harcama veya ödeme bulunduğu için otomatik birleştirme yapılamadı.',
          type: OrtakErrorType.validation,
        );
      }
      members.removeAt(existingIdx);
    }

    final updatedGuestIdx = members.indexWhere(
      (m) => m.groupId == claim.groupId && m.id == claim.guestMemberId,
    );
    final guest = members[updatedGuestIdx];
    final requester = profiles[claim.requesterUserId];
    members[updatedGuestIdx] = SharedGroupMember(
      id: guest.id,
      groupId: guest.groupId,
      userId: claim.requesterUserId,
      displayName: requester?.fullName ?? guest.displayName,
      isGuest: false,
      joinedAt: guest.joinedAt,
      leftAt: guest.leftAt,
    );
    guestClaimRequests[claimIdx] = claim.copyWith(
      status: 'approved',
      resolvedAt: DateTime.now(),
    );
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: claim.groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'guest_claim_approved',
        description:
            '${me?.fullName ?? 'Üye'}, "${guest.displayName}" misafir kaydını '
            '${requester?.fullName ?? 'kullanıcı'} hesabına bağladı.',
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(claim.groupId);
  }

  @override
  Future<void> rejectGuestClaim(String claimId) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    final claimIdx = guestClaimRequests.indexWhere((c) => c.id == claimId);
    if (claimIdx < 0) {
      throw const OrtakException(
        'Eşleşme talebi bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    final claim = guestClaimRequests[claimIdx];
    final group = groups.where((g) => g.id == claim.groupId).firstOrNull;
    if (group?.createdBy != uid) {
      throw const OrtakException(
        'Misafir eşleşme talebini yalnızca grup kurucusu reddedebilir.',
        type: OrtakErrorType.permission,
      );
    }
    if (!claim.isPending) {
      throw const OrtakException(
        'Bu eşleşme talebi zaten işleme alınmış.',
        type: OrtakErrorType.validation,
      );
    }
    guestClaimRequests[claimIdx] = claim.copyWith(
      status: 'rejected',
      resolvedAt: DateTime.now(),
    );
    final guest = members.where((m) => m.id == claim.guestMemberId).firstOrNull;
    final me = profiles[uid];
    activityLogs.insert(
      0,
      ActivityLog(
        id: _nextId('a'),
        groupId: claim.groupId,
        actorName: me?.fullName ?? 'Üye',
        actionType: 'guest_claim_rejected',
        description:
            '${me?.fullName ?? 'Üye'}, "${guest?.displayName ?? 'misafir'}" eşleşme talebini reddetti.',
        createdAt: DateTime.now(),
      ),
    );
    _notifyGroup(claim.groupId);
  }

  @override
  Future<void> createRecurringExpense({
    required String groupId,
    required String payerMemberId,
    required String title,
    required double totalAmount,
    required String category,
    required RecurringFrequency frequency,
    required int dayOfPeriod,
    required SplitType splitType,
    required List<RecurringSplitConfigItem> splitConfig,
    required DateTime startDate,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    final totalKurus = DebtSimplifier.toKurus(totalAmount);
    if (title.trim().isEmpty || totalKurus <= 0 || splitConfig.isEmpty) {
      throw const OrtakException(
        'Geçerli başlık, tutar ve katılımcı bilgisi girin.',
        type: OrtakErrorType.validation,
      );
    }
    final template = RecurringExpense(
      id: _nextId('rec'),
      groupId: groupId,
      payerMemberId: payerMemberId,
      title: title.trim(),
      totalAmount: DebtSimplifier.fromKurus(totalKurus),
      category: category,
      frequency: frequency,
      dayOfPeriod: dayOfPeriod,
      splitType: splitType,
      splitConfig: splitConfig,
      startDate: DateTime(startDate.year, startDate.month, startDate.day),
      isActive: true,
      createdBy: uid,
      createdAt: DateTime.now(),
    );
    RecurringPeriodCalculator.computeSplits(template);
    recurringExpenses.insert(0, template);
    _notifyGroup(groupId);
  }

  @override
  Future<void> updateRecurringExpense({
    required String groupId,
    required String recurringId,
    required String payerMemberId,
    required String title,
    required double totalAmount,
    required String category,
    required RecurringFrequency frequency,
    required int dayOfPeriod,
    required SplitType splitType,
    required List<RecurringSplitConfigItem> splitConfig,
    required DateTime startDate,
  }) async {
    final idx = recurringExpenses.indexWhere(
      (r) => r.id == recurringId && r.groupId == groupId,
    );
    if (idx < 0) {
      throw const OrtakException(
        'Tekrarlayan gider şablonu bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    final totalKurus = DebtSimplifier.toKurus(totalAmount);
    final updated = recurringExpenses[idx].copyWith(
      payerMemberId: payerMemberId,
      title: title.trim(),
      totalAmount: DebtSimplifier.fromKurus(totalKurus),
      category: category,
      frequency: frequency,
      dayOfPeriod: dayOfPeriod,
      splitType: splitType,
      splitConfig: splitConfig,
      startDate: DateTime(startDate.year, startDate.month, startDate.day),
    );
    RecurringPeriodCalculator.computeSplits(updated);
    // Yalnızca şablon güncellenir; geçmiş üretilmiş harcamalar değişmez.
    recurringExpenses[idx] = updated;
    _notifyGroup(groupId);
  }

  @override
  Future<void> setRecurringExpenseActive({
    required String groupId,
    required String recurringId,
    required bool isActive,
  }) async {
    final idx = recurringExpenses.indexWhere(
      (r) => r.id == recurringId && r.groupId == groupId,
    );
    if (idx < 0) {
      throw const OrtakException(
        'Tekrarlayan gider şablonu bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    recurringExpenses[idx] = recurringExpenses[idx].copyWith(
      isActive: isActive,
    );
    _notifyGroup(groupId);
  }

  @override
  Future<int> generateDueRecurringExpenses(
    String groupId, {
    DateTime? asOfDate,
  }) async {
    final uid = _currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    final today = asOfDate ?? DateTime.now();
    var createdCount = 0;

    final templates = recurringExpenses
        .where((r) => r.groupId == groupId && r.isActive)
        .toList();
    for (final template in templates) {
      final duePeriods = RecurringPeriodCalculator.duePeriods(
        template,
        asOfDate: today,
      );
      if (duePeriods.isEmpty) continue;
      final splitDrafts = RecurringPeriodCalculator.computeSplits(template);
      final totalKurus = DebtSimplifier.toKurus(template.totalAmount);

      for (final period in duePeriods) {
        final alreadyExists = expenses.any(
          (e) =>
              e.recurringId == template.id &&
              e.recurringPeriod == period.periodKey,
        );
        if (alreadyExists) continue;

        final expenseId = _nextId('e');
        expenses.insert(
          0,
          SharedExpense(
            id: expenseId,
            groupId: groupId,
            payerMemberId: template.payerMemberId,
            title: template.title,
            totalAmount: DebtSimplifier.fromKurus(totalKurus),
            category: template.category,
            splitType: template.splitType,
            date: period.dueDate,
            isSettlement: false,
            createdBy: template.createdBy ?? uid,
            createdAt: DateTime.now(),
            recurringId: template.id,
            recurringPeriod: period.periodKey,
          ),
        );
        for (final s in splitDrafts) {
          splits.add(
            SharedExpenseSplit(
              id: _nextId('s'),
              expenseId: expenseId,
              memberId: s.memberId,
              shareAmount: DebtSimplifier.fromKurus(
                DebtSimplifier.toKurus(s.shareAmount),
              ),
              sharePercent: s.sharePercent,
            ),
          );
        }
        activityLogs.insert(
          0,
          ActivityLog(
            id: _nextId('a'),
            groupId: groupId,
            actorName: profiles[uid]?.fullName ?? 'Sistem',
            actionType: 'recurring_expense_generated',
            description:
                '"${template.title}" tekrarlayan gideri (${period.periodKey}) oluşturuldu.',
            amount: DebtSimplifier.fromKurus(totalKurus),
            createdAt: DateTime.now(),
          ),
        );
        createdCount++;
      }
    }
    if (createdCount > 0) {
      _notifyGroup(groupId);
    }
    return createdCount;
  }

  @override
  Future<List<ActivityLog>> getAllActivityLogs() async =>
      List.of(activityLogs)..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Stream<void> watchGroupChanges(String groupId) {
    return _groupStreams
        .putIfAbsent(groupId, StreamController<void>.broadcast)
        .stream;
  }

  void _notifyGroup(String groupId) {
    final stream = _groupStreams[groupId];
    if (stream != null && !stream.isClosed) {
      stream.add(null);
    }
  }
}
