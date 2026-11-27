class Person {
  Person({
    required this.id,
    required this.name,
    this.year = '',
    this.major = '',
    this.email = '',
  });

  final String id;
  String name;
  String year; // e.g. "2nd year"
  String major;
  String email;

  String get firstName => name.split(' ').first;

  /// "Kaushik C." style short name used on outing pages.
  String get shortName {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length < 2 || parts.last.endsWith('.')) return name;
    return '${parts.first} ${parts.last[0]}.';
  }

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  String get yearAndMajor =>
      [year, major].where((s) => s.isNotEmpty).join(' · ');
}
