class Member {
  const Member({this.id, required this.groupId, required this.name});

  final int? id;
  final int groupId;
  final String name;

  Map<String, Object?> toMap() {
    return {if (id != null) 'id': id, 'group_id': groupId, 'name': name};
  }

  factory Member.fromMap(Map<String, Object?> map) {
    return Member(
      id: map['id'] as int?,
      groupId: map['group_id'] as int,
      name: map['name'] as String,
    );
  }

  Member copyWith({int? id, int? groupId, String? name}) {
    return Member(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      name: name ?? this.name,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Member &&
        other.id == id &&
        other.groupId == groupId &&
        other.name == name;
  }

  @override
  int get hashCode => Object.hash(id, groupId, name);

  @override
  String toString() => 'Member(id: $id, groupId: $groupId, name: $name)';
}
