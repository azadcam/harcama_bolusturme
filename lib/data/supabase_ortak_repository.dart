import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/activity_log.dart';
import '../models/expense_history.dart';
import '../models/friendship.dart';
import '../models/guest_claim_request.dart';
import '../models/payment_method.dart';
import '../models/recurring_expense.dart';
import '../models/settlement_request.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';
import '../services/debt_simplifier.dart';
import '../services/iban_helper.dart';
import '../services/ortak_error_mapper.dart';
import 'ortak_repository.dart';

typedef RpcInvoker = Future<dynamic> Function(
  String fn, {
  Map<String, dynamic>? params,
});

typedef StorageRemover = Future<void> Function(
  String bucket,
  List<String> paths,
);

typedef ResetPasswordInvoker = Future<void> Function(
  String email, {
  required String redirectTo,
});

typedef UpdatePasswordInvoker = Future<void> Function(String newPassword);

class SupabaseOrtakRepository implements OrtakRepository {
  SupabaseOrtakRepository(SupabaseClient client)
    : _client = client,
      _rpcInvoker = null,
      _storageRemover = null,
      _resetPasswordInvoker = null,
      _updatePasswordInvoker = null,
      _authEventsStream = null,
      _overrideUserId = null;

  @visibleForTesting
  SupabaseOrtakRepository.withRpcInvoker({
    required this._rpcInvoker,
    this._storageRemover,
    this._resetPasswordInvoker,
    this._updatePasswordInvoker,
    this._authEventsStream,
    String? currentUserId,
  }) : _client = null,
       _overrideUserId = currentUserId;

  final SupabaseClient? _client;
  final RpcInvoker? _rpcInvoker;
  final StorageRemover? _storageRemover;
  final ResetPasswordInvoker? _resetPasswordInvoker;
  final UpdatePasswordInvoker? _updatePasswordInvoker;
  final Stream<OrtakAuthStateChange>? _authEventsStream;
  final String? _overrideUserId;

  SupabaseClient get _requireClient {
    final client = _client;
    if (client == null) {
      throw StateError('SupabaseClient bu test örneğinde tanımlı değil.');
    }
    return client;
  }

  Future<dynamic> _rpc(String fn, {Map<String, dynamic>? params}) {
    final invoker = _rpcInvoker;
    if (invoker != null) {
      return invoker(fn, params: params);
    }
    return _requireClient.rpc(fn, params: params);
  }

  static const String _receiptsBucket = 'receipts';
  static const String _paymentReceiptsBucket = 'payment_receipts';

  @override
  String? get currentUserId => _overrideUserId ?? _client?.auth.currentUser?.id;

  @override
  bool get isSignedIn => currentUserId != null;

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  Stream<String?> authStateChanges() {
    return _requireClient.auth.onAuthStateChange.map(
      (event) => event.session?.user.id,
    );
  }

  @override
  Stream<OrtakAuthStateChange> authEvents() {
    final testStream = _authEventsStream;
    if (testStream != null) return testStream;
    return _requireClient.auth.onAuthStateChange.map((authState) {
      final mappedEvent = switch (authState.event) {
        AuthChangeEvent.passwordRecovery => OrtakAuthEvent.passwordRecovery,
        AuthChangeEvent.signedOut => OrtakAuthEvent.signedOut,
        AuthChangeEvent.tokenRefreshed => OrtakAuthEvent.tokenRefreshed,
        AuthChangeEvent.userUpdated => OrtakAuthEvent.userUpdated,
        _ => OrtakAuthEvent.signedIn,
      };
      return OrtakAuthStateChange(
        event: mappedEvent,
        userId: authState.session?.user.id,
      );
    });
  }

