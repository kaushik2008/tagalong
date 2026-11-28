import 'dart:async';

import 'package:flutter/foundation.dart' hide Category;
// Snapshot is also the name of something in Supabase's storage library.
import 'package:supabase_flutter/supabase_flutter.dart' hide Snapshot;

import '../models/category.dart';
import '../models/outing.dart';
import '../services/location.dart';
import 'backend.dart';
import 'places.dart';
import 'rule_error.dart';
import 'snapshot.dart';

/// Every call the app makes to Supabase, in one place.
///
/// Reads are plain table queries; the database's row-level security decides
/// what comes back. Writes go through the database functions in
/// supabase/migrations (create_outing, join_outing, ...) and the Edge
/// Functions in supabase/functions, which check the rules.
class SupabaseBackend implements Backend {
  SupabaseBackend._(this._client, String? startupError) {
    _authSub = _client.auth.onAuthStateChange.listen(
      (state) => _onUser(state.session?.user.id),
      onError: (Object e) => _users.addError(RuleError(_signInMessage(e))),
    );
    // Normally the listener above hears about the saved session (or the lack
    // of one) straight away. If it somehow doesn't, don't leave the sign-in
    // screen waiting forever.
    Timer(const Duration(seconds: 3), () {
      if (!_heardFromAuth) _onUser(_client.auth.currentSession?.user.id);
    });
    if (startupError != null) {
      scheduleMicrotask(() => _users.addError(RuleError(startupError)));
    }
  }

  /// Connects with the project URL and the public (publishable or anon) key.
  /// These two values are safe to ship in the app; nothing else is.
  static Future<SupabaseBackend> connect({
    required String url,
    required String publicKey,
  }) async {
    final startupError = _signInErrorInUrl();
    await Supabase.initialize(url: url, publishableKey: publicKey);
    return SupabaseBackend._(Supabase.instance.client, startupError);
  }

  /// Phones return from Google sign-in through this link. It has to be listed
  /// in Supabase under Authentication > URL Configuration > Redirect URLs.
  static const mobileRedirect = 'edu.berkeley.tagalong://login-callback';

  final SupabaseClient _client;
  final _users = StreamController<String?>.broadcast();
  final _remote = StreamController<void>.broadcast();
  late final StreamSubscription<AuthState> _authSub;
  RealtimeChannel? _channel;
  bool _heardFromAuth = false;

  String get _myId {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw RuleError('Sign in first.');
    return id;
  }

  // ---- Session ------------------------------------------------------------

  @override
  Stream<String?> get userChanges => _users.stream;

  void _onUser(String? id) {
    _heardFromAuth = true;
    if (id != null) {
      _listenForChanges();
    } else {
      _stopListening();
    }
    _users.add(id);
  }

  @override
  Future<void> signInWithGoogle({String? returnTo}) => _guard(() async {
        await _client.auth.signInWithOAuth(
          OAuthProvider.google,
          // On the web, come back to the page that was asked for (an invite
          // link, say); on phones, back into the app.
          //
          // The address always has a path, at least "/". Supabase's list of
          // allowed addresses is written like https://site/** and that
          // pattern does not match a bare https://site with nothing after
          // it. When nothing matches, Supabase sends the student to its
          // default Site URL instead, which is how sign-in on the live site
          // once ended up at localhost.
          redirectTo:
              kIsWeb ? Uri.base.origin + (returnTo ?? '/') : mobileRedirect,
          // Offer Berkeley accounts first. The database still rejects any
          // other domain; this only tidies up the Google screen.
          queryParams: const {'hd': 'berkeley.edu', 'prompt': 'select_account'},
        );
      });

  @override
  Future<void> signOut() => _guard(() => _client.auth.signOut());

  // ---- Reading ------------------------------------------------------------

