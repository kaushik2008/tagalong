import 'dart:typed_data';

import '../models/category.dart';
import '../models/outing.dart';
import 'places.dart';
import 'snapshot.dart';

/// The feed's filter chips and sort, as sent to the server.
class FeedQuery {
  const FeedQuery({
    required this.tab,
    required this.time,
    required this.from,
    required this.to,
    required this.categories,
    required this.friendsGoing,
    required this.sort,
    required this.lat,
    required this.lng,
  });

  final FeedTab tab;

  /// The time chip, and the window it means right now: outings starting at
  /// or after [from] and before [to]. Null means no limit on that side.
  final TimeFilter? time;
  final DateTime? from;
  final DateTime? to;
  final Set<Category> categories;
  final bool friendsGoing;
  final FeedSort sort;

  /// Where "nearest" is measured from.
  final double lat;
  final double lng;

  /// Identifies the chip settings (not the moment), so the same settings
  /// aren't asked for twice in a row.
  String get key {
    final names = [for (final c in categories) c.name]..sort();
    return '${tab.name}|${time?.name}|${names.join(',')}|$friendsGoing|${sort.name}';
  }
}

/// Invitations for the host's own phone to send (free-mode texting, F12):
/// the text, and the numbers of the people who chose text messages.
class DeviceTexts {
  const DeviceTexts({required this.message, required this.phones});
  final String message;
  final List<String> phones;
}

/// One row of friends_outings(): an upcoming outing a friend is going to
/// and you aren't.
class FriendsOutingRow {
  const FriendsOutingRow({
    required this.outingId,
    required this.friendIds,
    required this.goingCount,
  });

  factory FriendsOutingRow.fromRow(Map<String, dynamic> row) =>
      FriendsOutingRow(
        outingId: row['outing_id'] as String,
        friendIds: [...((row['friend_ids'] as List?) ?? const []).cast<String>()],
        goingCount: (row['going_count'] as num?)?.toInt() ?? 0,
      );

  final String outingId;

  /// The friends who are going: the host first if they are one, then in the
  /// order they joined.
  final List<String> friendIds;
  final int goingCount;
}

/// One row of people_you_may_know(): a student you might add, and what you
/// have in common.
class SuggestionRow {
  const SuggestionRow({
    required this.userId,
    this.sharedGroups = 0,
    this.groupName,
    this.outingWhat,
  });

  factory SuggestionRow.fromRow(Map<String, dynamic> row) => SuggestionRow(
        userId: row['user_id'] as String,
        sharedGroups: (row['shared_groups'] as num?)?.toInt() ?? 0,
        groupName: row['group_name'] as String?,
        outingWhat: row['outing_what'] as String?,
      );

  final String userId;

  /// How many groups you are both in, and the name of one of them.
  final int sharedGroups;
  final String? groupName;

  /// An upcoming outing you are both going to, if any.
  final String? outingWhat;

  /// The line under their name: "In 2 of your groups", "In Unit 2, Floor 4",
  /// "Also going to Boba run". Groups come first, as in the ranking.
  String get reason => switch (sharedGroups) {
        > 1 => 'In $sharedGroups of your groups',
        1 => 'In ${groupName ?? 'one of your groups'}',
        _ => 'Also going to ${outingWhat ?? 'an outing with you'}',
      };
}

/// What the app needs from a server. [SupabaseBackend] is the real one;
/// tests use a fake. Every method throws a RuleError with a sentence the app
/// can show when the server says no or can't be reached.
///
/// The Repo calls these, then reloads the [Snapshot], so screens never talk
/// to the server themselves.
abstract class Backend {
  // ---- Session ------------------------------------------------------------

  /// The signed-in student's id, or null when signed out. Emits once at
  /// startup (a saved session, or null) and again on every sign-in/out.
  /// A failed sign-in arrives as a stream error carrying a RuleError.
  Stream<String?> get userChanges;

  /// [returnTo] is the page to come back to afterwards, e.g. an invite link.
  Future<void> signInWithGoogle({String? returnTo});
  Future<void> signOut();

  // ---- Reading ------------------------------------------------------------

  Future<Snapshot> load();
  Future<ProfileStats> profileStats(String userId);

  /// feed_outings(): the ids of the outings in the feed for these filters,
  /// in the order to show them. The tab, every chip and the sort are applied
  /// by the database in one query.
  Future<List<String>> feedIds(FeedQuery query);