  @override
  Future<void> resetPasswordForEmail(
    String email, {
    String redirectTo = OrtakRepository.passwordResetRedirectTo,
  }) async {
    final trimmed = email.trim();
    if (!_emailRegex.hasMatch(trimmed)) {
      throw const OrtakException(
        'Geçerli bir e-posta adresi girin.',
        type: OrtakErrorType.validation,
      );
    }
    try {
      final invoker = _resetPasswordInvoker;
      if (invoker != null) {
        await invoker(trimmed, redirectTo: redirectTo);
        return;
      }
      await _requireClient.auth.resetPasswordForEmail(
        trimmed,
        redirectTo: redirectTo,
      );
    } on OrtakException {
      rethrow;
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'resetPasswordForEmail',
        fallbackMessage:
            'Şifre sıfırlama bağlantısı gönderilemedi. Lütfen tekrar deneyin.',
      );
    }
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    if (newPassword.length < 6) {
      throw const OrtakException(
        'Şifre en az 6 karakter olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }
    try {
      final invoker = _updatePasswordInvoker;
      if (invoker != null) {
        await invoker(newPassword);
        return;
      }
      await _requireClient.auth.updateUser(
        UserAttributes(password: newPassword),
      );
    } on OrtakException {
      rethrow;
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'updatePassword',
        fallbackMessage: 'Şifre güncellenemedi. Lütfen tekrar deneyin.',
      );
    }
  }

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _requireClient.auth.signInWithPassword(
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
    } on OrtakException {
      rethrow;
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'signIn',
        fallbackMessage: 'Bağlantı kurulamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.',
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
      final response = await _requireClient.auth.signUp(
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
    } on OrtakException {
      rethrow;
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'signUp',
        fallbackMessage:
            'Kayıt sırasında bir hata oluştu. Lütfen tekrar deneyin.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _requireClient.auth.signOut();
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'signOut',
        fallbackMessage: 'Çıkış yapılırken bir hata oluştu.',
      );
    }
  }

  @override
  Future<UserProfile?> getMyProfile() async {
    final uid = currentUserId;
    if (uid == null) return null;
    try {
      final row = await _requireClient
          .from('profiles')
          .select()
          .eq('id', uid)
          .maybeSingle();
      if (row == null) return null;
      return UserProfile.fromMap(row);
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'getMyProfile',
        fallbackMessage: 'Profil bilgileri alınamadı.',
      );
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
        'Geçersiz IBAN. TR ile başlayan ve mod-97 kontrolünü geçen 26 haneli bir IBAN girin.',
      );
    }

    try {
      final updated = await _requireClient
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
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'updateMyProfile',
        fallbackMessage: 'Profil güncellenirken bir hata oluştu.',
      );
    }
  }

  @override
  Future<PublicUserLookup?> searchUserByCode(String userCode) async {
    try {
      final result = await _rpc(
        'search_user_by_code',
        params: {'p_code': userCode.trim().toUpperCase()},
      );
      if (result is List && result.isNotEmpty) {
        return PublicUserLookup.fromMap(
          Map<String, dynamic>.from(result.first as Map),
        );
      }
      return null;
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'searchUserByCode',
        fallbackMessage: 'Kullanıcı aranırken bir hata oluştu.',
      );
    }
  }

  @override
  Future<List<Friendship>> getFriends() async {
    try {
      final result = await _rpc('get_my_friends');
      if (result is! List) return const [];
      return result
          .map(
            (row) => Friendship.fromMap(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'getFriends',
        fallbackMessage: 'Arkadaş listesi yüklenemedi.',
      );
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
      await _requireClient.from('friendships').insert({
        'user_id': uid,
        'friend_id': friendUserId,
      });
    } on PostgrestException catch (e, stackTrace) {
      if (e.code == '23505') {
        throw const OrtakException(
          'Bu kullanıcı zaten arkadaş listenizde.',
          type: OrtakErrorType.validation,
        );
      }
      throw OrtakErrorMapper.map(
        e,
        stackTrace,
        context: 'addFriendByUserId',
        fallbackMessage: 'Arkadaş eklenirken bir hata oluştu.',
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'addFriendByUserId',
        fallbackMessage: 'Arkadaş eklenirken bir hata oluştu.',
      );
    }
  }

  @override
  Future<void> removeFriend(String friendshipId) async {
    try {
      await _requireClient.from('friendships').delete().eq('id', friendshipId);
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'removeFriend',
        fallbackMessage: 'Arkadaş silinirken bir hata oluştu.',
      );
    }
  }

  @override
  Future<List<SharedGroupDetailData>> getGroupsWithDetails({
    bool includeArchived = true,
  }) async {
    try {
      var query = _requireClient.from('groups').select();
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
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'getGroupsWithDetails',
        fallbackMessage: 'Gruplar yüklenirken bir hata oluştu.',
      );
    }
  }

  @override
  Future<SharedGroupDetailData> getGroupDetail(String groupId) async {
    try {
      final groupRow = await _requireClient
          .from('groups')
          .select()
          .eq('id', groupId)
          .single();
      final group = SharedGroup.fromMap(groupRow);

      final memberRows = await _requireClient
          .from('group_members')
          .select()
          .eq('group_id', groupId)
          .order('joined_at', ascending: true);
      final members = memberRows.map(SharedGroupMember.fromMap).toList();

      final expenseRows = await _requireClient
          .from('expenses')
          .select()
          .eq('group_id', groupId)
          .isFilter('deleted_at', null)
          .order('date', ascending: false)
          .order('created_at', ascending: false);
      final expenses = expenseRows.map(SharedExpense.fromMap).toList();

      final expenseIds = expenses.map((e) => e.id).toList();
      final splits = <SharedExpenseSplit>[];
      if (expenseIds.isNotEmpty) {
        final splitRows = await _requireClient
            .from('expense_splits')
            .select()
            .inFilter('expense_id', expenseIds);
        splits.addAll(splitRows.map(SharedExpenseSplit.fromMap));
      }

      final requestRows = await _requireClient
          .from('settlement_requests')
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: false);
      final requests = requestRows
          .map((row) => SettlementRequest.fromMap(row).toInfo())
          .toList();

      final historyRows = await _requireClient
          .from('expense_history')
          .select()
          .eq('group_id', groupId)
          .order('changed_at', ascending: false);
      final history = historyRows.map(ExpenseHistoryEntry.fromMap).toList();

      final claimRows = await _requireClient
          .from('guest_claim_requests')
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: false);
      final claims = claimRows.map(GuestClaimRequest.fromMap).toList();

      final recurringRows = await _requireClient
          .from('recurring_expenses')
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: false);
      final recurring = recurringRows.map(RecurringExpense.fromMap).toList();

      final userIds = <String>{
        ...members.map((m) => m.userId).whereType<String>(),
        ...claims.map((c) => c.requesterUserId),
      }.toList();
      final profiles = <String, UserProfile>{};
      if (userIds.isNotEmpty) {
        final profileRows = await _requireClient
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
        expenseHistory: history,
        guestClaimRequests: claims,
        recurringExpenses: recurring,
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'getGroupDetail',
        fallbackMessage: 'Grup detayları alınamadı.',
      );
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

      final groupRow = await _requireClient
          .from('groups')
          .insert({'name': name.trim(), 'created_by': uid})
          .select()
          .single();
      final group = SharedGroup.fromMap(groupRow);

      // Kurucuyu her zaman üye olarak ekle.
      await _requireClient.from('group_members').insert({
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
        await _requireClient.from('group_members').insert({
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
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'createGroup',
        fallbackMessage: 'Grup oluşturulurken bir hata oluştu.',
      );
    }
  }

  @override
  Future<SharedGroup> joinGroupByInviteCode(String inviteCode) async {
    try {
      final result = await _rpc(
        'join_group_by_invite_code',
        params: {'p_invite_code': inviteCode.trim().toUpperCase()},
      );
      return SharedGroup.fromMap(Map<String, dynamic>.from(result as Map));
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'joinGroupByInviteCode',
        fallbackMessage: 'Davet kodu geçersiz veya grup bulunamadı.',
      );
    }
  }

  @override
  Future<String> regenerateInviteCode(String groupId) async {
    try {
      final result = await _rpc(
        'regenerate_invite_code',
        params: {'target_group_id': groupId},
      );
      if (result is String && result.trim().isNotEmpty) {
        return result.trim();
      }
      throw const OrtakException('Yeni davet kodu alınamadı.');
    } on OrtakException {
      rethrow;
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'regenerateInviteCode',
        fallbackMessage: 'Davet kodu yenilenemedi.',
      );
    }
  }

  @override
  Future<void> transferGroupOwnership({
    required String groupId,
    required String newOwnerUserId,
  }) async {
    try {
      await _rpc(
        'transfer_group_ownership',
        params: {
          'target_group_id': groupId,
          'new_owner_user_id': newOwnerUserId,
        },
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'transferGroupOwnership',
        fallbackMessage: 'Grup kuruculuğu devredilemedi.',
      );
    }
  }

  @override
  Future<void> setGroupArchived({
    required String groupId,
    required bool isArchived,
  }) async {
    try {
      if (isArchived) {
        await _rpc('archive_group', params: {'target_group_id': groupId});
        return;
      }
      final actor = await _currentDisplayName();
      await _requireClient
          .from('groups')
          .update({'is_archived': false})
          .eq('id', groupId);
      await _logActivity(
        groupId: groupId,
        actorName: actor,
        actionType: 'group_unarchived',
        description: '$actor grubu arşivden çıkardı.',
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'setGroupArchived',
        fallbackMessage: 'Grup durumu güncellenemedi.',
      );
    }
  }

  @override
  Future<void> addGroupMember({
    required String groupId,
    required GroupMemberDraft draft,
  }) async {
    try {
      final actor = await _currentDisplayName();
      await _requireClient.from('group_members').insert({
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
    } on PostgrestException catch (e, stackTrace) {
      if (e.code == '23505') {
        throw const OrtakException(
          'Bu kullanıcı zaten bu grupta.',
          type: OrtakErrorType.validation,
        );
      }
      throw OrtakErrorMapper.map(
        e,
        stackTrace,
        context: 'addGroupMember',
        fallbackMessage: 'Üye eklenirken bir hata oluştu.',
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'addGroupMember',
        fallbackMessage: 'Üye eklenirken bir hata oluştu.',
      );
    }
  }

  @override
  Future<void> removeGroupMember({
    required String groupId,
    required String memberId,
  }) async {
    try {
      await _rpc(
        'leave_or_remove_group_member',
        params: {'p_group_id': groupId, 'p_member_id': memberId},
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'removeGroupMember',
        fallbackMessage: 'Üye gruptan çıkarılamadı.',
      );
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
      await _requireClient.storage
          .from(_receiptsBucket)
          .upload(objectPath, file);
      return objectPath;
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'uploadReceiptImage',
        fallbackMessage: 'Fiş görseli yüklenemedi. Harcamayı görselsiz kaydetmeyi deneyebilirsiniz.',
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
      return await _requireClient.storage
          .from(_receiptsBucket)
          .createSignedUrl(storedPathOrUrl, 3600);
    } catch (error, stackTrace) {
      OrtakErrorMapper.logError(
        error,
        stackTrace,
        context: 'resolveReceiptUrl',
      );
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

    var sumKurus = 0;
    final splitPayload = <Map<String, dynamic>>[];
    for (final s in splits) {
      final shareKurus = DebtSimplifier.toKurus(s.shareAmount);
      if (shareKurus < 0) {
        throw const OrtakException('Pay tutarları negatif olamaz.');
      }
      sumKurus += shareKurus;
      splitPayload.add({
        'member_id': s.memberId,
        'share_amount': DebtSimplifier.fromKurus(shareKurus),
        'share_percent': s.sharePercent,
      });
    }
    if (sumKurus != totalKurus) {
      throw OrtakException(
        'Payların toplamı harcama tutarına tam eşit olmalıdır '
        '(fark: ${totalKurus - sumKurus} kuruş).',
      );
    }

    try {
      await _rpc(
        'create_expense_with_splits',
        params: {
          'p_group_id': groupId,
          'p_payer_member_id': payerMemberId,
          'p_title': trimmedTitle,
          'p_total_amount': DebtSimplifier.fromKurus(totalKurus),
          'p_category': category,
          'p_split_type': splitType.value,
          'p_date': date.toIso8601String(),
          'p_receipt_image_url': receiptImageUrl,
          'p_splits': splitPayload,
        },
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'addExpenseWithSplits',
        fallbackMessage: 'Harcama kaydedilirken bir hata oluştu.',
      );
    }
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

    var sumKurus = 0;
    final splitPayload = <Map<String, dynamic>>[];
    for (final s in splits) {
      final shareKurus = DebtSimplifier.toKurus(s.shareAmount);
      if (shareKurus < 0) {
        throw const OrtakException(
          'Pay tutarları negatif olamaz.',
          type: OrtakErrorType.validation,
        );
      }
      sumKurus += shareKurus;
      splitPayload.add({
        'member_id': s.memberId,
        'share_amount': DebtSimplifier.fromKurus(shareKurus),
        'share_percent': s.sharePercent,
      });
    }
    if (sumKurus != totalKurus) {
      throw OrtakException(
        'Payların toplamı harcama tutarına tam eşit olmalıdır '
        '(fark: ${totalKurus - sumKurus} kuruş).',
        type: OrtakErrorType.validation,
      );
    }

    try {
      await _rpc(
        'update_expense_with_splits',
        params: {
          'p_expense_id': expenseId,
          'p_payer_member_id': payerMemberId,
          'p_title': trimmedTitle,
          'p_total_amount': DebtSimplifier.fromKurus(totalKurus),
          'p_category': category,
          'p_split_type': splitType.value,
          'p_date': date.toIso8601String(),
          'p_receipt_image_url': receiptImageUrl,
          'p_splits': splitPayload,
        },
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'updateExpenseWithSplits',
        fallbackMessage: 'Harcama güncellenirken bir hata oluştu.',
      );
    }
  }

  Future<void> _removeReceiptFromStorage(String? receiptPath) async {
    final trimmed = receiptPath?.trim();
    if (trimmed == null || trimmed.isEmpty) return;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return;
    }

    try {
      final remover = _storageRemover;
      if (remover != null) {
        await remover(_receiptsBucket, [trimmed]);
      } else {
        await _requireClient.storage.from(_receiptsBucket).remove([trimmed]);
      }
    } catch (error, stackTrace) {
      OrtakErrorMapper.logError(
        error,
        stackTrace,
        context: 'removeReceiptFromStorage',
      );
    }
  }

  @override
  Future<void> deleteExpense({
    required String groupId,
    required String expenseId,
  }) async {
    dynamic result;
    try {
      result = await _rpc(
        'cancel_expense',
        params: {'p_expense_id': expenseId},
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'deleteExpense',
        fallbackMessage: 'Harcama iptal edilirken bir hata oluştu.',
      );
    }

    if (result is String && result.trim().isNotEmpty) {
      await _removeReceiptFromStorage(result);
    }
  }

  @override
  Future<void> restoreExpense({
    required String groupId,
    required String expenseId,
  }) async {
    try {
      await _rpc('restore_expense', params: {'p_expense_id': expenseId});
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'restoreExpense',
        fallbackMessage: 'Harcama geri alınırken bir hata oluştu.',
      );
    }
  }

  @override
  Future<String?> uploadPaymentReceiptImage({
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
      await _requireClient.storage
          .from(_paymentReceiptsBucket)
          .upload(objectPath, file);
      return objectPath;
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'uploadPaymentReceiptImage',
        fallbackMessage: 'Dekont görseli yüklenemedi. Ödeme bildirimini dekontsuz göndermeyi deneyebilirsiniz.',
      );
    }
  }

  @override
  Future<String?> resolvePaymentReceiptUrl(String? storedPathOrUrl) async {
    if (storedPathOrUrl == null || storedPathOrUrl.trim().isEmpty) return null;
    if (storedPathOrUrl.startsWith('http://') ||
        storedPathOrUrl.startsWith('https://')) {
      return storedPathOrUrl;
    }
    if (File(storedPathOrUrl).existsSync()) {
      return storedPathOrUrl;
    }
    try {
      return await _requireClient.storage
          .from(_paymentReceiptsBucket)
          .createSignedUrl(storedPathOrUrl, 3600);
    } catch (error, stackTrace) {
      OrtakErrorMapper.logError(
        error,
        stackTrace,
        context: 'resolvePaymentReceiptUrl',
      );
      return null;
    }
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
    final amountKurus = DebtSimplifier.toKurus(amount);
    if (amountKurus <= 0) {
      throw const OrtakException(
        'Ödeme tutarı sıfırdan büyük olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }
    final normalizedNote = paymentNote == null || paymentNote.trim().isEmpty
        ? null
        : paymentNote.trim();
    final normalizedReceiptPath =
        paymentReceiptPath == null || paymentReceiptPath.trim().isEmpty
        ? null
        : paymentReceiptPath.trim();
    try {
      await _rpc(
        'create_settlement_request',
        params: {
          'p_group_id': groupId,
          'p_from_member_id': fromMemberId,
          'p_to_member_id': toMemberId,
          'p_amount': DebtSimplifier.fromKurus(amountKurus),
          'p_payment_method': paymentMethod.value,
          'p_payment_note': normalizedNote,
          'p_payment_receipt_path': normalizedReceiptPath,
        },
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'createSettlementRequest',
        fallbackMessage: 'Ödeme talebi gönderilemedi.',
      );
    }
  }

  @override
  Future<void> approveSettlementRequest(String requestId) async {
    try {
      await _rpc(
        'approve_settlement_request',
        params: {'p_request_id': requestId},
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'approveSettlementRequest',
        fallbackMessage: 'Ödeme talebi onaylanamadı.',
      );
    }
  }

  @override
  Future<void> rejectSettlementRequest(String requestId) async {
    try {
      await _rpc(
        'reject_settlement_request',
        params: {'p_request_id': requestId},
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'rejectSettlementRequest',
        fallbackMessage: 'Ödeme talebi reddedilemedi.',
      );
    }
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
    final amountKurus = DebtSimplifier.toKurus(amount);
    if (amountKurus <= 0) {
      throw const OrtakException(
        'Ödeme tutarı sıfırdan büyük olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }
    final normalizedNote = paymentNote == null || paymentNote.trim().isEmpty
        ? null
        : paymentNote.trim();
    final normalizedReceiptPath =
        paymentReceiptPath == null || paymentReceiptPath.trim().isEmpty
        ? null
        : paymentReceiptPath.trim();
    try {
      final result = await _rpc(
        'record_guest_settlement',
        params: {
          'p_group_id': groupId,
          'p_from_member_id': fromMemberId,
          'p_to_member_id': toMemberId,
          'p_amount': DebtSimplifier.fromKurus(amountKurus),
          'p_payment_method': paymentMethod.value,
          'p_payment_note': normalizedNote,
          'p_payment_receipt_path': normalizedReceiptPath,
        },
      );
      return result?.toString() ?? '';
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'recordGuestSettlement',
        fallbackMessage: 'Misafir ödemesi kaydedilemedi.',
      );
    }
  }

  @override
  Future<void> cancelSettlement({
    required String groupId,
    required String expenseId,
  }) async {
    try {
      await _rpc(
        'cancel_recorded_settlement',
        params: {'p_expense_id': expenseId},
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'cancelSettlement',
        fallbackMessage: 'Ödeme kaydı iptal edilemedi.',
      );
    }
  }

  @override
  Future<void> requestGuestClaim({
    required String groupId,
    required String guestMemberId,
  }) async {
    try {
      await _rpc(
        'request_guest_claim',
        params: {
          'target_group_id': groupId,
          'target_guest_member_id': guestMemberId,
        },
      );
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'requestGuestClaim',
        fallbackMessage: 'Misafir eşleşme talebi gönderilemedi.',
      );
    }
  }

  @override
  Future<void> approveGuestClaim(String claimId) async {
    try {
      await _rpc('approve_guest_claim', params: {'claim_id': claimId});
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'approveGuestClaim',
        fallbackMessage: 'Misafir eşleşme talebi onaylanamadı.',
      );
    }
  }

  @override
  Future<void> rejectGuestClaim(String claimId) async {
    try {
      await _rpc('reject_guest_claim', params: {'claim_id': claimId});
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'rejectGuestClaim',
        fallbackMessage: 'Misafir eşleşme talebi reddedilemedi.',
      );
    }
  }

  String _formatDateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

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
    final uid = currentUserId;
    if (uid == null) throw const OrtakException('Oturum açmanız gerekiyor.');
    final totalKurus = DebtSimplifier.toKurus(totalAmount);
    if (totalKurus <= 0) {
      throw const OrtakException(
        'Tutar sıfırdan büyük olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }
    try {
      await _requireClient.from('recurring_expenses').insert({
        'group_id': groupId,
        'payer_member_id': payerMemberId,
        'title': title.trim(),
        'total_amount': DebtSimplifier.fromKurus(totalKurus),
        'category': category,
        'frequency': frequency.value,
        'day_of_period': dayOfPeriod,
        'split_type': splitType.value,
        'split_config': splitConfig.map((c) => c.toMap()).toList(),
        'start_date': _formatDateOnly(startDate),
        'is_active': true,
        'created_by': uid,
      });
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'createRecurringExpense',
        fallbackMessage: 'Tekrarlayan gider şablonu oluşturulamadı.',
      );
    }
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
    final totalKurus = DebtSimplifier.toKurus(totalAmount);
    if (totalKurus <= 0) {
      throw const OrtakException(
        'Tutar sıfırdan büyük olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }
    try {
      await _requireClient
          .from('recurring_expenses')
          .update({
            'payer_member_id': payerMemberId,
            'title': title.trim(),
            'total_amount': DebtSimplifier.fromKurus(totalKurus),
            'category': category,
            'frequency': frequency.value,
            'day_of_period': dayOfPeriod,
            'split_type': splitType.value,
            'split_config': splitConfig.map((c) => c.toMap()).toList(),
            'start_date': _formatDateOnly(startDate),
          })
          .eq('id', recurringId)
          .eq('group_id', groupId);
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'updateRecurringExpense',
        fallbackMessage: 'Tekrarlayan gider şablonu güncellenemedi.',
      );
    }
  }

  @override
  Future<void> setRecurringExpenseActive({
    required String groupId,
    required String recurringId,
    required bool isActive,
  }) async {
    try {
      await _requireClient
          .from('recurring_expenses')
          .update({'is_active': isActive})
          .eq('id', recurringId)
          .eq('group_id', groupId);
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'setRecurringExpenseActive',
        fallbackMessage: 'Tekrarlayan gider durumu güncellenemedi.',
      );
    }
  }

  @override
  Future<int> generateDueRecurringExpenses(
    String groupId, {
    DateTime? asOfDate,
  }) async {
    try {
      final result = await _rpc(
        'generate_due_recurring_expenses',
        params: {'target_group_id': groupId},
      );
      if (result is num) return result.toInt();
      return 0;
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'generateDueRecurringExpenses',
        fallbackMessage: 'Tekrarlayan giderler kontrol edilemedi.',
      );
    }
  }

  @override
  Future<List<ActivityLog>> getAllActivityLogs() async {
    try {
      final rows = await _requireClient
          .from('activity_logs')
          .select()
          .order('created_at', ascending: false)
          .limit(100);
      return rows.map(ActivityLog.fromMap).toList();
    } catch (error, stackTrace) {
      throw OrtakErrorMapper.map(
        error,
        stackTrace,
        context: 'getAllActivityLogs',
        fallbackMessage: 'Aktivite akışı yüklenemedi.',
      );
    }
  }

  @override
  Stream<void> watchGroupChanges(String groupId) {
    final controller = StreamController<void>.broadcast();
    final channel = _requireClient.channel(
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
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'expense_history',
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
          table: 'guest_claim_requests',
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
          table: 'recurring_expenses',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: notify,
        )
        .subscribe();

    controller.onCancel = () {
      _requireClient.removeChannel(channel);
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
      await _requireClient.from('activity_logs').insert({
        'group_id': groupId,
        'actor_name': actorName,
        'action_type': actionType,
        'description': description,
        'amount': amount,
      });
    } catch (error, stackTrace) {
      // Aktivite logu başarısız olursa ana işlemi bozma.
      OrtakErrorMapper.logError(error, stackTrace, context: 'logActivity');
    }
  }
}
