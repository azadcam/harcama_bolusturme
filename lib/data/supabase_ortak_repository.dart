import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/activity_log.dart';
import '../models/expense.dart';
import '../models/friendship.dart';
import '../models/settlement_request.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';
import '../services/iban_helper.dart';
import 'ortak_repository.dart';

class SupabaseOrtakRepository implements OrtakRepository {
  SupabaseOrtakRepository(this._client);

  final SupabaseClient _client;

  static const String _receiptsBucket = 'receipts';

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  bool get isSignedIn => currentUserId != null;

  @override
  Stream<String?> authStateChanges() {
    return _client.auth.onAuthStateChange.map(
      (event) => event.session?.user.id,
    );
  }

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const OrtakException(
          'Giriş yapılamadı. Bilgilerinizi kontrol edin.',
        );
      }
      final profile = await getMyProfile();
      if (profile == null) {
        throw const OrtakException(
          'Profil kaydı bulunamadı. Lütfen SQL şemasındaki tetikleyicinin kurulu olduğundan emin olun.',
        );
      }
      return profile;
    } on AuthException catch (e) {
      throw OrtakException(_mapAuthError(e));
    } on OrtakException {
      rethrow;
    } catch (_) {
      throw const OrtakException(
        'Bağlantı kurulamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.',
      );
    }
  }

  @override
  Future<UserProfile?> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': fullName.trim()},
      );
      if (response.session == null) {
        // E-posta doğrulaması aktifse kullanıcıdan e-postasını onaylaması istenir.
        return null;
      }
      // Trigger'ın profil satırını yazması için kısa bekleme ile tekrar dene.
      for (var i = 0; i < 4; i++) {
        final profile = await getMyProfile();
        if (profile != null) return profile;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      return null;
    } on AuthException catch (e) {
      throw OrtakException(_mapAuthError(e));
    } catch (_) {
      throw const OrtakException(
        'Kayıt sırasında bir hata oluştu. Lütfen tekrar deneyin.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (_) {
      throw const OrtakException('Çıkış yapılırken bir hata oluştu.');
    }
  }

  @override
  Future<UserProfile?> getMyProfile() async {
    final uid = currentUserId;
    if (uid == null) return null;
    try {
      final row = await _client
          .from('profiles')
          .select()
          .eq('id', uid)
          .maybeSingle();
      if (row == null) return null;
      return UserProfile.fromMap(row);
    } catch (_) {
      throw const OrtakException('Profil bilgileri alınamadı.');
    }
  }

  @override
  Future<UserProfile> updateMyProfile({
    required String fullName,
    String? iban,
    String? bankName,
    String? ibanHolderName,
  }) async {
    final uid = currentUserId;
    if (uid == null) {
      throw const OrtakException('Oturum açık değil.');
    }
    final normalizedIban = iban == null || iban.trim().isEmpty
        ? null
        : IbanHelper.normalize(iban);
    if (normalizedIban != null &&
        !IbanHelper.isValidTurkishIban(normalizedIban)) {
      throw const OrtakException(
        'IBAN TR ile başlamalı ve toplam 26 karakter (TR + 24 rakam) olmalıdır.',
      );
    }

    try {
      final updated = await _client
          .from('profiles')
          .update({
            'full_name': fullName.trim(),
            'iban': normalizedIban,
            'bank_name': bankName == null || bankName.trim().isEmpty
                ? null
                : bankName.trim(),
            'iban_holder_name':
                ibanHolderName == null || ibanHolderName.trim().isEmpty
                ? null
                : ibanHolderName.trim(),
          })
          .eq('id', uid)
          .select()
          .single();
      return UserProfile.fromMap(updated);
    } on OrtakException {
      rethrow;
    } catch (_) {
      throw const OrtakException('Profil güncellenirken bir hata oluştu.');
    }
  }

  @override
  Future<PublicUserLookup?> searchUserByCode(String userCode) async {
    try {
      final result = await _client.rpc(
        'search_user_by_code',
        params: {'p_code': userCode.trim().toUpperCase()},
      );
      if (result is List && result.isNotEmpty) {
        return PublicUserLookup.fromMap(
          Map<String, dynamic>.from(result.first as Map),
        );
      }
      return null;
    } catch (_) {
      throw const OrtakException('Kullanıcı aranırken bir hata oluştu.');
    }
  }

  @override
  Future<List<Friendship>> getFriends() async {
    try {
      final result = await _client.rpc('get_my_friends');
      if (result is! List) return const [];
      return result
          .map(
            (row) => Friendship.fromMap(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
    } catch (_) {
      throw const OrtakException('Arkadaş listesi yüklenemedi.');
    }
  }

  @override
  Future<void> addFriendByUserId(String friendUserId) async {
    final uid = currentUserId;
    if (uid == null) throw const OrtakException('Oturum açık değil.');
    if (uid == friendUserId) {
      throw const OrtakException('Kendinizi arkadaş olarak ekleyemezsiniz.');
    }
    try {
      await _client.from('friendships').insert({
        'user_id': uid,
        'friend_id': friendUserId,
      });
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw const OrtakException('Bu kullanıcı zaten arkadaş listenizde.');
      }
      throw const OrtakException('Arkadaş eklenirken bir hata oluştu.');
    } catch (_) {
      throw const OrtakException('Arkadaş eklenirken bir hata oluştu.');
    }
  }

  @override
  Future<void> removeFriend(String friendshipId) async {
    try {
      await _client.from('friendships').delete().eq('id', friendshipId);
    } catch (_) {
      throw const OrtakException('Arkadaş silinirken bir hata oluştu.');
    }
  }

  @override
  Future<List<SharedGroupDetailData>> getGroupsWithDetails({
    bool includeArchived = true,
  }) async {
    try {
      var query = _client.from('groups').select();
      if (!includeArchived) {
        query = query.eq('is_archived', false);
      }
      final groupRows = await query.order('created_at', ascending: false);
      final groups = groupRows.map(SharedGroup.fromMap).toList();
      if (groups.isEmpty) return const [];

      final details = <SharedGroupDetailData>[];
      for (final group in groups) {
        details.add(await getGroupDetail(group.id));
      }
      return details;
    } on OrtakException {
      rethrow;
    } catch (_) {
      throw const OrtakException('Gruplar yüklenirken bir hata oluştu.');
    }
  }

  @override
  Future<SharedGroupDetailData> getGroupDetail(String groupId) async {
    try {
      final groupRow = await _client
          .from('groups')
          .select()
          .eq('id', groupId)
          .single();
      final group = SharedGroup.fromMap(groupRow);

      final memberRows = await _client
          .from('group_members')
          .select()
          .eq('group_id', groupId)
          .order('joined_at', ascending: true);
      final members = memberRows.map(SharedGroupMember.fromMap).toList();

      final expenseRows = await _client
          .from('expenses')
          .select()
          .eq('group_id', groupId)
          .order('date', ascending: false)
          .order('created_at', ascending: false);
      final expenses = expenseRows.map(SharedExpense.fromMap).toList();

      final expenseIds = expenses.map((e) => e.id).toList();
      final splits = <SharedExpenseSplit>[];
      if (expenseIds.isNotEmpty) {
        final splitRows = await _client
            .from('expense_splits')
            .select()
            .inFilter('expense_id', expenseIds);
        splits.addAll(splitRows.map(SharedExpenseSplit.fromMap));
      }

      final requestRows = await _client
          .from('settlement_requests')
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: false);
      final requests = requestRows
          .map((row) => SettlementRequest.fromMap(row).toInfo())
          .toList();

      final userIds = members
          .map((m) => m.userId)
          .whereType<String>()
          .toSet()
          .toList();
      final profiles = <String, UserProfile>{};
      if (userIds.isNotEmpty) {
        final profileRows = await _client
            .from('profiles')
            .select()
            .inFilter('id', userIds);
        for (final row in profileRows) {
          final profile = UserProfile.fromMap(row);
          profiles[profile.id] = profile;
        }
      }

      return SharedGroupDetailData(
        group: group,
        members: members,
        expenses: expenses,
        splits: splits,
        settlementRequests: requests,
        memberProfiles: profiles,
      );
    } catch (_) {
      throw const OrtakException('Grup detayları alınamadı.');
    }
  }

  @override
  Future<SharedGroup> createGroup({
    required String name,
    required List<GroupMemberDraft> initialMembers,
  }) async {
    final uid = currentUserId;
    if (uid == null) throw const OrtakException('Oturum açık değil.');

    try {
      final me = await getMyProfile();
      final myName = me == null || me.fullName.isEmpty ? 'Ben' : me.fullName;

      final groupRow = await _client
          .from('groups')
          .insert({'name': name.trim(), 'created_by': uid})
          .select()
          .single();
      final group = SharedGroup.fromMap(groupRow);

      // Kurucuyu her zaman üye olarak ekle.
      await _client.from('group_members').insert({
        'group_id': group.id,
        'user_id': uid,
        'display_name': myName,
        'is_guest': false,
      });

      final addedUserIds = <String>{uid};
      for (final draft in initialMembers) {
        if (draft.userId != null && addedUserIds.contains(draft.userId)) {
          continue;
        }
        await _client.from('group_members').insert({
          'group_id': group.id,
          'user_id': draft.userId,
          'display_name': draft.displayName.trim(),
          'is_guest': draft.isGuest || draft.userId == null,
        });
        if (draft.userId != null) {
          addedUserIds.add(draft.userId!);
        }
      }

      await _logActivity(
        groupId: group.id,
        actorName: myName,
        actionType: 'group_created',
        description: '$myName "${group.name}" grubunu oluşturdu.',
      );

      return group;
    } on OrtakException {
      rethrow;
    } catch (_) {
      throw const OrtakException('Grup oluşturulurken bir hata oluştu.');
    }
  }

  @override
  Future<SharedGroup> joinGroupByInviteCode(String inviteCode) async {
    try {
      final result = await _client.rpc(
        'join_group_by_invite_code',
        params: {'p_invite_code': inviteCode.trim().toUpperCase()},
      );
      return SharedGroup.fromMap(Map<String, dynamic>.from(result as Map));
    } on PostgrestException catch (e) {
      throw OrtakException(
        e.message.isNotEmpty
            ? e.message
            : 'Davet kodu geçersiz veya grup bulunamadı.',
      );
    } catch (_) {
      throw const OrtakException('Gruba katılınırken bir hata oluştu.');
    }
  }

  @override
  Future<void> setGroupArchived({
    required String groupId,
    required bool isArchived,
  }) async {
    try {
      final actor = await _currentDisplayName();
      await _client
          .from('groups')
          .update({'is_archived': isArchived})
          .eq('id', groupId);
      await _logActivity(
        groupId: groupId,
        actorName: actor,
        actionType: isArchived ? 'group_archived' : 'group_unarchived',
        description: isArchived
            ? '$actor grubu arşivledi.'
            : '$actor grubu arşivden çıkardı.',
      );
    } catch (_) {
      throw const OrtakException('Grup durumu güncellenemedi.');
    }
  }

  @override
  Future<void> addGroupMember({
    required String groupId,
    required GroupMemberDraft draft,
  }) async {
    try {
      final actor = await _currentDisplayName();
      await _client.from('group_members').insert({
        'group_id': groupId,
        'user_id': draft.userId,
        'display_name': draft.displayName.trim(),
        'is_guest': draft.isGuest || draft.userId == null,
      });
      await _logActivity(
        groupId: groupId,
        actorName: actor,
        actionType: 'member_joined',
        description:
            '$actor, ${draft.displayName.trim()} üyesini gruba ekledi.',
      );
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw const OrtakException('Bu kullanıcı zaten bu grupta.');
      }
      throw const OrtakException('Üye eklenirken bir hata oluştu.');
    } catch (_) {
      throw const OrtakException('Üye eklenirken bir hata oluştu.');
    }
  }

  @override
  Future<void> removeGroupMember({
    required String groupId,
    required String memberId,
  }) async {
    try {
      await _client
          .from('group_members')
          .delete()
          .eq('id', memberId)
          .eq('group_id', groupId);
    } catch (_) {
      throw const OrtakException('Üye silinirken bir hata oluştu.');
    }
  }

  @override
  Future<String?> uploadReceiptImage({
    required String groupId,
    required String localFilePath,
  }) async {
    final file = File(localFilePath);
    if (!file.existsSync()) return null;

    try {
      final ext = p.extension(localFilePath).toLowerCase();
      final safeExt = (ext == '.png' || ext == '.webp') ? ext : '.jpg';
      final objectPath =
          '$groupId/${DateTime.now().millisecondsSinceEpoch}$safeExt';
      await _client.storage.from(_receiptsBucket).upload(objectPath, file);
      return objectPath;
    } catch (_) {
      throw const OrtakException(
        'Fiş görseli yüklenemedi. Harcamayı görselsiz kaydetmeyi deneyebilirsiniz.',
      );
    }
  }

  @override
  Future<String?> resolveReceiptUrl(String? storedPathOrUrl) async {
    if (storedPathOrUrl == null || storedPathOrUrl.trim().isEmpty) return null;
    if (storedPathOrUrl.startsWith('http://') ||
        storedPathOrUrl.startsWith('https://')) {
      return storedPathOrUrl;
    }
    if (File(storedPathOrUrl).existsSync()) {
      return storedPathOrUrl;
    }
    try {
      return await _client.storage
          .from(_receiptsBucket)
          .createSignedUrl(storedPathOrUrl, 3600);
    } catch (_) {
      return null;
    }
  }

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
    try {
      final uid = currentUserId;
      final actor = await _currentDisplayName();

      final expenseRow = await _client
          .from('expenses')
          .insert({
            'group_id': groupId,
            'payer_member_id': payerMemberId,
            'title': title.trim(),
            'total_amount': totalAmount,
            'category': category,
            'split_type': splitType.value,
            'date': date.toIso8601String(),
            'receipt_image_url': receiptImageUrl,
            'is_settlement': false,
            'created_by': uid,
          })
          .select()
          .single();

      final expenseId = expenseRow['id'] as String;
      final splitRows = splits
          .map(
            (s) => {
              'expense_id': expenseId,
              'member_id': s.memberId,
              'share_amount': s.shareAmount,
              'share_percent': s.sharePercent,
            },
          )
          .toList();
      await _client.from('expense_splits').insert(splitRows);

      await _logActivity(
        groupId: groupId,
        actorName: actor,
        actionType: 'expense_added',
        description: '$actor "${title.trim()}" harcamasını ekledi.',
        amount: totalAmount,
      );
    } catch (_) {
      throw const OrtakException('Harcama kaydedilirken bir hata oluştu.');
    }
  }

  @override
  Future<void> deleteExpense({
    required String groupId,
    required String expenseId,
  }) async {
    try {
      final actor = await _currentDisplayName();
      await _client
          .from('expenses')
          .delete()
          .eq('id', expenseId)
          .eq('group_id', groupId);
      await _logActivity(
        groupId: groupId,
        actorName: actor,
        actionType: 'expense_deleted',
        description: '$actor bir harcamayı sildi.',
      );
    } catch (_) {
      throw const OrtakException('Harcama silinirken bir hata oluştu.');
    }
  }

  @override
  Future<void> createSettlementRequest({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required double amount,
  }) async {
    try {
      final actor = await _currentDisplayName();
      await _client.from('settlement_requests').insert({
        'group_id': groupId,
        'from_member_id': fromMemberId,
        'to_member_id': toMemberId,
        'amount': amount,
        'status': 'pending',
      });
      await _logActivity(
        groupId: groupId,
        actorName: actor,
        actionType: 'settlement_requested',
        description: '$actor ödeme yaptığını bildirdi (onay bekliyor).',
        amount: amount,
      );
    } catch (_) {
      throw const OrtakException('Ödeme talebi gönderilemedi.');
    }
  }

  @override
  Future<void> approveSettlementRequest(String requestId) async {
    try {
      final actor = await _currentDisplayName();
      final reqRow = await _client
          .from('settlement_requests')
          .select()
          .eq('id', requestId)
          .single();
      final request = SettlementRequest.fromMap(reqRow);
      if (request.status != SettlementRequestStatus.pending) return;

      final expenseRow = await _client
          .from('expenses')
          .insert({
            'group_id': request.groupId,
            'payer_member_id': request.fromMemberId,
            'title': 'Borç Ödemesi',
            'total_amount': request.amount,
            'category': ExpenseCategories.settlement,
            'split_type': SplitType.custom.value,
            'date': DateTime.now().toIso8601String(),
            'is_settlement': true,
            'created_by': currentUserId,
          })
          .select()
          .single();

      await _client.from('expense_splits').insert({
        'expense_id': expenseRow['id'] as String,
        'member_id': request.toMemberId,
        'share_amount': request.amount,
      });

      await _client
          .from('settlement_requests')
          .update({
            'status': 'approved',
            'resolved_at': DateTime.now().toIso8601String(),
          })
          .eq('id', requestId);

      await _logActivity(
        groupId: request.groupId,
        actorName: actor,
        actionType: 'settlement_approved',
        description: '$actor ödeme talebini onayladı.',
        amount: request.amount,
      );
    } catch (_) {
      throw const OrtakException('Ödeme talebi onaylanamadı.');
    }
  }

  @override
  Future<void> rejectSettlementRequest(String requestId) async {
    try {
      final actor = await _currentDisplayName();
      final reqRow = await _client
          .from('settlement_requests')
          .update({
            'status': 'rejected',
            'resolved_at': DateTime.now().toIso8601String(),
          })
          .eq('id', requestId)
          .select()
          .single();
      final request = SettlementRequest.fromMap(reqRow);
      await _logActivity(
        groupId: request.groupId,
        actorName: actor,
        actionType: 'settlement_rejected',
        description: '$actor ödeme talebini reddetti.',
        amount: request.amount,
      );
    } catch (_) {
      throw const OrtakException('Ödeme talebi reddedilemedi.');
    }
  }

  @override
  Future<List<ActivityLog>> getAllActivityLogs() async {
    try {
      final rows = await _client
          .from('activity_logs')
          .select()
          .order('created_at', ascending: false)
          .limit(100);
      return rows.map(ActivityLog.fromMap).toList();
    } catch (_) {
      throw const OrtakException('Aktivite akışı yüklenemedi.');
    }
  }

  @override
  Stream<void> watchGroupChanges(String groupId) {
    final controller = StreamController<void>.broadcast();
    final channel = _client.channel(
      'ortak-group-$groupId-${DateTime.now().microsecondsSinceEpoch}',
    );

    void notify(PostgresChangePayload _) {
      if (!controller.isClosed) {
        controller.add(null);
      }
    }

    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'expenses',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: notify,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'group_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: notify,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'settlement_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: notify,
        )
        .subscribe();

    controller.onCancel = () {
      _client.removeChannel(channel);
    };

    return controller.stream;
  }

  Future<String> _currentDisplayName() async {
    final profile = await getMyProfile();
    if (profile == null || profile.fullName.isEmpty) return 'Üye';
    return profile.fullName;
  }

  Future<void> _logActivity({
    required String groupId,
    required String actorName,
    required String actionType,
    required String description,
    double? amount,
  }) async {
    try {
      await _client.from('activity_logs').insert({
        'group_id': groupId,
        'actor_name': actorName,
        'action_type': actionType,
        'description': description,
        'amount': amount,
      });
    } catch (_) {
      // Aktivite logu başarısız olursa ana işlemi bozma.
    }
  }

  String _mapAuthError(AuthException exception) {
    final msg = exception.message.toLowerCase();
    if (msg.contains('invalid login credentials')) {
      return 'E-posta veya şifre hatalı.';
    }
    if (msg.contains('user already registered')) {
      return 'Bu e-posta adresi zaten kayıtlı.';
    }
    if (msg.contains('password')) {
      return 'Şifre en az 6 karakter olmalıdır.';
    }
    if (msg.contains('email not confirmed')) {
      return 'Lütfen önce e-posta adresinizi doğrulayın.';
    }
    return exception.message;
  }
}
