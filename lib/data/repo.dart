import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' hide Category;

import '../models/app_notification.dart';
import '../models/category.dart';
import '../models/group.dart';
import '../models/outing.dart';
import '../models/person.dart';
import '../models/social.dart';
import '../services/location.dart';
import '../util/format.dart';
import '../util/photo.dart';
import 'backend.dart';
import 'places.dart';
import 'rule_error.dart';
import 'seed.dart';
import 'snapshot.dart';

export 'rule_error.dart';

/// One card under "Your friends are going to…": an outing you could tag
/// along on, and which of your friends are going (the host first).
class FriendsOuting {
  const FriendsOuting({required this.outing, required this.friends});

  final Outing outing;
  final List<Person> friends;

  /// "Maya", "Maya, Devin", or "Maya +2" for three or more.
  String get names => switch (friends) {
        [] => '',
        [final one] => one.firstName,
        [final one, final two] => '${one.firstName}, ${two.firstName}',
        [final one, ...final rest] => '${one.firstName} +${rest.length}',
      };
}

/// One row under "People you may know".
class Suggestion {
  const Suggestion({required this.person, required this.reason});

  final Person person;

  /// "In 2 of your groups", "In Unit 2, Floor 4", "Also going to Boba run".
  final String reason;
}

/// What a time chip means at this moment, as a window: outings starting at
/// or after `from` and before `to`. Demo mode filters with it directly;
/// connected mode sends it to feed_outings(), so both agree.
///
///   Today         anything from now until midnight, plus what has just
///                 started (outings stay listed for 2 hours)
///   Tomorrow      all of tomorrow
///   Past          no window: see [Repo.isPast]
///   This weekend  the coming Saturday and Sunday, or what's left of them
({DateTime? from, DateTime? to}) timeWindow(TimeFilter filter, DateTime now) {
  DateTime day(int daysAhead, [int hour = 0]) =>
      DateTime(now.year, now.month, now.day + daysAhead, hour);
  switch (filter) {
    case TimeFilter.today:
      return (from: null, to: day(1));
    case TimeFilter.tomorrow:
      return (from: day(1), to: day(2));
    case TimeFilter.weekend:
      final untilSaturday = max(0, DateTime.saturday - now.weekday);
      final untilMonday = DateTime.sunday - now.weekday + 1;
      return (from: day(untilSaturday), to: day(untilMonday));
    case TimeFilter.past:
      return (from: null, to: null);
  }
}

/// All of the app's data, in one place. Screens read it with
/// `RepoScope.of(context)` and rebuild whenever it changes.
///
/// It runs in one of two modes:
///
/// * **Connected** (a [Backend] was given): data is a copy of what the
///   signed-in student may see on the server. Every change is sent to the
///   server, which checks the rules, and then the copy is reloaded. It also
///   reloads when the server reports a change and every 20 seconds.
/// * **Demo** (no backend): everything lives in memory, starting from
///   seed.dart, and the rules are checked here. Nothing is saved.
///
/// Reading is instant in both modes. Anything that changes data returns a
/// Future and throws a [RuleError] with a sentence to show if it's refused.
/// Each method is named after the database function it calls.
class Repo extends ChangeNotifier {
  Repo({
    DateTime Function()? clock,
    Random? random,
    bool seed = true,
    Backend? backend,
    LocationService? location,
  })  : _clock = clock ?? DateTime.now,
        _random = random ?? Random(),
        _backend = backend,
        location = location ?? LocationService() {
    if (backend != null) {
      restoring = true;
      _userSub = backend.userChanges.listen(_onUser, onError: _onSignInError);
      _remoteSub = backend.remoteChanges.listen((_) => _refreshSoon());
    } else if (seed) {
      seedDemoData(this);
    }
  }

  final DateTime Function() _clock;
  final Random _random;
  final Backend? _backend;
  DateTime get now => _clock();

  /// True when there is no server: demo data, nothing saved.
  bool get isDemo => _backend == null;

  /// Where distances are measured from: the middle of campus until
  /// [useMyLocation] succeeds.
  final LocationService location;

  /// Switches distances and the Nearest sort to the student's real position
  /// (F4). [ask] says whether the "Allow location?" prompt may be shown;
  /// without it this only works if permission was given before. Returns
  /// false when the position isn't available, and Sproul Plaza stays in use.
  Future<bool> useMyLocation({required bool ask}) async {
    final wasReal = location.isReal;
    final before = location.current;
    final ok = await location.locate(ask: ask);
    final moved = location.current.lat != before.lat ||
        location.current.lng != before.lng;
    if (moved) {
      // "Nearest first" from a new spot is a new question for the server.
      _feedKey = null;
    }
    // Cards show distances and the feed may be sorted by them.
    if (moved || ok != wasReal) notifyListeners();
    return ok;
  }

  // ---- Tables -------------------------------------------------------------

  final Map<String, Person> people = {};
  final Map<String, Group> groups = {};
  final List<Outing> outings = [];
  final Map<String, Set<String>> _friends = {};

  /// Pending friend requests as (from, to).
  final Set<(String, String)> _requests = {};
  final Set<String> blockedIds = {};
  final List<String> reports = [];

  /// Alerts. Connected: your own, from the server. Demo: everyone's, made
  /// here when an outing is shared or cancelled.
  final List<AppNotification> _notifications = [];

  /// Profile numbers counted by the server, by person. Connected mode only.
  final Map<String, ProfileStats> _stats = {};
  int _nextId = 1;

  String newId(String prefix) => '$prefix${_nextId++}';

  // ---- Session (F1, F11) --------------------------------------------------

  /// Fires when sign-in or onboarding state changes. The router listens.
  final session = ValueNotifier<int>(0);

  // _meId is kept after sign-out so screens that are still closing can
  // finish drawing; _signedIn is what says whether anyone is signed in.
  String? _meId;
  bool _signedIn = false;
  final Set<String> _onboardedIds = {};
  NotifyChannel notifyChannel = NotifyChannel.app;
  String? phone;
  bool phoneVerified = false;

  /// Connected mode: waiting to hear whether a saved session exists.
  bool restoring = false;

  /// Connected mode: signed in with Google, loading the first copy of data.
  bool loading = false;

  /// Why the last sign-in attempt failed, for the sign-in screen.
  String? signInError;

  /// Where to go after sign-in (an invite link opened while signed out).
  String? pendingLocation;

  /// "Who sees it" defaults to the host's last choice.
  OutingDraft lastVisibility = OutingDraft();

  bool get signedIn => _signedIn;
  bool get onboarded =>
      signedIn &&
      (isDemo ? _onboardedIds.contains(_meId) : me.year.isNotEmpty);
  Person get me => person(_meId!);
  String get meId => _meId!;

