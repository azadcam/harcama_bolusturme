import '../models/activity_log.dart';
import '../models/friendship.dart';
import '../models/payment_method.dart';
import '../models/recurring_expense.dart';
import '../models/shared_group.dart';
import '../models/user_profile.dart';

enum OrtakErrorType { network, permission, validation, notFound, unexpected }

enum OrtakAuthEvent {
  signedIn,
  signedOut,
  passwordRecovery,
  tokenRefreshed,
  userUpdated,
}

class OrtakAuthStateChange {
  const OrtakAuthStateChange({required this.event, this.userId});

  final OrtakAuthEvent event;
  final String? userId;
}

class OrtakException implements Exception {
  const OrtakException(this.message, {this.type = OrtakErrorType.unexpected});

  final String message;
  final OrtakErrorType type;

  @override
  String toString() => message;
}

abstract class OrtakRepository {
  static const String passwordResetRedirectTo = 'ortak://reset-callback';

  String? get currentUserId;
  bool get isSignedIn => currentUserId != null;

  Stream<String?> authStateChanges();
  Stream<OrtakAuthStateChange> authEvents();

  Future<UserProfile> signIn({required String email, required String password});

  Future<UserProfile?> signUp({
    required String fullName,
    required String email,
    required String password,
  });

  Future<void> resetPasswordForEmail(
    String email, {
    String redirectTo = passwordResetRedirectTo,
  });

  Future<void> updatePassword(String newPassword);

  Future<void> signOut();

  Future<UserProfile?> getMyProfile();

  Future<UserProfile> updateMyProfile({
    required String fullName,
    String? iban,
    String? bankName,
    String? ibanHolderName,
  });

  // Arkadaşlar
  Future<PublicUserLookup?> searchUserByCode(String userCode);
  Future<List<Friendship>> getFriends();
  Future<void> addFriendByUserId(String friendUserId);
  Future<void> removeFriend(String friendshipId);

  // Gruplar ve Üyeler
  Future<List<SharedGroupDetailData>> getGroupsWithDetails({
    bool includeArchived = true,
  });
  Future<SharedGroupDetailData> getGroupDetail(String groupId);
  Future<SharedGroup> createGroup({
    required String name,
    required List<GroupMemberDraft> initialMembers,
  });
  Future<SharedGroup> joinGroupByInviteCode(String inviteCode);
  Future<String> regenerateInviteCode(String groupId);
  Future<void> transferGroupOwnership({
    required String groupId,
    required String newOwnerUserId,
  });
  Future<void> setGroupArchived({
    required String groupId,
    required bool isArchived,
  });
  Future<void> addGroupMember({
    required String groupId,
    required GroupMemberDraft draft,
  });
  Future<void> removeGroupMember({
    required String groupId,
    required String memberId,
  });

  // Harcamalar ve Fiş Depolama
  Future<String?> uploadReceiptImage({
    required String groupId,
    required String localFilePath,
  });
  Future<String?> resolveReceiptUrl(String? storedPathOrUrl);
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
  });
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
  });
  Future<void> deleteExpense({
    required String groupId,
    required String expenseId,
  });
  Future<void> restoreExpense({
    required String groupId,
    required String expenseId,
  });

  // İki Aşamalı Mahsuplaşma Talepleri ve Dekont Depolama
  Future<String?> uploadPaymentReceiptImage({
    required String groupId,
    required String localFilePath,
  });
  Future<String?> resolvePaymentReceiptUrl(String? storedPathOrUrl);
  Future<void> createSettlementRequest({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required double amount,
    PaymentMethod paymentMethod = PaymentMethod.transfer,
    String? paymentNote,
    String? paymentReceiptPath,
  });
  Future<void> approveSettlementRequest(String requestId);
  Future<void> rejectSettlementRequest(String requestId);
  Future<String> recordGuestSettlement({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required double amount,
    PaymentMethod paymentMethod = PaymentMethod.transfer,
    String? paymentNote,
    String? paymentReceiptPath,
  });
  Future<void> cancelSettlement({
    required String groupId,
    required String expenseId,
  });

  // Misafir Üyeyi Gerçek Kullanıcıya Bağlama
  Future<void> requestGuestClaim({
    required String groupId,
    required String guestMemberId,
  });
  Future<void> approveGuestClaim(String claimId);
  Future<void> rejectGuestClaim(String claimId);

  // Tekrarlayan Harcamalar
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
  });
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
  });
  Future<void> setRecurringExpenseActive({
    required String groupId,
    required String recurringId,
    required bool isActive,
  });
  Future<int> generateDueRecurringExpenses(
    String groupId, {
    DateTime? asOfDate,
  });

  // Aktivite Akışı & Realtime
  Future<List<ActivityLog>> getAllActivityLogs();
  Stream<void> watchGroupChanges(String groupId);
}
