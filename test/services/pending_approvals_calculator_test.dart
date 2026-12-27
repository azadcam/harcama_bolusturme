import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/models/guest_claim_request.dart';
import 'package:harcama_bolusturme/models/shared_group.dart';
import 'package:harcama_bolusturme/services/pending_approvals_calculator.dart';

void main() {
  final now = DateTime(2026, 12, 27, 12, 0);

  SharedGroupDetailData buildGroup({
    required String id,
    required String name,
    required String createdBy,
    List<SettlementRequestInfo> settlementRequests = const [],
    List<GuestClaimRequest> guestClaimRequests = const [],
  }) {
    return SharedGroupDetailData(
      group: SharedGroup(
        id: id,
        name: name,
        inviteCode: 'CODE1',
        createdBy: createdBy,
        createdAt: now,
      ),
      members: [
        SharedGroupMember(
          id: 'm1-$id',
          groupId: id,
          userId: 'u1',
          displayName: 'Ali Yılmaz',
          joinedAt: now,
        ),
        SharedGroupMember(
          id: 'm2-$id',
          groupId: id,
          userId: 'u2',
          displayName: 'Ayşe Demir',
          joinedAt: now,
        ),
        SharedGroupMember(
          id: 'mg-$id',
          groupId: id,
          displayName: 'Can Misafir',
          isGuest: true,
          joinedAt: now,
        ),
      ],
      expenses: const [],
      splits: const [],
      settlementRequests: settlementRequests,
      memberProfiles: const {},
      guestClaimRequests: guestClaimRequests,
    );
  }

  group('PendingApprovalsCalculator [N4]', () {
    test('bos kullanici veya bos liste icin 0 dondurur', () {
      final summary = PendingApprovalsCalculator.summarize(
        groups: [buildGroup(id: 'g1', name: 'Ev', createdBy: 'u1')],
        currentUserId: null,
      );
      expect(summary.totalCount, 0);
      expect(summary.hasPending, isFalse);
      expect(
        PendingApprovalsCalculator.extractPendingGuestClaims(
          groups: [buildGroup(id: 'g1', name: 'Ev', createdBy: 'u1')],
          currentUserId: null,
        ),
        isEmpty,
      );
    });

    test('yalnizca alacakli olunan bekleyen odemeleri ve kurucu olunan bekleyen misafir taleplerini sayar', () {
      final g1 = buildGroup(
        id: 'g1',
        name: 'Ev Arkadaşları',
        createdBy: 'u1',
        settlementRequests: [
          // u1 alacaklı, pending -> SAYILIR
          SettlementRequestInfo(
            id: 'sr-1',
            groupId: 'g1',
            fromMemberId: 'm2-g1',
            toMemberId: 'm1-g1',
            amount: 50,
            status: 'pending',
            createdAt: now,
          ),
          // u1 borçlu, pending -> SAYILMAZ
          SettlementRequestInfo(
            id: 'sr-2',
            groupId: 'g1',
            fromMemberId: 'm1-g1',
            toMemberId: 'm2-g1',
            amount: 30,
            status: 'pending',
            createdAt: now,
          ),
          // u1 alacaklı, approved -> SAYILMAZ
          SettlementRequestInfo(
            id: 'sr-3',
            groupId: 'g1',
            fromMemberId: 'm2-g1',
            toMemberId: 'm1-g1',
            amount: 20,
            status: 'approved',
            createdAt: now,
          ),
        ],
        guestClaimRequests: [
          // u1 kurucu, pending -> SAYILIR
          GuestClaimRequest(
            id: 'gc-1',
            groupId: 'g1',
            guestMemberId: 'mg-g1',
            requesterUserId: 'u2',
            status: 'pending',
            createdAt: now,
          ),
          // u1 kurucu, rejected -> SAYILMAZ
          GuestClaimRequest(
            id: 'gc-2',
            groupId: 'g1',
            guestMemberId: 'mg-g1',
            requesterUserId: 'u2',
            status: 'rejected',
            createdAt: now.subtract(const Duration(hours: 1)),
          ),
        ],
      );

      final g2 = buildGroup(
        id: 'g2',
        name: 'Tatil',
        createdBy: 'u2',
        guestClaimRequests: [
          // u1 kurucu değil -> SAYILMAZ
          GuestClaimRequest(
            id: 'gc-3',
            groupId: 'g2',
            guestMemberId: 'mg-g2',
            requesterUserId: 'u3',
            status: 'pending',
            createdAt: now,
          ),
        ],
      );

      final summary = PendingApprovalsCalculator.summarize(
        groups: [g1, g2],
        currentUserId: 'u1',
      );
      expect(summary.settlementRequestsCount, 1);
      expect(summary.guestClaimRequestsCount, 1);
      expect(summary.totalCount, 2);
      expect(summary.hasPending, isTrue);

      final claims = PendingApprovalsCalculator.extractPendingGuestClaims(
        groups: [g1, g2],
        currentUserId: 'u1',
      );
      expect(claims, hasLength(1));
      expect(claims.single.claim.id, 'gc-1');
      expect(claims.single.group.name, 'Ev Arkadaşları');
      expect(claims.single.guestLabel, 'Can Misafir (misafir)');
      expect(claims.single.requesterLabel, 'Ayşe Demir');
    });
  });
}