  /// Demo mode's stand-in for Google sign-in. Only @berkeley.edu gets in.
  void signIn(String email) {
    assert(isDemo, 'Connected mode signs in with signInWithGoogle()');
    final address = email.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9._%+-]+@berkeley\.edu$').hasMatch(address)) {
      throw RuleError('Only @berkeley.edu accounts can sign in.');
    }
    final existing = people.values.where((p) => p.email == address);
    if (existing.isNotEmpty) {
      _meId = existing.first.id;
    } else {
      final handle = address.split('@').first;
      final name = handle
          .split(RegExp(r'[._]'))
          .where((part) => part.isNotEmpty)
          .map((part) => part[0].toUpperCase() + part.substring(1))
          .join(' ');
      final person = Person(id: newId('u'), name: name, email: address);
      people[person.id] = person;
      _meId = person.id;
    }
    _signedIn = true;
    _changed(sessionChanged: true);
  }

  /// Demo mode: signs straight in as the demo student, skipping onboarding.
  void signInAsDemoUser() {
    assert(isDemo);
    _meId = demoUserId;
    _signedIn = true;
    _onboardedIds.add(demoUserId);
    _changed(sessionChanged: true);
  }

  /// Opens Google sign-in. The page (or app) comes back signed in, and
  /// [_onUser] takes it from there. Non-Berkeley accounts are refused by the
  /// database and come back as [signInError].
  Future<void> signInWithGoogle() async {
    signInError = null;
    notifyListeners();
    await _backend!.signInWithGoogle(returnTo: pendingLocation);
  }

  Future<void> signOut() async {
    final b = _backend;
    if (b != null) {
      // Stop phone notifications for this account on this device first.
      try {
        await b.setPushToken(null);
      } on RuleError catch (e) {
        debugPrint('Could not clear the push token: ${e.message}');
      }
      await b.signOut(); // _onUser(null) follows
      return;
    }
    _signedIn = false;
    notifyChannel = NotifyChannel.app;
    phone = null;
    phoneVerified = false;
    _changed(sessionChanged: true);
  }

  Future<void> completeOnboarding({
    required String name,
    required String year,
    required String major,
  }) async {
    await updateProfile(name: name, year: year, major: major);
    _onboardedIds.add(meId);
    _changed(sessionChanged: true);
  }

  /// profiles update. Row-level security limits it to your own row.
  ///
  /// [socials] is what was typed for each network; a blank one is left off
  /// the profile. Null leaves the handles as they are (profile setup).
  Future<void> updateProfile({
    required String name,
    required String year,
    required String major,
    Map<SocialNetwork, String>? socials,
  }) async {
    if (name.trim().isEmpty) throw RuleError('Add your name.');
    final handles = socials == null ? null : cleanSocials(socials);
    if (!isDemo) {
      await _send((b) => b.updateProfile(
            name: name,
            year: year,
            major: major,
            socials: handles == null ? null : socialsToJson(handles),
          ));
      return;
    }
    me
      ..name = name.trim()
      ..year = year
      ..major = major.trim();
    if (handles != null) me.socials = handles;
    _changed();
  }

  /// Turns what was typed into handles: "@maya.r" and a pasted profile link
  /// both become "maya.r", and blank fields are dropped. Says which one is
  /// wrong when it can't be a handle.
  static Map<SocialNetwork, String> cleanSocials(
      Map<SocialNetwork, String> typed) {
    final result = <SocialNetwork, String>{};
    for (final network in SocialNetwork.values) {
      final text = (typed[network] ?? '').trim();
      if (text.isEmpty) continue;
      final value = network.valueFrom(text);
      if (value == null) {
        throw RuleError(network == SocialNetwork.other
            ? 'Keep "Other" under 100 characters.'
            : 'That ${network.label} handle doesn\'t look right. Use just '
                'the username: letters, numbers, dots, dashes and '
                'underscores.');
      }
      result[network] = value;
    }
    return result;
  }

  /// Where a person's photo is fetched from. Null when they have none (or
  /// in demo mode, where a picked photo is kept on the [Person] itself).
  String? photoUrl(Person person) {
    final path = person.photoPath;
    return path == null ? null : _backend?.photoUrl(path);
  }

  /// Puts [bytes] up as your profile photo. JPG, PNG or WebP, up to 2 MB.
  Future<void> setPhoto(Uint8List bytes) async {
    final type = photoType(bytes);
    if (type == null) throw RuleError('Pick a JPG, PNG or WebP photo.');
    if (bytes.length > maxPhotoBytes) {
      throw RuleError('That photo is too large. Pick one under 2 MB.');
    }
    if (isDemo) {
      me.photoBytes = bytes;
      _changed();
      return;
    }
    final before = me.photoPath;
    await _send((b) => b.setPhoto(
          bytes,
          contentType: type.mime,
          extension: type.extension,
          replacing: before,
        ));
  }

  /// Takes your photo down; your initials are shown again.
  Future<void> removePhoto() async {
    if (isDemo) {
      me.photoBytes = null;
      _changed();
      return;
    }
    final path = me.photoPath;
    if (path == null) return;
    await _send((b) => b.removePhoto(path));
  }

  /// Whether you have a photo up.
  bool get hasPhoto => me.photoPath != null || me.photoBytes != null;

  /// verify-phone, step 1: texts a one-time code to the number.
  Future<void> startPhoneCheck(String number) async {
    if (number.replaceAll(RegExp(r'\D'), '').length < 10) {
      throw RuleError('Enter a 10-digit phone number.');
    }
    await _backend?.startPhoneCheck(number);
  }

  /// verify-phone, step 2: confirms the code and saves the number.
  /// In demo mode nothing is texted, so any 6-digit code passes.
  Future<void> verifyPhone(String number, String code) async {
    final digits = number.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) throw RuleError('Enter a 10-digit phone number.');
    if (!RegExp(r'^\d{6}$').hasMatch(code.trim())) {
      throw RuleError('Enter the 6-digit code.');
    }
    if (!isDemo) {
      await _send((b) => b.confirmPhone(number, code));
      return;
    }
    phone = digits;
    phoneVerified = true;
    _changed();
  }

  Future<void> removePhone() async {
    if (!isDemo) {
      await _send((b) => b.removePhone());
      return;
    }
    phone = null;
    phoneVerified = false;
    notifyChannel = NotifyChannel.app;
    _changed();
  }

  /// set_notify_channel. Text and call need a confirmed phone number.
  Future<void> setNotifyChannel(NotifyChannel channel) async {
    if (channel != NotifyChannel.app && !phoneVerified) {
      throw RuleError('Confirm a phone number first.');
    }
    if (!isDemo) {
      await _send((b) => b.setNotifyChannel(channel));
      return;
    }
    notifyChannel = channel;
    _changed();
  }

  // ---- Staying in step with the server (connected mode) -------------------

  StreamSubscription<String?>? _userSub;
  StreamSubscription<void>? _remoteSub;
  Timer? _poll;
  Timer? _debounce;
  Future<void>? _refreshing;
  bool _refreshAgain = false;
  String? _loadingUserId;

  /// Someone signed in or out (or a saved session was found at startup).
  Future<void> _onUser(String? userId) async {
    restoring = false;
    if (userId == null) {
      _stopPolling();
      _debounce?.cancel();
      // Other people's phone numbers don't outlive the session.
      _textsWaiting.clear();
      _claimedTexts.clear();
      _stats.clear();
      _friendsOutingRows = null;
      _suggestionRows = null;
      _friendsListsStale = true;
      final wasSignedIn = _signedIn;
      _signedIn = false;
      loading = false;
      _loadingUserId = null;
      _changed(sessionChanged: wasSignedIn);
      return;
    }
    // The same person again: just their session being renewed.
    if (userId == _loadingUserId || (_signedIn && userId == _meId)) return;

    _loadingUserId = userId;
    loading = true;
    signInError = null;
    notifyListeners();
    try {
      _apply(await _backend!.load());
      _signedIn = true;
      _startPolling();
    } on RuleError catch (e) {
      signInError = e.message;
    } finally {
      loading = false;
      _loadingUserId = null;
      _changed(sessionChanged: true);
    }
  }

  void _onSignInError(Object error) {
    restoring = false;
    loading = false;
    signInError =
        error is RuleError ? error.message : 'Sign-in didn\'t work. Try again.';
    notifyListeners();
  }

  /// Replaces the local copy with what the server just returned.
  void _apply(Snapshot s) {
    _meId = s.me.id;
    people
      ..clear()
      ..addAll(s.people);
    groups
      ..clear()
      ..addAll(s.groups);
    outings
      ..clear()
      ..addAll(s.outings);
    _friends.clear();
    for (final id in s.friendIds) {
      addFriendship(s.me.id, id);
    }
    _requests
      ..clear()
      ..addAll([
        for (final id in s.incomingRequestIds) (id, s.me.id),
        for (final id in s.sentRequestIds) (s.me.id, id),
      ]);
    blockedIds
      ..clear()
      ..addAll(s.blockedIds);
    _notifications
      ..clear()
      ..addAll(s.notifications);
    notifyChannel = s.notifyChannel;
    phone = s.phone;
    phoneVerified = s.phoneVerified;
    // The data changed, so the feed's last answer is out of date. The next
    // time a screen asks for the feed, the server is asked again. The same
    // goes for the Friends page's two lists.
    _feedKey = null;
    _friendsListsStale = true;

    // "3 mutual friends" under each request needs the server's count.
    for (final id in {...s.incomingRequestIds, ...s.sentRequestIds}) {
      if (!_stats.containsKey(id)) unawaited(loadStats(id));
    }
  }

  /// Reloads everything from the server. Overlapping calls share one reload.
  Future<void> refresh() {
    if (isDemo || !_signedIn) return Future.value();
    if (_refreshing != null) {
      _refreshAgain = true;
      return _refreshing!;
    }
    return _refreshing = _reload().whenComplete(() => _refreshing = null);
  }

  Future<void> _reload() async {
    do {
      _refreshAgain = false;
      final snapshot = await _backend!.load();
      if (!_signedIn) return; // signed out while it was loading
      _apply(snapshot);
      _changed();
    } while (_refreshAgain);
  }

  /// A background reload: if it fails, the next one will catch up.
  void _refreshQuietly() {
    refresh().catchError((Object e) => debugPrint('Reload failed: $e'));
  }

  /// Safety net under Realtime: also reload every 20 seconds.
  void _startPolling() {
    _poll?.cancel();
    _poll =
        Timer.periodic(const Duration(seconds: 20), (_) => _refreshQuietly());
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  /// The app left the screen: on a phone, the home screen or another app;
  /// on the web, another tab. Phones cut off the network for apps in the
  /// background, so the 20-second reload would only fail there. It stops
  /// until the app is back.
  void appHidden() => _stopPolling();

  /// The app is on screen again. Reload now, so what you see (the bell
  /// included) isn't up to 20 seconds old, and start the regular reload
  /// again. Safe to call more than once.
  void appShown() {
    if (isDemo || !_signedIn || _poll != null) return;
    _startPolling();
    refresh().catchError((Object e) {
      // A phone's network can take a moment to come back. Try once more.
      debugPrint('Reload failed, trying again shortly: $e');
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 2), _refreshQuietly);
    });
  }

  /// The server reported a change. Several often arrive together, so wait a
  /// moment and reload once.
  void _refreshSoon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _refreshQuietly);
  }

  /// Sends a change to the server, then reloads so every screen shows the
  /// result.
  Future<T> _send<T>(Future<T> Function(Backend b) change) async {
    final result = await change(_backend!);
    await _reloadAfterChange();
    return result;
  }

  Future<void> _reloadAfterChange() async {
    await refresh();
    for (final id in _stats.keys.toList()) {
      unawaited(loadStats(id));
    }
  }

  /// Like [_send], for a tap that should show its result at once (accept,
  /// decline, add a friend, tag along): [apply] changes the app's own copy
  /// straight away, then the server is told. If it says no, or can't be
  /// reached, [undo] puts things back and the reason goes on to the screen.
  Future<void> _sendShowingAtOnce({
    required void Function() apply,
    required void Function() undo,
    required Future<void> Function(Backend b) send,
  }) async {
    apply();
    notifyListeners();
    try {
      await send(_backend!);
    } on RuleError {
      undo();
      notifyListeners();
      rethrow;
    }
    // Then the server's version replaces the guess, as after any change.
    await _reloadAfterChange();
  }

  /// profile_stats(): asks the server for a person's hosted, joined, friend
  /// and mutual-friend counts, which cover outings you can't see. Screens
  /// call this when a profile or outing opens. Does nothing in demo mode.
  Future<void> loadStats(String id) async {
    final b = _backend;
    if (b == null) return;
    try {
      _stats[id] = await b.profileStats(id);
      notifyListeners();
    } on RuleError catch (e) {
      debugPrint('Could not load profile numbers: ${e.message}');
    }
  }

  @override
  void dispose() {
    _userSub?.cancel();
    _remoteSub?.cancel();
    _poll?.cancel();
    _debounce?.cancel();
    _backend?.dispose();
    session.dispose();
    super.dispose();
  }

  // ---- People and friends (F7, F10) --------------------------------------

  Person person(String id) => people[id] ?? Person(id: id, name: 'Student');

  Set<String> friendIdsOf(String id) => _friends[id] ?? const {};
  bool areFriends(String a, String b) => friendIdsOf(a).contains(b);

  List<Person> get myFriends => _sortedPeople(friendIdsOf(meId));
  List<Person> get incomingRequests => _sortedPeople(
      _requests.where((r) => r.$2 == meId).map((r) => r.$1));
  List<Person> get sentRequests => _sortedPeople(
      _requests.where((r) => r.$1 == meId).map((r) => r.$2));

  List<Person> _sortedPeople(Iterable<String> ids) =>
      ids.map(person).toList()..sort((a, b) => a.name.compareTo(b.name));

  /// friend_status()
  FriendStatus friendStatus(String id) {
    if (id == meId) return FriendStatus.self;
    if (areFriends(meId, id)) return FriendStatus.friends;
    if (_requests.contains((meId, id))) return FriendStatus.requested;
    if (_requests.contains((id, meId))) return FriendStatus.incoming;
    return FriendStatus.none;
  }

  /// mutual_friend_count()
  int mutualFriendCount(String id) =>
      _stats[id]?.mutualFriends ??
      friendIdsOf(meId).intersection(friendIdsOf(id)).length;

  int friendCount(String id) =>
      _stats[id]?.friends ?? friendIdsOf(id).length;

  /// Students whose name matches, minus yourself and anyone you blocked.
  List<Person> searchPeople(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    return people.values
        .where((p) =>
            p.id != meId &&
            !blockedIds.contains(p.id) &&
            p.name.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  // ---- The Friends page ---------------------------------------------------

  List<FriendsOutingRow>? _friendsOutingRows;
  List<SuggestionRow>? _suggestionRows;
  bool _friendsListsStale = true;
  bool _askingForFriendsLists = false;

  /// How many outings and people the Friends page's two lists hold.
  static const friendsListLength = 3;

  /// Asks the server for the two lists when the data has changed since the
  /// last answer. Called from the getters below, so only a screen that
  /// shows them causes the questions.
  void _askForFriendsLists() {
    final b = _backend;
    if (b == null || !_signedIn) return;
    if (!_friendsListsStale || _askingForFriendsLists) return;
    _friendsListsStale = false;
    _askingForFriendsLists = true;
    unawaited(() async {
      try {
        final answers = await Future.wait<List<Object>>([
          b.friendsOutings(limit: friendsListLength),
          b.peopleYouMayKnow(limit: friendsListLength),
        ]);
        _friendsOutingRows = answers[0].cast<FriendsOutingRow>();
        _suggestionRows = answers[1].cast<SuggestionRow>();
        if (_signedIn) notifyListeners();
      } on RuleError catch (e) {
        // The lists stay as they were; the next reload asks again.
        debugPrint('Could not load the Friends page lists: ${e.message}');
      } finally {
        _askingForFriendsLists = false;
      }
    }());
  }

  /// Something you could still tag along on: it hasn't started, has room,
  /// and you aren't going or waiting for an answer.
  bool _couldTagAlong(Outing o) =>
      !o.cancelled &&
      o.startsAt.isAfter(now) &&
      !o.isFull &&
      !o.memberIds.contains(meId) &&
      !o.requestedIds.contains(meId);

  /// "Your friends are going to…": the next few outings a friend is going
  /// to and you aren't, soonest first.
  ///
  /// Connected: friends_outings() chooses and orders them. Each is then
  /// checked against the app's own copy, so one you just tagged along on
  /// leaves the list at once.
  List<FriendsOuting> get friendsOutings {
    final result = <FriendsOuting>[];
    if (isDemo) {
      final upcoming = outings.where((o) => canSee(o) && _couldTagAlong(o))
          .toList()
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
      for (final o in upcoming) {
        final friends = [
          for (final id in o.memberIds)
            if (areFriends(meId, id)) person(id),
        ];
        if (friends.isNotEmpty) {
          result.add(FriendsOuting(outing: o, friends: friends));
        }
      }
    } else {
      _askForFriendsLists();
      for (final row in _friendsOutingRows ?? const <FriendsOutingRow>[]) {
        final o = outing(row.outingId);
        if (o == null || !_couldTagAlong(o)) continue;
        final friends = [
          for (final id in row.friendIds)
            if (areFriends(meId, id)) person(id),
        ];
        if (friends.isNotEmpty) {
          result.add(FriendsOuting(outing: o, friends: friends));
        }
      }
    }
    return result.take(friendsListLength).toList();
  }

  /// "People you may know": students who share a group or an upcoming
  /// outing with you, most in common first. Never a friend, someone with a
  /// request waiting either way, or someone blocked.
  List<Suggestion> get suggestions {
    final List<SuggestionRow> rows;
    if (isDemo) {
      rows = _localSuggestions();
    } else {
      _askForFriendsLists();
      rows = _suggestionRows ?? const [];
    }
    return [
      for (final row in rows)
        // Checked again here, so someone you just added leaves at once.
        if (people[row.userId] case final p?
            when friendStatus(p.id) == FriendStatus.none &&
                !blockedIds.contains(p.id))
          Suggestion(person: p, reason: row.reason),
    ].take(friendsListLength).toList();
  }

  /// Demo mode's people_you_may_know().
  List<SuggestionRow> _localSuggestions() {
    final mine = myGroups;
    final goingTo = outings
        .where((o) =>
            !o.cancelled &&
            o.startsAt.isAfter(now) &&
            o.memberIds.contains(meId))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final rows = <SuggestionRow>[];
    for (final p in people.values) {
      if (p.id == meId || friendStatus(p.id) != FriendStatus.none) continue;
      if (blockedIds.contains(p.id)) continue;
      final shared = [
        for (final g in mine)
          if (g.hasMember(p.id)) g.name,
      ]..sort();
      final together =
          goingTo.where((o) => o.memberIds.contains(p.id)).firstOrNull;
      if (shared.isEmpty && together == null) continue;
      rows.add(SuggestionRow(
        userId: p.id,
        sharedGroups: shared.length,
        groupName: shared.firstOrNull,
        outingWhat: together?.what,
      ));
    }
    int rank(SuggestionRow r) => r.outingWhat == null ? 1 : 0;
    return rows
      ..sort((a, b) {
        if (a.sharedGroups != b.sharedGroups) {
          return b.sharedGroups.compareTo(a.sharedGroups);
        }
        if (rank(a) != rank(b)) return rank(a).compareTo(rank(b));
        return person(a.userId).name.compareTo(person(b.userId).name);
      });
  }

  /// What a friend is up to, under their name on the Friends page: the next
  /// outing they are going to (of the ones you can see), or "No plans yet".
  String friendStatusLine(String id) {
    final next = outings
        .where((o) =>
            !o.cancelled &&
            o.startsAt.isAfter(now) &&
            o.memberIds.contains(id) &&
            canSee(o))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return next.isEmpty ? 'No plans yet' : 'Going to ${next.first.what}';
  }

  /// Under someone who asked to be your friend: what you have in common
  /// ("2 mutual friends · Unit 2, Floor 4"), or failing that, year and
  /// major.
  String requestContext(String id) {
    final mutual = mutualFriendCount(id);
    final shared = myGroups.where((g) => g.hasMember(id));
    final together = outings
        .where((o) =>
            !o.cancelled &&
            o.startsAt.isAfter(now) &&
            o.memberIds.contains(id) &&
            o.memberIds.contains(meId))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final parts = [
      if (mutual > 0) plural(mutual, 'mutual friend'),
      if (shared.isNotEmpty)
        shared.first.name
      else if (together.isNotEmpty)
        'Also going to ${together.first.what}',
    ];
    if (parts.isNotEmpty) return parts.join(' · ');
    final p = person(id);
    return p.yearAndMajor.isEmpty ? 'Berkeley student' : p.yearAndMajor;
  }

  /// The grey line under a person's name in lists.
  String personSubtitle(String id) {
    final status = friendStatus(id);
    if (status == FriendStatus.friends) {
      final weekEnd = now.add(const Duration(days: 7));
      final going = outings
          .where((o) =>
              !o.cancelled &&
              o.memberIds.contains(id) &&
              o.startsAt.isAfter(now) &&
              o.startsAt.isBefore(weekEnd) &&
              canSee(o))
          .length;
      if (going > 0) return 'Going to ${plural(going, 'outing')} this week';
    } else {
      final mutual = mutualFriendCount(id);
      if (mutual > 0) return plural(mutual, 'mutual friend');
    }
    final shared = myGroups.where((g) => g.hasMember(id));
    if (shared.isNotEmpty) return shared.first.name;
    final p = person(id);
    return p.yearAndMajor.isEmpty ? 'Berkeley student' : p.yearAndMajor;
  }

  /// send_friend_request(). At most 20 pending sent requests.
  Future<void> sendFriendRequest(String id) async {
    if (!isDemo) {
      var added = false;
      await _sendShowingAtOnce(
        apply: () => added = friendStatus(id) == FriendStatus.none &&
            _requests.add((meId, id)),
        undo: () {
          if (added) _requests.remove((meId, id));
        },
        send: (b) => b.sendFriendRequest(id),
      );
      return;
    }
    if (friendStatus(id) != FriendStatus.none) return;
    if (blockedIds.contains(id)) throw RuleError('You blocked this person.');
    if (sentRequests.length >= 20) {
      throw RuleError('You have 20 pending requests. Wait for some replies.');
    }
    _requests.add((meId, id));
    _changed();
  }

  /// respond_friend_request(false) on a request you sent.
  Future<void> cancelFriendRequest(String id) async {
    if (!isDemo) {
      await _send((b) => b.respondFriendRequest(id, accept: false));
      return;
    }
    _requests.remove((meId, id));
    _changed();
  }

  /// respond_friend_request(). Only the recipient can accept.
  Future<void> respondFriendRequest(String fromId,
      {required bool accept}) async {
    if (!isDemo) {
      var waiting = false;
      await _sendShowingAtOnce(
        apply: () {
          waiting = _requests.remove((fromId, meId));
          if (waiting && accept) addFriendship(meId, fromId);
        },
        undo: () {
          if (!waiting) return;
          _requests.add((fromId, meId));
          if (accept) {
            _friends[meId]?.remove(fromId);
            _friends[fromId]?.remove(meId);
          }
        },
        send: (b) => b.respondFriendRequest(fromId, accept: accept),
      );
      return;
    }
    if (!_requests.remove((fromId, meId))) return;
    if (accept) addFriendship(meId, fromId);
    _changed();
  }

  /// remove_friend()
  Future<void> removeFriend(String id) async {
    if (!isDemo) {
      await _send((b) => b.removeFriend(id));
      return;
    }
    _friends[meId]?.remove(id);
    _friends[id]?.remove(meId);
    _changed();
  }

  /// block_user(). Also removes the friendship and pending requests.
  Future<void> blockUser(String id) async {
    if (!isDemo) {
      await _send((b) => b.blockUser(id));
      return;
    }
    blockedIds.add(id);
    _friends[meId]?.remove(id);
    _friends[id]?.remove(meId);
    _requests.remove((meId, id));
    _requests.remove((id, meId));
    _changed();
  }

  Future<void> unblockUser(String id) async {
    if (!isDemo) {
      await _send((b) => b.unblockUser(id));
      return;
    }
    blockedIds.remove(id);
    _changed();
  }

  /// reports insert
  Future<void> report({
    String? outingId,
    String? userId,
    required String reason,
  }) async {
    if (!isDemo) {
      await _backend!.report(outingId: outingId, userId: userId, reason: reason);
      return;
    }
    reports.add('${outingId ?? userId}: $reason');
  }

  // ---- Free-mode texting (F12) --------------------------------------------
  // With no texting account on the server, people who chose text messages
  // are texted from the host's own phone instead. Kept for this visit only.

  final Map<String, int> _textsWaiting = {};
  final Map<String, DeviceTexts> _claimedTexts = {};

  /// Sends the alerts for a new outing and notes any texts left for the
  /// host's phone.
  Future<void> _alert(Backend b, String outingId) async {
    final waiting = await b.notifyOuting(outingId);
    if (waiting > 0 && _signedIn) {
      _textsWaiting[outingId] = waiting;
      notifyListeners();
    }
  }

  /// How many invited people are waiting for a text that only your phone
  /// can send. The outing page offers to open Messages while this isn't 0.
  int textsWaitingFor(String outingId) => _textsWaiting[outingId] ?? 0;

  /// The invitation and the numbers to send it to. The server hands the
  /// numbers out once, so they are remembered here in case Messages has to
  /// be opened a second time.
  Future<DeviceTexts> claimDeviceTexts(String outingId) async {
    final b = _backend;
    if (b == null) return const DeviceTexts(message: '', phones: []);
    return _claimedTexts[outingId] ??= await b.claimDeviceTexts(outingId);
  }

  /// The host is done with the "send texts" card.
  void dismissDeviceTexts(String outingId) {
    _textsWaiting.remove(outingId);
    _claimedTexts.remove(outingId);
    notifyListeners();
  }

  // ---- Places (F2) --------------------------------------------------------

  bool _placeSearchOff = false;

  /// Real places for the "Where" field, from Google Places through the
  /// places-search function. The form shows the built-in Berkeley list
  /// ([suggestPlaces]) straight away and swaps this answer in when it
  /// arrives. Null means there is nothing better than the built-in list:
  /// demo mode, no match, or place search isn't set up on the server.
  Future<List<Place>?> searchPlaces(String query) async {
    final b = _backend;
    final q = query.trim();
    if (b == null || _placeSearchOff || q.length < 2) return null;
    final found = await b.searchPlaces(q);
    if (found == null) {
      // Not set up. Don't ask again on every keystroke.
      _placeSearchOff = true;
      return null;
    }
    return found.isEmpty ? null : found;
  }

  // ---- Notifications (F12) ------------------------------------------------

  /// Your inbox, newest first: outings shared with you, outings you joined
  /// that were cancelled, and answers to your requests to join. People
  /// asking to join your own outings aren't in this list; they are
  /// [joinRequestsForMe], which shows who is still waiting.
  List<AppNotification> get notifications => _notifications
      .where((n) =>
          n.userId == meId &&
          n.kind != NotificationKind.joinRequest &&
          outing(n.outingId) != null)
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  int get unreadNotificationCount =>
      notifications.where((n) => n.unread).length;

  /// People waiting for your answer on outings you host (F9), soonest
  /// outing first.
  List<({Outing outing, String userId})> get joinRequestsForMe {
    final mine = outings
        .where((o) =>
            o.hostId == meId &&
            !o.cancelled &&
            isUpcoming(o) &&
            o.requestedIds.isNotEmpty)
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return [
      for (final o in mine)
        for (final id in o.requestedIds) (outing: o, userId: id),
    ];
  }

  /// Lights the bell on the feed: something unread in the inbox, or someone
  /// waiting for your answer.
  bool get hasNews =>
      unreadNotificationCount > 0 || joinRequestsForMe.isNotEmpty;

  /// Marks your notifications as read (opening the inbox does this).
  Future<void> markNotificationsRead() async {
    if (unreadNotificationCount == 0) return;
    if (!isDemo) {
      await _send((b) => b.markNotificationsRead());
      return;
    }
    for (final n in notifications) {
      n.readAt ??= now;
    }
    _changed();
  }

  /// Connected mode: where to send this student's phone notifications.
  Future<void> setPushToken(String? token) async {
    await _backend?.setPushToken(token);
  }

  /// Demo mode's version of the request notifications the database writes:
  /// one per person, outing and kind, which comes back as new each time.
  void _notifyAgain(Outing o, NotificationKind kind,
      {required String to, required String from}) {
    _notifications.removeWhere(
        (n) => n.userId == to && n.outingId == o.id && n.kind == kind);
    _notifications.add(AppNotification(
      id: newId('n'),
      userId: to,
      outingId: o.id,
      kind: kind,
      actorId: from,
      createdAt: now,
    ));
  }

  /// Demo mode's stand-in for the notify-outing function.
  void _notify(Outing o, NotificationKind kind, Iterable<String> userIds) {
    for (final userId in userIds) {
      final exists = _notifications.any((n) =>
          n.userId == userId && n.outingId == o.id && n.kind == kind);
      if (exists) continue; // one per person per outing
      _notifications.add(AppNotification(
        id: newId('n'),
        userId: userId,
        outingId: o.id,
        kind: kind,
        createdAt: now,
      ));
    }
  }

  // ---- Groups (F6) --------------------------------------------------------

  Group? group(String id) => groups[id];

  List<Group> get myGroups =>
      groups.values.where((g) => g.hasMember(meId)).toList();

  Group _loadedGroup(String id) =>
      groups[id] ??
      (throw RuleError('That worked, but the group hasn\'t loaded yet.'));

  /// create_group(). The creator becomes its admin.
  Future<Group> createGroup(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw RuleError('Give the group a name.');
    if (!isDemo) {
      return _loadedGroup(await _send((b) => b.createGroup(trimmed)));
    }
    final g = Group(
      id: newId('g'),
      name: trimmed,
      inviteCode: _newInviteCode(),
      adminIds: {meId},
      memberIds: [meId],
    );
    groups[g.id] = g;
    _changed();
    return g;
  }

  /// join_group(). Works with the 6-character code or an invite link.
  Future<Group> joinGroup(String code) async {
    if (!isDemo) {
      return _loadedGroup(await _send((b) => b.joinGroup(code)));
    }
    final wanted = code.trim().toUpperCase();
    final match = groups.values.where((g) => g.inviteCode == wanted);
    if (match.isEmpty) throw RuleError('No group has that code.');
    final g = match.first;
    if (!g.hasMember(meId)) {
      g.memberIds.add(meId);
      _changed();
    }
    return g;
  }

  /// reset_invite_code(). Admins only.
  Future<void> resetInviteCode(String groupId) async {
    if (!isDemo) {
      await _send((b) => b.resetInviteCode(groupId));
      return;
    }
    final g = groups[groupId]!;
    if (!g.isAdmin(meId)) throw RuleError('Only admins can reset the code.');
    g.inviteCode = _newInviteCode();
    _changed();
  }

  /// remove_group_member(). Admins remove others; anyone can leave.
  /// Outings a person already joined stay theirs.
  Future<void> removeGroupMember(String groupId, String userId) async {
    if (!isDemo) {
      await _send((b) => b.removeGroupMember(groupId, userId));
      return;
    }
    final g = groups[groupId]!;
    if (userId != meId && !g.isAdmin(meId)) {
      throw RuleError('Only admins can remove members.');
    }
    g.memberIds.remove(userId);
    g.adminIds.remove(userId);
    if (g.memberIds.isEmpty) {
      groups.remove(g.id);
    } else if (g.adminIds.isEmpty) {
      g.adminIds.add(g.memberIds.first);
    }
    _changed();
  }

  Future<void> leaveGroup(String groupId) => removeGroupMember(groupId, meId);

  String _newInviteCode() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    while (true) {
      final code = List.generate(
        6,
        (_) => alphabet[_random.nextInt(alphabet.length)],
      ).join();
      if (groups.values.every((g) => g.inviteCode != code)) return code;
    }
  }

  // ---- Outings: reading (F4, F5) -----------------------------------------

  Outing? outing(String id) {
    for (final o in outings) {
      if (o.id == id) return o;
    }
    return null;
  }

  /// The visibility rule. An outing is returned only if it is public, you
  /// host it, you already joined it, you are in one of its groups, you are
  /// one of its specific friends, or it is shared with all friends and the
  /// host is your friend.
  ///
  /// When connected, the database has already applied this rule (see
  /// private.can_see_outing in supabase/migrations), so everything in the
  /// local copy is visible by definition.
  bool canSee(Outing o) {
    if (!isDemo) return true;
    if (o.hostId == meId) return true;
    if (blockedIds.contains(o.hostId)) return false;
    if (o.isPublic) return true;
    if (o.memberIds.contains(meId)) return true;
    if (o.specificFriendIds.contains(meId)) return true;
    if (o.shareWithFriends && areFriends(meId, o.hostId)) return true;
    return o.groupIds.any((id) => groups[id]?.hasMember(meId) ?? false);
  }

  /// Still listed and joinable: until 2 hours after it starts, or until it
  /// ends if that is later (a three-day trip is listed for three days).
  bool isUpcoming(Outing o) => !o.cancelled && o.listedUntil.isAfter(now);

  /// What the "Past" chip shows: over, and no longer in the feed. (Every
  /// outing that isn't cancelled is in exactly one of the two.)
  bool isPast(Outing o) => !o.cancelled && !o.listedUntil.isAfter(now);

  /// It is over: its end has passed, or it gave no end and has started.
  /// These cards are dimmed. (An outing with an end that is still going on
  /// has started but isn't over.)
  bool isOver(Outing o) => !(o.endsAt ?? o.startsAt).isAfter(now);

  /// It has started, or is over. These go to the end of every list, after
  /// everything still to come. (The feed keeps a started outing for 2
  /// hours; a profile keeps the ones that are over.)
  bool hasStarted(Outing o) => !o.startsAt.isAfter(now);

  /// The order every list of outings is in: what is still to come first,
  /// soonest first; then what has started or is over, the latest first.
  int _upcomingFirst(Outing a, Outing b) {
    final aStarted = hasStarted(a);
    final bStarted = hasStarted(b);
    if (aStarted != bStarted) return aStarted ? 1 : -1;
    return aStarted
        ? b.startsAt.compareTo(a.startsAt)
        : a.startsAt.compareTo(b.startsAt);
  }

  bool matchesTime(Outing o, TimeFilter filter) {
    final window = timeWindow(filter, now);
    final from = window.from;
    final to = window.to;
    // By overlap, so a trip that began yesterday still counts as "Today".
    return (from == null || !(o.endsAt ?? o.startsAt).isBefore(from)) &&
        (to == null || o.startsAt.isBefore(to));
  }

  // Connected mode: the server's answer for the chips currently selected.
  String? _feedKey;
  List<String>? _feedIds;

  /// The feed and the map: the tab, every filter chip and the sort.
  ///
  /// When connected, the database decides which outings are in the feed and
  /// in what order (feed_outings, one query). Until its answer arrives, and
  /// if it can't be reached, the same filters are applied here to the local
  /// copy, so the list is never blank.
  List<Outing> feed({
    FeedTab tab = FeedTab.explore,
    TimeFilter? time,
    Set<Category> categories = const {},
    bool friendsGoing = false,
    FeedSort sort = FeedSort.soonest,
  }) {
    final local = _localFeed(
      tab: tab,
      time: time,
      categories: categories,
      friendsGoing: friendsGoing,
      sort: sort,
    );
    if (isDemo || !_signedIn) return local;

    final window = time == null
        ? (from: null, to: null)
        : timeWindow(time, now);
    final query = FeedQuery(
      tab: tab,
      time: time,
      from: window.from,
      to: window.to,
      categories: categories,
      friendsGoing: friendsGoing,
      sort: sort,
      lat: location.current.lat,
      lng: location.current.lng,
    );
    if (query.key != _feedKey) {
      // Different chips, or the data changed since the last answer.
      _feedKey = query.key;
      _feedIds = null;
      unawaited(_askServerForFeed(query));
    }
    final ids = _feedIds;
    if (ids == null) return local;
    final byId = {for (final o in outings) o.id: o};
    return [for (final id in ids) ?byId[id]];
  }

  Future<void> _askServerForFeed(FeedQuery query) async {
    final List<String> ids;
    try {
      ids = await _backend!.feedIds(query);
    } on RuleError catch (e) {
      debugPrint('feed_outings failed, filtering locally: ${e.message}');
      return;
    }
    if (query.key != _feedKey) return; // the chips changed while waiting
    _feedIds = ids;
    // The server knows of an outing the local copy doesn't have yet: reload
    // (once per outing, so one that never arrives can't cause a loop).
    final unseen = ids.where((id) => outing(id) == null && _chasedIds.add(id));
    if (unseen.isNotEmpty) _refreshSoon();
    notifyListeners();
  }

  final Set<String> _chasedIds = {};

  List<Outing> _localFeed({
    required FeedTab tab,
    required TimeFilter? time,
    required Set<Category> categories,
    required bool friendsGoing,
    required FeedSort sort,
  }) {
    final past = time == TimeFilter.past;
    final result = outings.where((o) {
      if (!(past ? isPast(o) : isUpcoming(o)) || !canSee(o)) return false;
      if ((tab == FeedTab.explore) != o.isPublic) return false;
      if (!past && time != null && !matchesTime(o, time)) return false;
      if (categories.isNotEmpty && !categories.contains(o.category)) {
        return false;
      }
      if (friendsGoing && friendsGoingCount(o) == 0) return false;
      return true;
    }).toList();
    // Past outings are in date order, the most recent first.
    if (past) {
      return result..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    }
    // The same order feed_outings() uses: what is still to come first
    // (soonest or nearest), then what has already started, latest first.
    result.sort((a, b) {
      if (sort == FeedSort.nearest && hasStarted(a) == hasStarted(b)) {
        final byDistance = milesTo(a).compareTo(milesTo(b));
        if (byDistance != 0) return byDistance;
      }
      return _upcomingFirst(a, b);
    });
    return result;
  }

  List<Outing> groupOutings(String groupId) => outings
      .where((o) => o.groupIds.contains(groupId) && isUpcoming(o) && canSee(o))
      .toList()
    ..sort(_upcomingFirst);

  /// A profile's outings: the ones coming up, then the ones that are over.
  List<Outing> _visibleSorted(bool Function(Outing) test) =>
      outings.where((o) => !o.cancelled && test(o) && canSee(o)).toList()
        ..sort(_upcomingFirst);

  List<Outing> hostedBy(String id) => _visibleSorted((o) => o.hostId == id);
  List<Outing> joinedBy(String id) =>
      _visibleSorted((o) => o.hostId != id && o.memberIds.contains(id));

  /// hosted_count(). Trust signal on outing pages; a series counts once.
  int hostedCount(String id) =>
      _stats[id]?.hosted ??
      outings
          .where((o) => o.hostId == id && !o.cancelled)
          .map((o) => o.seriesId ?? o.id)
          .toSet()
          .length;

  int joinedCount(String id) =>
      _stats[id]?.joined ??
      outings
          .where(
              (o) => o.hostId != id && !o.cancelled && o.memberIds.contains(id))
          .length;

  int friendsGoingCount(Outing o) =>
      o.memberIds.where((id) => areFriends(meId, id)).length;

  double milesTo(Outing o) =>
      milesBetween(location.current, GeoPoint(o.lat, o.lng));

  /// "Friends and Unit 2, Floor 4"
  String visibilityLabel(Outing o) {
    if (o.isPublic) return 'Everyone';
    final friendCount = o.specificFriendIds.length;
    final label = joinWithAnd([
      if (o.shareWithFriends) 'Friends',
      if (friendCount > 0) plural(friendCount, 'friend'),
      for (final id in o.groupIds)
        if (groups[id] != null) groups[id]!.name,
    ]);
    // Shared through a group you're not in, or one you've since left.
    return label.isEmpty ? 'the people it was shared with' : label;
  }

  /// Everyone an outing was shared with, each once, never the host (F12).
  /// Public outings notify no one.
  Set<String> recipientsOf(Outing o) {
    if (o.isPublic) return {};
    return {
      if (o.shareWithFriends) ...friendIdsOf(o.hostId),
      ...o.specificFriendIds,
      for (final id in o.groupIds) ...?groups[id]?.memberIds,
    }..remove(o.hostId);
  }

  // ---- Outings: writing (F2, F5) -----------------------------------------

  /// create_outing(). With repeat days it creates one outing per matching
  /// date over the next 4 weeks, linked as a series, and returns the first.
  /// When connected it then asks the server to alert the people it was
  /// shared with (notify-outing).
  Future<Outing> createOuting(OutingDraft draft) async {
    final Outing created;
    final b = _backend;
    if (b != null) {
      // Checked here first for an instant answer; the server checks again.
      _validate(draft, hostId: meId, requireFuture: true);
      final id = await _send((b) => b.createOuting(draft));
      created = outing(id) ??
          (throw RuleError('Posted, but it hasn\'t loaded yet.'));
      unawaited(_alert(b, id));
    } else {
      created = createOutingAs(meId, draft);
    }
    lastVisibility = OutingDraft()
      ..isPublic = draft.isPublic
      ..shareWithFriends = draft.shareWithFriends
      ..specificFriendIds = {...draft.specificFriendIds}
      ..groupIds = {...draft.groupIds};
    return created;
  }

  /// Demo mode's create_outing. Also used to build the demo data.
  Outing createOutingAs(String hostId, OutingDraft draft) {
    _validate(draft, hostId: hostId, requireFuture: true);
    final first = draft.startsAt!;
    final dates = <DateTime>[];
    if (draft.repeatDays.isEmpty) {
      dates.add(first);
    } else {
      for (var i = 0; i < 28; i++) {
        final date = DateTime(
            first.year, first.month, first.day + i, first.hour, first.minute);
        if (draft.repeatDays.contains(date.weekday) && date.isAfter(now)) {
          dates.add(date);
        }
      }
    }
    final seriesId = draft.repeatDays.isEmpty ? null : newId('s');
    final created = [
      for (final date in dates)
        Outing(
          id: newId('o'),
          hostId: hostId,
          what: draft.what.trim(),
          category: draft.category!,
          placeName: draft.placeName.trim(),
          placeAddress: draft.placeAddress.trim(),
          lat: draft.lat ?? campusCenter.lat,
          lng: draft.lng ?? campusCenter.lng,
          startsAt: date,
          // Every date of a series is as long as the first.
          endsAt: switch (draft.endsAt) {
            final DateTime end => date.add(end.difference(first)),
            _ => null,
          },
          hasEndTime: draft.hasEndTime,
          expectedSize: draft.expectedSize,
          hardLimit: draft.hardLimit,
          requiresApproval: draft.needsApproval,
          isPublic: draft.isPublic,
          shareWithFriends: draft.shareWithFriends,
          specificFriendIds: {...draft.specificFriendIds},
          groupIds: {...draft.groupIds},
          estimatedCost: draft.estimatedCost,
          repeatDays: {...draft.repeatDays},
          seriesId: seriesId,
        ),
    ];
    outings.addAll(created);
    // Tell everyone it was shared with. A series alerts for its first date.
    _notify(created.first, NotificationKind.invite,
        recipientsOf(created.first));
    _changed();
    return created.first;
  }

  /// update_outing(). Host only. [wholeSeries] applies everything except the
  /// date to every upcoming date of a repeating outing.
  Future<void> updateOuting(String id, OutingDraft draft,
      {bool wholeSeries = false}) async {
    final target = outing(id)!;
    if (target.hostId != meId) throw RuleError('Only the host can edit this.');
    _validate(draft, hostId: meId, requireFuture: false);
    if (draft.expectedSize < target.goingCount && draft.hardLimit) {
      throw RuleError(
          '${target.goingCount} people are already going. Raise the limit.');
    }
    if (!isDemo) {
      await _send((b) => b.updateOuting(id, draft, wholeSeries: wholeSeries));
      return;
    }
    final toChange = wholeSeries && target.seriesId != null
        ? outings.where((o) =>
            o.seriesId == target.seriesId && !o.cancelled && isUpcoming(o))
        : [target];
    for (final o in toChange) {
      final when = draft.startsAt!;
      final start = o == target
          ? when
          : DateTime(o.startsAt.year, o.startsAt.month, o.startsAt.day,
              when.hour, when.minute);
      o
        ..what = draft.what.trim()
        ..category = draft.category!
        ..placeName = draft.placeName.trim()
        ..placeAddress = draft.placeAddress.trim()
        ..lat = draft.lat ?? o.lat
        ..lng = draft.lng ?? o.lng
        ..startsAt = start
        ..endsAt = switch (draft.endsAt) {
          final DateTime end => start.add(end.difference(when)),
          _ => null,
        }
        ..hasEndTime = draft.hasEndTime
        ..expectedSize = draft.expectedSize
        ..hardLimit = draft.hardLimit
        ..requiresApproval = draft.needsApproval
        ..isPublic = draft.isPublic
        ..shareWithFriends = draft.shareWithFriends
        ..specificFriendIds = {...draft.specificFriendIds}
        ..groupIds = {...draft.groupIds}
        ..estimatedCost = draft.estimatedCost;
    }
    _changed();
  }

  /// cancel_outing(). Host only; one date or the whole series.
  Future<void> cancelOuting(String id, {bool wholeSeries = false}) async {
    final target = outing(id)!;
    if (target.hostId != meId) throw RuleError('Only the host can cancel.');
    if (!isDemo) {
      await _send((b) => b.cancelOuting(id, wholeSeries: wholeSeries));
      return;
    }
    for (final o in outings) {
      final inSeries = wholeSeries &&
          target.seriesId != null &&
          o.seriesId == target.seriesId &&
          isUpcoming(o);
      if (o == target || inSeries) {
        o.cancelled = true;
        // Everyone who joined or asked to is told, in the app.
        _notify(o, NotificationKind.cancelled, [
          ...o.memberIds.where((id) => id != o.hostId),
          ...o.requestedIds,
        ]);
      }
    }
    _changed();
  }

  /// join_outing(). The server checks the hard limit while holding a lock on
  /// the outing, so two people can't take the last spot. When the host
  /// approves people first ([Outing.requiresApproval]), this sends a request
  /// instead and you are going only once the host accepts.
  Future<void> joinOuting(String id) async {
    final b = _backend;
    if (b != null) {
      // Shown at once as going, or as having asked when the host approves
      // people first.
      final o = outing(id);
      final list = o == null
          ? null
          : (o.requiresApproval ? o.requestedIds : o.memberIds);
      var added = false;
      await _sendShowingAtOnce(
        apply: () {
          if (o == null || list == null) return;
          added = !o.memberIds.contains(meId) && !list.contains(meId);
          if (added) list.add(meId);
        },
        undo: () {
          if (added) list?.remove(meId);
        },
        send: (b) => b.joinOuting(id),
      );
      // It was a request: the host's phone is told. (The database has
      // already put it in their inbox.)
      if (outing(id)?.requestedIds.contains(meId) ?? false) {
        unawaited(b.notifyRequest(id));
      }
      return;
    }
    final o = outing(id)!;
    if (o.cancelled) throw RuleError('This outing was cancelled.');
    if (!canSee(o)) throw RuleError('This outing isn\'t shared with you.');
    if (!isUpcoming(o)) throw RuleError('This outing is over.');
    if (o.memberIds.contains(meId)) return;
    if (o.requiresApproval) {
      // Whether there is still room is checked when the host accepts.
      if (!o.requestedIds.contains(meId)) {
        o.requestedIds.add(meId);
        _notifyAgain(o, NotificationKind.joinRequest,
            to: o.hostId, from: meId);
      }
      _changed();
      return;
    }
    if (o.isFull) throw RuleError('This outing is full.');
    o.memberIds.add(meId);
    _changed();
  }

  /// leave_outing(): leave, or take back a request. The host can't leave,
  /// only cancel.
  Future<void> leaveOuting(String id) async {
    if (!isDemo) {
      await _send((b) => b.leaveOuting(id));
      return;
    }
    final o = outing(id)!;
    if (o.hostId == meId) throw RuleError('Hosts cancel instead of leaving.');
    o.memberIds.remove(meId);
    if (o.requestedIds.remove(meId)) {
      // A request taken back no longer needs the host's attention.
      for (final n in _notifications) {
        if (n.outingId == o.id &&
            n.kind == NotificationKind.joinRequest &&
            n.actorId == meId) {
          n.readAt ??= now;
        }
      }
    }
    _changed();
  }

  /// respond_join_request(). The host accepts or declines someone who asked
  /// to join (F9).
  Future<void> respondJoinRequest(String outingId, String userId,
      {required bool accept}) async {
    final b = _backend;
    if (b != null) {
      await _send(
          (b) => b.respondJoinRequest(outingId, userId, accept: accept));
      // The person who asked hears the answer on their phone too.
      unawaited(b.notifyRequest(outingId));
      return;
    }
    final o = outing(outingId)!;
    if (o.hostId != meId) {
      throw RuleError('Only the host can answer requests.');
    }
    if (!o.requestedIds.contains(userId)) {
      throw RuleError('That request is no longer waiting.');
    }
    if (accept && o.isFull) throw RuleError('This outing is full.');
    o.requestedIds.remove(userId);
    if (accept) o.memberIds.add(userId);
    _notifyAgain(
        o,
        accept
            ? NotificationKind.requestAccepted
            : NotificationKind.requestDeclined,
        to: userId,
        from: meId);
    _changed();
  }

  void _validate(
    OutingDraft d, {
    required String hostId,
    required bool requireFuture,
  }) {
    final what = d.what.trim();
    if (what.isEmpty) throw RuleError('Say what you\'re doing.');
    if (what.length > 100) throw RuleError('Keep it under 100 characters.');
    if (d.category == null) throw RuleError('Pick a category.');
    if (d.placeName.trim().isEmpty) throw RuleError('Add a place.');
    if (d.startsAt == null) throw RuleError('Pick a date and time.');
    if (requireFuture && !d.startsAt!.isAfter(now)) {
      throw RuleError('Pick a time in the future.');
    }
    final end = d.endsAt;
    if (end != null) {
      final length = end.difference(d.startsAt!);
      if (length <= Duration.zero) {
        throw RuleError('The end has to be after the start.');
      }
      if (length > const Duration(days: 31)) {
        throw RuleError('An outing can last up to a month.');
      }
      if (d.repeatDays.isNotEmpty && length > const Duration(hours: 24)) {
        throw RuleError('A repeating outing is one day each time. Take off '
            'the end date or the repeat days.');
      }
    }
    if (d.expectedSize < 2 || d.expectedSize > 20) {
      throw RuleError('Group size is 2 to 20.');
    }
    final cost = d.estimatedCost;
    if (cost != null && cost != 0 && (cost < 0.01 || cost > 999.99)) {
      throw RuleError('Cost must be between \$0.01 and \$999.99.');
    }
    if (!d.isPublic &&
        !d.shareWithFriends &&
        d.specificFriendIds.isEmpty &&
        d.groupIds.isEmpty) {
      throw RuleError('Choose who sees it.');
    }
    if (d.specificFriendIds.any((id) => !areFriends(hostId, id))) {
      throw RuleError('You can only pick people who are your friends.');
    }
    if (d.groupIds.any((id) => !(groups[id]?.hasMember(hostId) ?? false))) {
      throw RuleError('You can only share with groups you\'re in.');
    }
  }

  // ---- Seeding helpers ----------------------------------------------------

  void addPerson(Person p) => people[p.id] = p;
  void addGroup(Group g) => groups[g.id] = g;

  void addFriendship(String a, String b) {
    _friends.putIfAbsent(a, () => {}).add(b);
    _friends.putIfAbsent(b, () => {}).add(a);
  }

  void addFriendRequest({required String from, required String to}) =>
      _requests.add((from, to));

  void _changed({bool sessionChanged = false}) {
    notifyListeners();
    if (sessionChanged) session.value++;
  }
}