  /// Fires when something the student can see changes on the server
  /// (someone joins, an outing is edited). The Repo reloads in response.
  Stream<void> get remoteChanges;

  // ---- Profile ------------------------------------------------------------

  /// [socials] is the whole set of handles to show, keyed by network name
  /// ("instagram", "x", ...). Null leaves them as they are.
  Future<void> updateProfile({
    required String name,
    required String year,
    required String major,
    Map<String, String>? socials,
  });

  /// Uploads a profile photo to the student's own folder and points their
  /// profile at it. [replacing] is the photo they had before, if any; its
  /// file is removed afterwards.
  Future<void> setPhoto(
    Uint8List bytes, {
    required String contentType,
    required String extension,
    String? replacing,
  });

  /// Back to initials: clears the profile's photo and removes the file.
  Future<void> removePhoto(String path);

  /// The address a stored photo is fetched from.
  String photoUrl(String path);
  Future<void> setNotifyChannel(NotifyChannel channel);

  /// Marks every unread notification of yours as read.
  Future<void> markNotificationsRead();

  /// set_push_token(): where to send this student's phone notifications.
  /// Null when they sign out of the device.
  Future<void> setPushToken(String? token);
  Future<void> startPhoneCheck(String phone);
  Future<void> confirmPhone(String phone, String code);
  Future<void> removePhone();

  // ---- Outings ------------------------------------------------------------

  /// Returns the new outing's id (the first date of a series).
  Future<String> createOuting(OutingDraft draft);
  Future<void> updateOuting(String id, OutingDraft draft,
      {required bool wholeSeries});
  Future<void> cancelOuting(String id, {required bool wholeSeries});
  /// join_outing(). When the host approves people first, this sends them
  /// a request instead of joining.
  Future<void> joinOuting(String id);

  /// leave_outing(): leave, or take back a request.
  Future<void> leaveOuting(String id);

  /// respond_join_request(): the host accepts or declines someone who asked.
  Future<void> respondJoinRequest(String outingId, String userId,
      {required bool accept});

  /// Alerts everyone the outing was shared with. Best effort. Returns how
  /// many of them chose text messages that the server could not send
  /// because it has no texting account: the host's phone can send those
  /// (see [claimDeviceTexts]). 0 when there are none, or it didn't run.
  Future<int> notifyOuting(String id);

  /// The notify-request function: sends the phone notification for what
  /// this student just did on the outing (asked to join, or answered a
  /// request). The inbox row is already written by the database; this is
  /// best effort and never throws.
  Future<void> notifyRequest(String outingId);

  /// claim_device_sms_targets(): the invitation and the phone numbers still
  /// waiting for it. Host only. Each number is handed out once.
  Future<DeviceTexts> claimDeviceTexts(String outingId);

  // ---- Places ------------------------------------------------------------

  /// The places-search function (F2): real places matching what was typed,
  /// nearest campus first. Null means place search isn't set up on the
  /// server (it has no Google Places key), so the app stops asking and uses
  /// its built-in list. Never throws: the "Where" field also takes free text.
  Future<List<Place>?> searchPlaces(String query);

  // ---- Groups -------------------------------------------------------------

  /// Both return the group's id.
  Future<String> createGroup(String name);
  Future<String> joinGroup(String code);
  Future<void> resetInviteCode(String groupId);
  Future<void> removeGroupMember(String groupId, String userId);

  // ---- Friends and safety -------------------------------------------------

  /// friends_outings(): the next few outings a friend is going to and you
  /// aren't, soonest first. Chosen, ordered and cut off by the database.
  Future<List<FriendsOutingRow>> friendsOutings({int limit = 3});

  /// people_you_may_know(): students who share a group or an upcoming
  /// outing with you, aren't your friends and have no request waiting with
  /// you either way. Ranked by the database.
  Future<List<SuggestionRow>> peopleYouMayKnow({int limit = 3});

  Future<void> sendFriendRequest(String userId);
  Future<void> respondFriendRequest(String userId, {required bool accept});
  Future<void> removeFriend(String userId);
  Future<void> blockUser(String userId);
  Future<void> unblockUser(String userId);
  Future<void> report({String? outingId, String? userId, required String reason});

  void dispose();
}
