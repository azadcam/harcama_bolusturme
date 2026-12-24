class Friendship {
  const Friendship({
    required this.id,
    required this.friendId,
    required this.fullName,
    required this.userCode,
    required this.createdAt,
  });

  final String id;
  final String friendId;
  final String fullName;
  final String userCode;
  final DateTime createdAt;

  factory Friendship.fromMap(Map<String, dynamic> map) {
    return Friendship(
      id: (map['friendship_id'] ?? map['id']) as String,
      friendId: map['friend_id'] as String,
      fullName: (map['full_name'] as String? ?? '').trim(),
      userCode: (map['user_code'] as String? ?? '').trim(),
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