  @override
  Future<Snapshot> load() => _guard(() async {
        _myId; // fail early when signed out
        // Recent and upcoming outings; older ones are not shown anywhere.
        final since = DateTime.now()
            .subtract(const Duration(days: 30))
            .toUtc()
            .toIso8601String();
        final rows = await Future.wait<dynamic>([
          _client.rpc('get_my_profile'),
          _client
              .from('profiles')
              .select('id,name,year,major,photo_path,socials')
              .limit(1000),
          _client
              .from('groups')
              .select('id,name,invite_code,group_members(user_id,role,joined_at)'),
          _client.from('friendships').select('requester_id,addressee_id,status'),
          _client.from('blocks').select('blocked_id'),
          _client
              .from('outings')
              .select('*,outing_members(user_id,status,joined_at),'
                  'outing_groups(group_id),outing_recipients(user_id)')
              .gte('starts_at', since)
              .order('starts_at')
              .limit(1000),
          _client
              .from('notifications')
              .select('id,outing_id,kind,actor_id,read_at,created_at')
              .order('created_at', ascending: false)
              .limit(50),
        ]);

        final me = rows[0];
        if (me is! Map<String, dynamic> || me['id'] == null) {
          throw RuleError(
              'We couldn\'t find your profile. Sign out and sign in again.');
        }
        return Snapshot.fromRows(
          me: me,
          profiles: rows[1] as List,
          groups: rows[2] as List,
          friendships: rows[3] as List,
          blocks: rows[4] as List,
          outings: rows[5] as List,
          notifications: rows[6] as List,
        );
      });

  @override
  Future<ProfileStats> profileStats(String userId) => _guard(() async {
        final rows = await _client
            .rpc('profile_stats', params: {'p_user_id': userId}) as List;
        if (rows.isEmpty) {
          return const ProfileStats(
              hosted: 0, joined: 0, friends: 0, mutualFriends: 0);
        }
        return ProfileStats.fromRow(rows.first as Map<String, dynamic>);
      });

  @override
  Future<List<String>> feedIds(FeedQuery q) => _guard(() async {
        final rows = await _client.rpc('feed_outings', params: {
          'p_tab': q.tab == FeedTab.explore ? 'explore' : 'friends_groups',
          'p_from': q.from?.toUtc().toIso8601String(),
          'p_to': q.to?.toUtc().toIso8601String(),
          'p_categories': q.categories.isEmpty
              ? null
              : [for (final c in q.categories) c.name],
          'p_friends_going': q.friendsGoing,
          'p_sort': q.sort == FeedSort.nearest ? 'nearest' : 'soonest',
          'p_lat': q.lat,
          'p_lng': q.lng,
          'p_past': q.time == TimeFilter.past,
        }) as List;
        return [
          for (final row in rows) (row as Map<String, dynamic>)['id'] as String,
        ];
      });

  @override
  Stream<void> get remoteChanges => _remote.stream;

