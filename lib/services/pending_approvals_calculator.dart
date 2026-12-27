import '../models/guest_claim_request.dart';
import '../models/shared_group.dart';
import 'member_display_helper.dart';

class PendingGuestClaimItem {
  const PendingGuestClaimItem({
    required this.group,
    required this.claim,
    required this.guestLabel,
    required this.requesterLabel,
  });

  final SharedGroup group;
  final GuestClaimRequest claim;
  final String guestLabel;
  final String requesterLabel;
}

class PendingApprovalsSummary {
  const PendingApprovalsSummary({
    required this.settlementRequestsCount,
    required this.guestClaimRequestsCount,
  });

  final int settlementRequestsCount;
  final int guestClaimRequestsCount;

  int get totalCount => settlementRequestsCount + guestClaimRequestsCount;
  bool get hasPending => totalCount > 0;
}

/// Kullanıcının aksiyon alması gereken bekleyen onayları (alacaklı olduğu
/// bekleyen ödeme talepleri ve kurucusu olduğu gruplardaki bekleyen misafir
/// eşleşme talepleri) hesaplar.
abstract final class PendingApprovalsCalculator {
  static PendingApprovalsSummary summarize({
    required List<SharedGroupDetailData> groups,
    required String? currentUserId,
  }) {
    if (currentUserId == null || currentUserId.isEmpty) {
      return const PendingApprovalsSummary(
        settlementRequestsCount: 0,
        guestClaimRequestsCount: 0,
      );
    }

    var settlementCount = 0;
    var guestClaimCount = 0;

    for (final detail in groups) {
      final memberMap = {for (final m in detail.members) m.id: m};
      for (final req in detail.settlementRequests) {
        if (!req.isPending) continue;
        final toMember = memberMap[req.toMemberId];
        final fromMember = memberMap[req.fromMemberId];
        if (toMember?.userId == currentUserId &&
            fromMember?.userId != currentUserId) {
          settlementCount++;
        }
      }

      if (detail.group.createdBy == currentUserId) {
        guestClaimCount += detail.guestClaimRequests
            .where((c) => c.isPending)
            .length;
      }
    }

    return PendingApprovalsSummary(
      settlementRequestsCount: settlementCount,
      guestClaimRequestsCount: guestClaimCount,
    );
  }

  static List<PendingGuestClaimItem> extractPendingGuestClaims({
    required List<SharedGroupDetailData> groups,
    required String? currentUserId,
  }) {
    if (currentUserId == null || currentUserId.isEmpty) {
      return const [];
    }

    final items = <PendingGuestClaimItem>[];
    for (final detail in groups) {
      if (detail.group.createdBy != currentUserId) continue;
      final memberLabels = MemberDisplayHelper.buildLabels(
        members: detail.members,
        currentUserId: currentUserId,
        profiles: detail.memberProfiles,
      );
      for (final claim in detail.guestClaimRequests) {
        if (!claim.isPending) continue;
        final guestLabel = memberLabels[claim.guestMemberId] ?? 'Misafir';
        final requesterMember = detail.members
            .where((m) => m.userId == claim.requesterUserId)
            .firstOrNull;
        final requesterLabel = requesterMember != null
            ? (memberLabels[requesterMember.id] ?? requesterMember.displayName)
            : (detail.memberProfiles[claim.requesterUserId]?.fullName ??
                  'Kullanıcı');
        items.add(
          PendingGuestClaimItem(
            group: detail.group,
            claim: claim,
            guestLabel: guestLabel,
            requesterLabel: requesterLabel,
          ),
        );
      }
    }

    items.sort((a, b) => b.claim.createdAt.compareTo(a.claim.createdAt));
    return items;
  }
}
