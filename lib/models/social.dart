/// The places a student can point to from their profile. Every one is
/// optional: they pick which to add, or add none.
///
/// The enum's own name ("instagram", "x", ...) is the key used in the
/// database's `socials` column.
enum SocialNetwork {
  instagram('Instagram', 'instagram.com/'),
  linkedin('LinkedIn', 'linkedin.com/in/'),
  tiktok('TikTok', 'tiktok.com/@'),
  x('X / Twitter', 'x.com/'),
  threads('Threads', 'threads.com/@'),
  facebook('Facebook', 'facebook.com/'),
  other('Other', '');

  const SocialNetwork(this.label, this.prefix);

  /// Shown above the field in Settings.
  final String label;

  /// Shown in front of the field, so it is clear only the handle is typed.
  final String prefix;

  static final _handle = RegExp(r'^[A-Za-z0-9._-]{1,60}$');
  static final _pastedLink = RegExp(
      r'^(?:https?://)?(?:[a-z0-9-]+\.)+[a-z]{2,}/(.*)$',
      caseSensitive: false);
  static final _bareSite =
      RegExp(r'^(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}(?:/\S*)?$');

  /// What to keep from what was typed, or null when it can't be right.
  ///
  /// For a named network that is the bare handle: "@maya.r", "maya.r" and a
  /// pasted "https://www.instagram.com/maya.r/" all become "maya.r".
  /// [other] keeps the text as typed (a website, a Discord name), on one
  /// line, up to 100 characters.
  String? valueFrom(String typed) {
    var s = typed.trim();
    if (this == other) {
      s = s.replaceAll(RegExp(r'\s+'), ' ');
      return s.isEmpty || s.length > 100 ? null : s;
    }
    final link = _pastedLink.firstMatch(s);
    if (link != null) s = link.group(1)!;
    s = s.split(RegExp(r'[?#]')).first;
    if (this == linkedin) {
      s = s.replaceFirst(RegExp(r'^in/', caseSensitive: false), '');
    }
    s = s.replaceFirst(RegExp(r'^@'), '').replaceFirst(RegExp(r'/+$'), '');
    return _handle.hasMatch(s) ? s : null;
  }

  /// How a saved value reads on a profile: "@maya.r" where the network
  /// writes handles that way.
  String display(String value) => switch (this) {
        instagram || tiktok || x || threads => '@$value',
        linkedin || facebook || other => value,
      };

  /// The page a tap opens. Null for an [other] that isn't a web address
  /// (the profile copies it instead).
  Uri? linkFor(String value) => switch (this) {
        instagram => Uri.https('www.instagram.com', '/$value/'),
        linkedin => Uri.https('www.linkedin.com', '/in/$value/'),
        tiktok => Uri.https('www.tiktok.com', '/@$value'),
        x => Uri.https('x.com', '/$value'),
        threads => Uri.https('www.threads.com', '/@$value'),
        facebook => Uri.https('www.facebook.com', '/$value'),
        other => _otherLink(value),
      };

  static Uri? _otherLink(String value) {
    final String address;
    if (RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(value)) {
      address = value;
    } else if (_bareSite.hasMatch(value)) {
      address = 'https://$value';
    } else {
      return null;
    }
    final uri = Uri.tryParse(address);
    if (uri == null || !uri.host.contains('.')) return null;
    return uri;
  }
}

/// Reads the database's `socials` object. Unknown keys and empty values are
/// skipped, so an older app never trips over a newer network.
Map<SocialNetwork, String> socialsFromJson(Object? json) {
  if (json is! Map) return {};
  return {
    for (final n in SocialNetwork.values)
      if (json[n.name] case final String value when value.isNotEmpty) n: value,
  };
}

/// The same, on the way to the database.
Map<String, String> socialsToJson(Map<SocialNetwork, String> socials) => {
      for (final n in SocialNetwork.values)
        if (socials[n] case final String value when value.isNotEmpty)
          n.name: value,
    };