  /// Realtime: the database pushes a message whenever an outing or an
  /// attendee list the student can see changes. Row-level security applies,
  /// so nothing about private outings arrives here.
  void _listenForChanges() {
    if (_channel != null) return;
    void ping(PostgresChangePayload _) => _remote.add(null);
    _channel = _client
        .channel('tagalong-changes')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'outing_members',
          callback: ping,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'outings',
          callback: ping,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          callback: ping,
        )
        .subscribe();
  }

  void _stopListening() {
    final channel = _channel;
    _channel = null;
    if (channel != null) _client.removeChannel(channel);
  }

  // ---- Profile ------------------------------------------------------------

  @override
  Future<void> updateProfile({
    required String name,
    required String year,
    required String major,
    Map<String, String>? socials,
  }) =>
      _guard(() => _client.from('profiles').update({
            'name': name.trim(),
            'year': year.isEmpty ? null : year,
            'major': major.trim(),
            'socials': ?socials,
          }).eq('id', _myId));

  /// The storage bucket profile photos live in. Each student can write only
  /// to the folder named after their own id (see the migrations).
  static const _photos = 'avatars';

  @override
  Future<void> setPhoto(
    Uint8List bytes, {
    required String contentType,
    required String extension,
    String? replacing,
  }) =>
      _guard(() async {
        // A new name every time, so no device keeps showing the old picture.
        final path =
            '$_myId/${DateTime.now().millisecondsSinceEpoch}.$extension';
        await _client.storage.from(_photos).uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(
                contentType: contentType,
                // The file never changes, so browsers may keep it.
                cacheControl: '31536000',
              ),
            );
        try {
          await _client
              .from('profiles')
              .update({'photo_path': path}).eq('id', _myId);
        } catch (_) {
          // Don't leave a file nothing points to.
          await _removeFile(path);
          rethrow;
        }
        if (replacing != null) await _removeFile(replacing);
      });

  @override
  Future<void> removePhoto(String path) => _guard(() async {
        await _client
            .from('profiles')
            .update({'photo_path': null}).eq('id', _myId);
        await _removeFile(path);
      });

  /// Tidying up, so it never fails the change it follows.
  Future<void> _removeFile(String path) async {
    try {
      await _client.storage.from(_photos).remove([path]);
    } catch (e) {
      debugPrint('Could not remove the photo file $path: $e');
    }
  }

  @override
  String photoUrl(String path) =>
      _client.storage.from(_photos).getPublicUrl(path);

  @override
  Future<void> setNotifyChannel(NotifyChannel channel) => _guard(() => _client
      .rpc('set_notify_channel', params: {'p_channel': channel.name}));

  @override
  Future<void> markNotificationsRead() => _guard(() => _client
      .from('notifications')
      .update({'read_at': DateTime.now().toUtc().toIso8601String()})
      // Row-level security limits this to your own; only the unread ones.
      .isFilter('read_at', null));

  @override
  Future<void> setPushToken(String? token) => _guard(
      () => _client.rpc('set_push_token', params: {'p_token': token ?? ''}));

  @override
  Future<void> startPhoneCheck(String phone) =>
      _invoke('verify-phone', {'action': 'start', 'phone': phone});

  @override
  Future<void> confirmPhone(String phone, String code) => _invoke(
      'verify-phone',
      {'action': 'check', 'phone': phone, 'code': code.trim(), 'opt_in': true});

  @override
  Future<void> removePhone() => _invoke('verify-phone', {'action': 'remove'});

  // ---- Outings ------------------------------------------------------------

  Map<String, dynamic> _outingParams(OutingDraft d) => {
        'p_what': d.what.trim(),
        'p_category': d.category?.name,
        'p_place_name': d.placeName.trim(),
        'p_place_address': d.placeAddress.trim(),
        'p_lat': d.lat ?? campusCenter.lat,
        'p_lng': d.lng ?? campusCenter.lng,
        'p_starts_at': d.startsAt?.toUtc().toIso8601String(),
        'p_ends_at': d.endsAt?.toUtc().toIso8601String(),
        'p_has_end_time': d.hasEndTime,
        'p_expected_size': d.expectedSize,
        'p_hard_limit': d.hardLimit,
        'p_requires_approval': d.needsApproval,
        'p_is_public': d.isPublic,
        'p_share_with_friends': d.shareWithFriends,
        'p_friend_ids': d.specificFriendIds.toList(),
        'p_group_ids': d.groupIds.toList(),
        'p_estimated_cost': d.estimatedCost,
      };

  @override
  Future<String> createOuting(OutingDraft draft) => _guard(() async {
        final id = await _client.rpc('create_outing', params: {
          ..._outingParams(draft),
          'p_repeat_days': draft.repeatDays.toList()..sort(),
        });
        return id as String;
      });

  @override
  Future<void> updateOuting(String id, OutingDraft draft,
          {required bool wholeSeries}) =>
      _guard(() => _client.rpc('update_outing', params: {
            'p_outing_id': id,
            ..._outingParams(draft),
            'p_whole_series': wholeSeries,
          }));

  @override
  Future<void> cancelOuting(String id, {required bool wholeSeries}) =>
      _guard(() => _client.rpc('cancel_outing',
          params: {'p_outing_id': id, 'p_whole_series': wholeSeries}));

  @override
  Future<void> joinOuting(String id) =>
      _guard(() => _client.rpc('join_outing', params: {'p_outing_id': id}));

  @override
  Future<void> leaveOuting(String id) =>
      _guard(() => _client.rpc('leave_outing', params: {'p_outing_id': id}));

  @override
  Future<void> respondJoinRequest(String outingId, String userId,
          {required bool accept}) =>
      _guard(() => _client.rpc('respond_join_request', params: {
            'p_outing_id': outingId,
            'p_user_id': userId,
            'p_accept': accept,
          }));

  @override
  Future<int> notifyOuting(String id) async {
    // Best effort: the outing is already posted. If the notify-outing
    // function isn't deployed yet, posting still works.
    try {
      final reply = await _client.functions
          .invoke('notify-outing', body: {'outing_id': id});
      final data = reply.data;
      // Texts the function left for the host's phone (no Twilio account).
      return data is Map
          ? (data['device_sms_pending'] as num?)?.toInt() ?? 0
          : 0;
    } catch (e) {
      debugPrint('notify-outing did not run: $e');
      return 0;
    }
  }

  @override
  Future<void> notifyRequest(String outingId) async {
    try {
      await _client.functions
          .invoke('notify-request', body: {'outing_id': outingId});
    } catch (e) {
      debugPrint('notify-request did not run: $e');
    }
  }

  @override
  Future<DeviceTexts> claimDeviceTexts(String outingId) => _guard(() async {
        final reply = await _client.rpc('claim_device_sms_targets',
            params: {'p_outing_id': outingId});
        final map = reply is Map ? reply : const {};
        return DeviceTexts(
          message: (map['message'] as String?) ?? '',
          phones: [
            for (final p in (map['phones'] as List? ?? const []))
              if (p is String) p,
          ],
        );
      });

  // ---- Places ------------------------------------------------------------

  @override
  Future<List<Place>?> searchPlaces(String query) async {
    try {
      final reply = await _client.functions
          .invoke('places-search', body: {'query': query});
      final data = reply.data;
      final found = data is Map ? data['places'] : null;
      return [
        for (final p in (found as List? ?? const []))
          if (p is Map && p['name'] is String && p['lat'] is num)
            Place(
              p['name'] as String,
              _shortAddress((p['address'] as String?) ?? ''),
              (p['lat'] as num).toDouble(),
              (p['lng'] as num).toDouble(),
            ),
      ];
    } on FunctionException catch (e) {
      // 501 is the function saying it has no Google Places key yet.
      if (e.status == 501) return null;
      debugPrint('Place search failed: $e');
      return const [];
    } catch (e) {
      debugPrint('Place search failed: $e');
      return const [];
    }
  }

  /// "2086 Center St, Berkeley, CA 94704, USA" -> "2086 Center St, Berkeley".
  static String _shortAddress(String address) => address
      .replaceFirst(RegExp(r', USA$'), '')
      .replaceFirst(RegExp(r', CA \d{5}(-\d{4})?$'), '');

  // ---- Groups -------------------------------------------------------------

  @override
  Future<String> createGroup(String name) => _guard(() async {
        final group =
            await _client.rpc('create_group', params: {'p_name': name});
        return (group as Map<String, dynamic>)['id'] as String;
      });

  @override
  Future<String> joinGroup(String code) => _guard(() async {
        final group = await _client.rpc('join_group', params: {'p_code': code});
        return (group as Map<String, dynamic>)['id'] as String;
      });

  @override
  Future<void> resetInviteCode(String groupId) => _guard(() =>
      _client.rpc('reset_invite_code', params: {'p_group_id': groupId}));

  @override
  Future<void> removeGroupMember(String groupId, String userId) =>
      _guard(() => _client.rpc('remove_group_member',
          params: {'p_group_id': groupId, 'p_user_id': userId}));

  // ---- Friends and safety -------------------------------------------------

  @override
  Future<List<FriendsOutingRow>> friendsOutings({int limit = 3}) =>
      _guard(() async {
        final rows = await _client
            .rpc('friends_outings', params: {'p_limit': limit}) as List;
        return [
          for (final row in rows.cast<Map<String, dynamic>>())
            FriendsOutingRow.fromRow(row),
        ];
      });

  @override
  Future<List<SuggestionRow>> peopleYouMayKnow({int limit = 3}) =>
      _guard(() async {
        final rows = await _client
            .rpc('people_you_may_know', params: {'p_limit': limit}) as List;
        return [
          for (final row in rows.cast<Map<String, dynamic>>())
            SuggestionRow.fromRow(row),
        ];
      });

  @override
  Future<void> sendFriendRequest(String userId) => _guard(() =>
      _client.rpc('send_friend_request', params: {'p_user_id': userId}));

  @override
  Future<void> respondFriendRequest(String userId, {required bool accept}) =>
      _guard(() => _client.rpc('respond_friend_request',
          params: {'p_user_id': userId, 'p_accept': accept}));

  @override
  Future<void> removeFriend(String userId) => _guard(
      () => _client.rpc('remove_friend', params: {'p_user_id': userId}));

  @override
  Future<void> blockUser(String userId) =>
      _guard(() => _client.rpc('block_user', params: {'p_user_id': userId}));

  @override
  Future<void> unblockUser(String userId) =>
      _guard(() => _client.rpc('unblock_user', params: {'p_user_id': userId}));

  @override
  Future<void> report({String? outingId, String? userId, required String reason}) =>
      // No .select(): reports can be written but never read back.
      _guard(() => _client.from('reports').insert({
            'outing_id': ?outingId,
            'user_id': ?userId,
            'reason': reason,
          }));

  @override
  void dispose() {
    _authSub.cancel();
    _stopListening();
    _users.close();
    _remote.close();
  }

  // ---- Errors -------------------------------------------------------------

  Future<void> _invoke(String function, Map<String, dynamic> body) =>
      _guard(() => _client.functions.invoke(function, body: body));

  /// Runs a call and turns whatever goes wrong into a [RuleError] with a
  /// sentence the app can show.
  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on RuleError {
      rethrow;
    } on PostgrestException catch (e) {
      debugPrint('Supabase said no: ${e.code} ${e.message}');
      // Our functions raise sentences meant for people. Anything else is a
      // database error the student can't act on; the detail in brackets is
      // for whoever is debugging.
      final ours = e.code == 'P0001' ||
          (e.code == '42501' && !e.message.startsWith('permission denied'));
      throw RuleError(ours
          ? e.message
          : 'That didn\'t work. Try again. (${e.code}: ${e.message})');
    } on StorageException catch (e) {
      debugPrint('Storage said no: ${e.statusCode} ${e.message}');
      final text = e.message.toLowerCase();
      throw RuleError(text.contains('size') || e.statusCode == '413'
          ? 'That photo is too large. Pick one under 2 MB.'
          : text.contains('mime')
              ? 'Pick a JPG, PNG or WebP photo.'
              : 'Couldn\'t upload that photo. Try again.');
    } on AuthException catch (e) {
      throw RuleError(_signInMessage(e));
    } on FunctionException catch (e) {
      debugPrint('Edge Function failed: $e');
      final details = e.details;
      throw RuleError(details is Map && details['error'] is String
          ? details['error'] as String
          : 'That isn\'t set up on the server yet.');
    } catch (e) {
      debugPrint('Could not reach Supabase: $e');
      throw RuleError(
          'Couldn\'t reach TagAlong. Check your connection and try again.');
    }
  }

  static String _signInMessage(Object error) {
    final text = error is AuthException ? error.message : '$error';
    // What Supabase reports when the sign-up trigger refuses an account.
    if (text.contains('Database error saving new user') ||
        text.contains('berkeley.edu')) {
      return 'Only @berkeley.edu accounts can sign in.';
    }
    return 'Sign-in didn\'t work: $text';
  }

  /// After a refused Google sign-in, the browser comes back with the reason
  /// in the address bar.
  static String? _signInErrorInUrl() {
    if (!kIsWeb) return null;
    final uri = Uri.base;
    final fragment = Uri.splitQueryString(uri.fragment);
    final description = uri.queryParameters['error_description'] ??
        fragment['error_description'];
    return description == null ? null : _signInMessage(description);
  }
}
