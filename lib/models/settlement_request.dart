import 'payment_method.dart';
import 'shared_group.dart';

enum SettlementRequestStatus {
  pending('pending', 'Onay Bekliyor'),
  approved('approved', 'Onaylandı'),
  rejected('rejected', 'Reddedildi');

  const SettlementRequestStatus(this.value, this.label);

  final String value;
  final String label;

  static SettlementRequestStatus fromValue(String? raw) {
    return switch (raw) {
      'approved' => SettlementRequestStatus.approved,
      'rejected' => SettlementRequestStatus.rejected,
      _ => SettlementRequestStatus.pending,
    };
  }
}

class SettlementRequest {
  const SettlementRequest({
    required this.id,
    required this.groupId,
    required this.fromMemberId,
    required this.toMemberId,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.resolvedAt,
    this.paymentMethod = PaymentMethod.transfer,
    this.paymentNote,
    this.paymentReceiptPath,
  });

  final String id;
  final String groupId;
  final String fromMemberId;
  final String toMemberId;
  final double amount;
  final SettlementRequestStatus status;
  final DateTime createdAt;
  final DateTime? resolvedAt;
  final PaymentMethod paymentMethod;
  final String? paymentNote;
  final String? paymentReceiptPath;

  factory SettlementRequest.fromMap(Map<String, dynamic> map) {
    return SettlementRequest(
      id: map['id'] as String,
      groupId: map['group_id'] as String,
      fromMemberId: map['from_member_id'] as String,
      toMemberId: map['to_member_id'] as String,
      amount: (map['amount'] as num).toDouble(),
      status: SettlementRequestStatus.fromValue(map['status'] as String?),
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
      resolvedAt: map['resolved_at'] == null
          ? null
          : DateTime.tryParse(map['resolved_at'] as String),
      paymentMethod: PaymentMethod.fromValue(map['payment_method'] as String?),
      paymentNote: (map['payment_note'] as String?)?.trim().isEmpty == true
          ? null
          : (map['payment_note'] as String?)?.trim(),
      paymentReceiptPath:
          (map['payment_receipt_path'] as String?)?.trim().isEmpty == true
          ? null
          : (map['payment_receipt_path'] as String?)?.trim(),
    );
  }

  SettlementRequestInfo toInfo() {
    return SettlementRequestInfo(
      id: id,
      groupId: groupId,
      fromMemberId: fromMemberId,
      toMemberId: toMemberId,
      amount: amount,
      status: status.value,
      createdAt: createdAt,
      resolvedAt: resolvedAt,
      paymentMethod: paymentMethod,
      paymentNote: paymentNote,
      paymentReceiptPath: paymentReceiptPath,
    );
  }
}
