import 'category.dart';

/// One posted outing, or one date of a repeating series.
/// Mirrors the `outings` table plus its join tables.
class Outing {
  Outing({
    required this.id,
    required this.hostId,
    required this.what,
    required this.category,
    required this.placeName,
    this.placeAddress = '',
    required this.lat,
    required this.lng,
    required this.startsAt,
    this.endsAt,
    this.hasEndTime = true,
    required this.expectedSize,
    this.hardLimit = false,
    this.requiresApproval = false,
    this.isPublic = true,
    this.shareWithFriends = false,
    Set<String>? specificFriendIds,
    Set<String>? groupIds,
    this.estimatedCost,
    Set<int>? repeatDays,
    this.seriesId,
    this.cancelled = false,
    List<String>? memberIds,
    List<String>? requestedIds,
  })  : specificFriendIds = specificFriendIds ?? {},
        groupIds = groupIds ?? {},
        repeatDays = repeatDays ?? {},
        memberIds = memberIds ?? [hostId],
        requestedIds = requestedIds ?? [];

  final String id;
  final String hostId;
  String what;
  Category category;
  String placeName;
  String placeAddress;
  double lat;
  double lng;
  DateTime startsAt;

  /// When it is over. Null when the host didn't say.
  DateTime? endsAt;

  /// False when the host gave only a last day and no end time (a trip from
  /// Friday to Sunday). [endsAt] is then the end of that day, and no end
  /// time is shown.
  bool hasEndTime;
  int expectedSize;

  /// Blocks joins once [expectedSize] people are going.
  bool hardLimit;

  /// "Approve requests" (F9): tapping Join sends the host a request, and the
  /// person is going only once the host accepts. Always true for an outing
  /// open to everyone; the host's choice with friends or groups.
  bool requiresApproval;

  // Who sees it: Everyone, All friends, Specific friends, groups.
  bool isPublic;
  bool shareWithFriends;
  Set<String> specificFriendIds;
  Set<String> groupIds;

  /// Per person, information only. null = not given, 0 = free.
  double? estimatedCost;

  /// Weekdays 1 (Mon) to 7 (Sun). Empty for a one-time outing.
  Set<int> repeatDays;

  /// Shared by every date of a repeating outing.
  String? seriesId;
  bool cancelled;

  /// Who's going. The host is always first.
  List<String> memberIds;

  /// Who asked to join and is waiting for the host's answer, oldest first.
  List<String> requestedIds;

  int get goingCount => memberIds.length;
  int get spotsLeft => (expectedSize - goingCount).clamp(0, expectedSize);
  bool get isFull => hardLimit && spotsLeft == 0;
  bool get isRepeating => seriesId != null && repeatDays.isNotEmpty;

  /// Runs over several days (a range of dates), as opposed to an end time
  /// the same day or just past midnight.
  bool get isMultiDay {
    final end = endsAt;
    return end != null &&
        (!hasEndTime || end.difference(startsAt) >= const Duration(hours: 24));
  }

  /// The moment it stops being listed and joinable: 2 hours after it
  /// starts, or when it ends if that is later.
  DateTime get listedUntil {
    final afterStart = startsAt.add(const Duration(hours: 2));
    final end = endsAt;
    return end != null && end.isAfter(afterStart) ? end : afterStart;
  }

  String get place =>
      placeAddress.isEmpty ? placeName : '$placeName, $placeAddress';
}

/// What the post and edit forms collect before it is saved.
class OutingDraft {
  OutingDraft();

  OutingDraft.from(Outing o)
      : what = o.what,
        category = o.category,
        placeName = o.placeName,
        placeAddress = o.placeAddress,
        lat = o.lat,
        lng = o.lng,
        startsAt = o.startsAt,
        endsAt = o.endsAt,
        hasEndTime = o.hasEndTime,
        expectedSize = o.expectedSize,
        hardLimit = o.hardLimit,
        requiresApproval = o.requiresApproval,
        isPublic = o.isPublic,
        shareWithFriends = o.shareWithFriends,
        specificFriendIds = {...o.specificFriendIds},
        groupIds = {...o.groupIds},
        estimatedCost = o.estimatedCost,
        repeatDays = {...o.repeatDays};

  String what = '';
  Category? category;
  String placeName = '';
  String placeAddress = '';
  double? lat;
  double? lng;
  DateTime? startsAt;

  /// Optional: an end time, the last day of a range of dates, or both.
  /// See [Outing.endsAt] and [Outing.hasEndTime].
  DateTime? endsAt;
  bool hasEndTime = true;
  int expectedSize = 4;
  bool hardLimit = false;

  /// The host's own choice, which only counts when the outing is shared
  /// with friends or groups. See [needsApproval].
  bool requiresApproval = false;
  bool isPublic = true;
  bool shareWithFriends = false;
  Set<String> specificFriendIds = {};
  Set<String> groupIds = {};
  double? estimatedCost;
  Set<int> repeatDays = {};

  /// Whether people will have to ask to join. An outing open to everyone
  /// always asks the host first (the database enforces this too); with
  /// friends or groups it is the host's choice.
  bool get needsApproval => isPublic || requiresApproval;
}
