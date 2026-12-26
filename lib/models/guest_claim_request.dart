class GuestClaimRequest {
  const GuestClaimRequest({
    required this.id,
    required this.groupId,
    required this.guestMemberId,
    required this.requesterUserId,
    required this.status,
    required this.createdAt,
    this.resolvedAt,
  });

  final String id;
  final String groupId;
  final String guestMemberId;
  final String requesterUserId;
  final String status;
  final DateTime createdAt;
  final DateTime? resolvedAt;

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  factory GuestClaimRequest.fromMap(Map<String, dynamic> map) {
    return GuestClaimRequest(
      id: map['id'] as String,
      groupId: map['group_id'] as String,
      guestMemberId: map['guest_member_id'] as String,
      requesterUserId: map['requester_user_id'] as String,
      status: (map['status'] as String? ?? 'pending').trim(),
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
      resolvedAt: map['resolved_at'] == null
          ? null
          : DateTime.tryParse(map['resolved_at'] as String),
    );
  }

  GuestClaimRequest copyWith({String? status, DateTime? resolvedAt}) {
    return GuestClaimRequest(
      id: id,
      groupId: groupId,
      guestMemberId: guestMemberId,
      requesterUserId: requesterUserId,
      status: status ?? this.status,
      createdAt: createdAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }
}
