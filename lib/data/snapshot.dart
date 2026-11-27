import '../models/app_notification.dart';
import '../models/category.dart';
import '../models/group.dart';
import '../models/outing.dart';
import '../models/person.dart';
import '../models/social.dart';

/// Everything the signed-in student is allowed to see, as loaded from the
/// backend in one go. The database's security rules have already decided
/// what is in here; the app never receives a private outing it then hides.
class Snapshot {
  Snapshot({
    required this.me,
    required this.notifyChannel,
    required this.phone,
    required this.phoneVerified,
    required this.people,
    required this.groups,
    required this.outings,
    required this.friendIds,
    required this.incomingRequestIds,
    required this.sentRequestIds,
    required this.blockedIds,
    required this.notifications,
  });

  final Person me;
  final NotifyChannel notifyChannel;
  final String? phone;
  final bool phoneVerified;
  final Map<String, Person> people;
  final Map<String, Group> groups;
  final List<Outing> outings;
  final Set<String> friendIds;
  final Set<String> incomingRequestIds;
  final Set<String> sentRequestIds;
  final Set<String> blockedIds;

  /// Your own alerts, newest first.
  final List<AppNotification> notifications;

  /// Builds a snapshot from rows exactly as Supabase returns them.
  ///
  ///   me           get_my_profile()
  ///   profiles     profiles: id, name, year, major, photo_path, socials
  ///   groups       groups with group_members(user_id, role, joined_at)
  ///   friendships  friendships: requester_id, addressee_id, status
  ///   blocks       blocks: blocked_id
  ///   outings      outings with outing_members(user_id, status, joined_at),
  ///                outing_groups(group_id), outing_recipients(user_id)
  ///   notifications  notifications: id, outing_id, kind, read_at, created_at
  factory Snapshot.fromRows({
    required Map<String, dynamic> me,
    required List<dynamic> profiles,
    required List<dynamic> groups,
    required List<dynamic> friendships,
    required List<dynamic> blocks,
    required List<dynamic> outings,
    List<dynamic> notifications = const [],
  }) {
    final meId = me['id'] as String;
    final mePerson = personFromRow(me);

    final people = <String, Person>{
      for (final row in profiles.cast<Map<String, dynamic>>())
        row['id'] as String: personFromRow(row),
      meId: mePerson, // has the email, which the profiles list doesn't
    };

    final friendIds = <String>{};
    final incoming = <String>{};
    final sent = <String>{};
    for (final row in friendships.cast<Map<String, dynamic>>()) {
      final requester = row['requester_id'] as String;
      final addressee = row['addressee_id'] as String;
      final other = requester == meId ? addressee : requester;
      if (row['status'] == 'accepted') {
        friendIds.add(other);
      } else if (requester == meId) {
        sent.add(other);
      } else {
        incoming.add(other);
      }
    }

    final groupList = groups.cast<Map<String, dynamic>>().map(groupFromRow);
    final outingList = outings.cast<Map<String, dynamic>>().map(outingFromRow)
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

    return Snapshot(
      me: mePerson,
      notifyChannel: NotifyChannel.values.asNameMap()[me['notify_channel']] ??
          NotifyChannel.app,
      phone: me['phone'] as String?,
      phoneVerified: me['phone_verified_at'] != null,
      people: people,
      groups: {for (final g in groupList) g.id: g},
      outings: outingList,
      friendIds: friendIds,
      incomingRequestIds: incoming,
      sentRequestIds: sent,
      blockedIds: {
        for (final row in blocks.cast<Map<String, dynamic>>())
          row['blocked_id'] as String,
      },
      notifications: [
        for (final row in notifications.cast<Map<String, dynamic>>())
          // A kind this version of the app doesn't know is left out, not
          // shown as something it isn't.
          if (notificationKinds.containsKey(row['kind']))
            notificationFromRow(row, meId),
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
    );
  }
}

/// The database's name for each kind of notification.
const notificationKinds = {
  'invite': NotificationKind.invite,
  'cancelled': NotificationKind.cancelled,
  'join_request': NotificationKind.joinRequest,
  'request_accepted': NotificationKind.requestAccepted,
  'request_declined': NotificationKind.requestDeclined,
};

AppNotification notificationFromRow(Map<String, dynamic> row, String userId) {
  final readAt = row['read_at'] as String?;
  return AppNotification(
    id: row['id'] as String,
    userId: userId,
    outingId: row['outing_id'] as String,
    kind: notificationKinds[row['kind']] ?? NotificationKind.invite,
    actorId: row['actor_id'] as String?,
    createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    readAt: readAt == null ? null : DateTime.parse(readAt).toLocal(),
  );
}

Person personFromRow(Map<String, dynamic> row) => Person(
      id: row['id'] as String,
      name: (row['name'] as String?) ?? 'Student',
      year: (row['year'] as String?) ?? '',
      major: (row['major'] as String?) ?? '',
      email: (row['email'] as String?) ?? '',
      photoPath: row['photo_path'] as String?,
      socials: socialsFromJson(row['socials']),
    );

Group groupFromRow(Map<String, dynamic> row) {
  final members = ((row['group_members'] as List?) ?? const [])
      .cast<Map<String, dynamic>>()
      .toList()
    ..sort((a, b) => _byTime(a['joined_at'], b['joined_at']));
  return Group(
    id: row['id'] as String,
    name: row['name'] as String,
    inviteCode: row['invite_code'] as String,
    adminIds: {
      for (final m in members)
        if (m['role'] == 'admin') m['user_id'] as String,
    },
    memberIds: [for (final m in members) m['user_id'] as String],
  );
}

Outing outingFromRow(Map<String, dynamic> row) {
  final hostId = row['host_id'] as String;

  // Everyone with a row, in the order they joined or asked. People who
  // left keep a row marked 'left' and are skipped.
  final members = ((row['outing_members'] as List?) ?? const [])
      .cast<Map<String, dynamic>>()
      .toList()
    ..sort((a, b) => _byTime(a['joined_at'], b['joined_at']));
  // Who's going: host first.
  final memberIds = [
    hostId,
    for (final m in members)
      if (m['status'] == 'joined' && m['user_id'] != hostId)
        m['user_id'] as String,
  ];
  // Who asked to join and is waiting for the host (F9).
  final requestedIds = [
    for (final m in members)
      if (m['status'] == 'requested') m['user_id'] as String,
  ];

  final seriesId = row['series_id'] as String?;
  return Outing(
    id: row['id'] as String,
    hostId: hostId,
    what: row['what'] as String,
    category:
        Category.values.asNameMap()[row['category']] ?? Category.other,
    placeName: row['place_name'] as String,
    placeAddress: (row['place_address'] as String?) ?? '',
    lat: (row['lat'] as num).toDouble(),
    lng: (row['lng'] as num).toDouble(),
    startsAt: DateTime.parse(row['starts_at'] as String).toLocal(),
    endsAt: switch (row['ends_at']) {
      final String end => DateTime.parse(end).toLocal(),
      _ => null,
    },
    hasEndTime: row['has_end_time'] != false,
    expectedSize: (row['expected_size'] as num).toInt(),
    hardLimit: row['hard_limit'] == true,
    requiresApproval: row['requires_approval'] == true,
    isPublic: row['is_public'] == true,
    shareWithFriends: row['share_with_friends'] == true,
    specificFriendIds: {
      for (final r in ((row['outing_recipients'] as List?) ?? const []))
        (r as Map<String, dynamic>)['user_id'] as String,
    },
    groupIds: {
      for (final g in ((row['outing_groups'] as List?) ?? const []))
        (g as Map<String, dynamic>)['group_id'] as String,
    },
    estimatedCost: (row['estimated_cost'] as num?)?.toDouble(),
    repeatDays: {
      for (final d in ((row['repeat_days'] as List?) ?? const []))
        (d as num).toInt(),
    },
    seriesId: seriesId,
    cancelled: row['status'] == 'cancelled',
    memberIds: memberIds,
    requestedIds: requestedIds,
  );
}

final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

int _byTime(Object? a, Object? b) {
  DateTime parse(Object? v) => DateTime.tryParse(v as String? ?? '') ?? _epoch;
  return parse(a).compareTo(parse(b));
}

/// The numbers on a profile page, from profile_stats(). Counted by the
/// database across every outing, not just the ones you can see.
class ProfileStats {
  const ProfileStats({
    required this.hosted,
    required this.joined,
    required this.friends,
    required this.mutualFriends,
  });

  factory ProfileStats.fromRow(Map<String, dynamic> row) => ProfileStats(
        hosted: (row['hosted'] as num?)?.toInt() ?? 0,
        joined: (row['joined'] as num?)?.toInt() ?? 0,
        friends: (row['friends'] as num?)?.toInt() ?? 0,
        mutualFriends: (row['mutual_friends'] as num?)?.toInt() ?? 0,
      );

  final int hosted;
  final int joined;
  final int friends;
  final int mutualFriends;
}
