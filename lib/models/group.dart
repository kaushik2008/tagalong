class Group {
  Group({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.adminIds,
    required this.memberIds,
  });

  final String id;
  String name;

  /// 6 characters. Admins can reset it.
  String inviteCode;
  final Set<String> adminIds;
  final List<String> memberIds;

  int get memberCount => memberIds.length;

  bool isAdmin(String userId) => adminIds.contains(userId);
  bool hasMember(String userId) => memberIds.contains(userId);

  /// Two-character label for the list avatar:
  /// "Unit 2, Floor 4" -> "U2", "CS 61A study crew" -> "61",
  /// "Foothill Building B" -> "FB".
  String get shortLabel {
    final words =
        name.split(RegExp(r'[\s,]+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first[0].toUpperCase();
    final digits = words[1].replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 2) return digits.substring(0, 2);
    if (digits.length == 1) return words.first[0].toUpperCase() + digits;
    return (words[0][0] + words[1][0]).toUpperCase();
  }
}
