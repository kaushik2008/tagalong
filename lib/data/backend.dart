import '../models/category.dart';
import '../models/outing.dart';
import 'snapshot.dart';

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

  /// Fires when something the student can see changes on the server
  /// (someone joins, an outing is edited). The Repo reloads in response.
  Stream<void> get remoteChanges;

  // ---- Profile ------------------------------------------------------------

  Future<void> updateProfile({
    required String name,
    required String year,
    required String major,
  });
  Future<void> setNotifyChannel(NotifyChannel channel);
  Future<void> startPhoneCheck(String phone);
  Future<void> confirmPhone(String phone, String code);
  Future<void> removePhone();

  // ---- Outings ------------------------------------------------------------

  /// Returns the new outing's id (the first date of a series).
  Future<String> createOuting(OutingDraft draft);
  Future<void> updateOuting(String id, OutingDraft draft,
      {required bool wholeSeries});
  Future<void> cancelOuting(String id, {required bool wholeSeries});
  Future<void> joinOuting(String id);
  Future<void> leaveOuting(String id);

  /// Alerts everyone the outing was shared with. Best effort.
  Future<void> notifyOuting(String id);

  // ---- Groups -------------------------------------------------------------

  /// Both return the group's id.
  Future<String> createGroup(String name);
  Future<String> joinGroup(String code);
  Future<void> resetInviteCode(String groupId);
  Future<void> removeGroupMember(String groupId, String userId);

  // ---- Friends and safety -------------------------------------------------

  Future<void> sendFriendRequest(String userId);
  Future<void> respondFriendRequest(String userId, {required bool accept});
  Future<void> removeFriend(String userId);
  Future<void> blockUser(String userId);
  Future<void> unblockUser(String userId);
  Future<void> report({String? outingId, String? userId, required String reason});

  void dispose();
}
