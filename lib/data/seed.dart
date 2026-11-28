import '../models/category.dart';
import '../models/group.dart';
import '../models/outing.dart';
import '../models/person.dart';
import '../models/social.dart';
import '../services/location.dart';
import 'places.dart';
import 'repo.dart';

/// The student you are when you use the demo sign-in.
const demoUserId = 'kaushik';
const demoUserEmail = 'kaushik@berkeley.edu';

/// Demo data: the people, groups and outings from the Figma frames plus
/// enough extra outings to fill every category. Times are set relative to
/// "now" so Today, Tomorrow and This weekend always have something.
/// Edit freely; nothing else depends on the specific entries.
void seedDemoData(Repo repo) {
  final now = repo.now;

  // ---- People -------------------------------------------------------------
  void person(String id, String name, String year, String major) =>
      repo.addPerson(Person(
        id: id,
        name: name,
        year: year,
        major: major,
        email: '$id@berkeley.edu',
      ));

  person(demoUserId, 'Kaushik C.', '1st year', 'Computer Science');
  person('maya', 'Maya Rodriguez', '2nd year', 'Data Science');
  person('jordan', 'Jordan Lee', '2nd year', 'Economics');
  person('priya', 'Priya Shah', '1st year', 'Bioengineering');
  person('alex', 'Alex Nguyen', '1st year', 'EECS');
  person('sam', 'Sam Kim', '1st year', 'Cognitive Science');
  person('dev', 'Dev Patel', '1st year', 'Computer Science');
  person('elena', 'Elena Park', '3rd year', 'Architecture');
  person('noah', 'Noah Chen', '2nd year', 'Mechanical Engineering');
  person('zoe', 'Zoe Martinez', '1st year', 'Political Science');
  person('liam', 'Liam Okafor', '2nd year', 'Physics');
  person('aisha', 'Aisha Khan', '3rd year', 'Public Health');
  person('ben', 'Ben Carter', '1st year', 'Statistics');
  person('tessa', 'Tessa Wong', '2nd year', 'Business');

  // A few of them list where else to find them. Most list nothing, and
  // nobody has to.
  repo.people['maya']!.socials = {
    SocialNetwork.instagram: 'tagalong.demo.maya',
    SocialNetwork.linkedin: 'tagalong-demo-maya',
  };
  repo.people['jordan']!.socials = {
    SocialNetwork.instagram: 'tagalong.demo.jordan',
    SocialNetwork.x: 'tagalong_jordan',
    SocialNetwork.other: 'Discord: jordan.tagalong',
  };
  repo.people['priya']!.socials = {SocialNetwork.tiktok: 'tagalong.demo.priya'};

  // ---- Friends ------------------------------------------------------------
  for (final id in ['jordan', 'priya', 'elena', 'noah', 'zoe', 'ben']) {
    repo.addFriendship(demoUserId, id);
  }
  for (final id in ['jordan', 'priya', 'elena', 'zoe', 'tessa', 'sam']) {
    repo.addFriendship('maya', id);
  }
  for (final id in ['jordan', 'priya', 'noah']) {
    repo.addFriendship('alex', id);
  }
  repo.addFriendship('jordan', 'priya');
  repo.addFriendship('liam', 'aisha');
  repo.addFriendRequest(from: 'alex', to: demoUserId);
  repo.addFriendRequest(from: 'sam', to: demoUserId);
  repo.addFriendRequest(from: demoUserId, to: 'dev');

  // ---- Groups -------------------------------------------------------------
  repo.addGroup(Group(
    id: 'unit2',
    name: 'Unit 2, Floor 4',
    inviteCode: 'K7PQ2X',
    adminIds: {demoUserId},
    memberIds: [
      demoUserId, 'maya', 'jordan', 'priya', 'alex', 'sam', 'zoe', 'tessa',
      'liam',
    ],
  ));
  repo.addGroup(Group(
    id: 'foothill',
    name: 'Foothill Building B',
    inviteCode: 'FH8B3M',
    adminIds: {'elena'},
    memberIds: ['elena', 'noah', 'liam', demoUserId, 'aisha', 'ben'],
  ));
  repo.addGroup(Group(
    id: 'cs61a',
    name: 'CS 61A study crew',
    inviteCode: 'C61AZ9',
    adminIds: {'dev'},
    memberIds: ['dev', 'ben', 'sam', demoUserId, 'alex'],
  ));
  repo.addGroup(Group(
    id: 'showcase',
    name: 'Showcase',
    inviteCode: 'SHOW26',
    adminIds: {'maya'},
    memberIds: ['maya', 'jordan'],
  ));

  // ---- Times --------------------------------------------------------------
  DateTime day(int daysAhead, int hour, [int minute = 0]) =>
      DateTime(now.year, now.month, now.day + daysAhead, hour, minute);

  // Today at the given time. If that has already passed, a time shortly from
  // now instead, each one 15 minutes after the last so they don't all match.
  var moved = 0;
  DateTime today(int hour, [int minute = 0]) {
    final wanted = day(0, hour, minute);
    if (wanted.isAfter(now.add(const Duration(minutes: 20)))) return wanted;
    final soon = now.add(Duration(minutes: 45 + 15 * moved++));
    return DateTime(soon.year, soon.month, soon.day, soon.hour,
        soon.minute - soon.minute % 15);
  }

  // The next time that weekday comes around (today counts if still ahead).
  DateTime next(int weekday, int hour, [int minute = 0]) {
    for (var i = 0; i < 8; i++) {
      final candidate = day(i, hour, minute);
      if (candidate.weekday == weekday &&
          candidate.isAfter(now.add(const Duration(hours: 1)))) {
        return candidate;
      }
    }
    return day(7, hour, minute);
  }

  final inAnHour = () {
    final t = now.add(const Duration(minutes: 60));
    return DateTime(t.year, t.month, t.day, t.hour, t.minute - t.minute % 15);
  }();

  // ---- Outings ------------------------------------------------------------
  Place place(String name) => berkeleyPlaces.firstWhere((p) => p.name == name);

  void outing(
    String host,
    String what,
    Category category,
    DateTime when, {
    String? at,
    String? placeText,
    String startingFrom = 'Unit 2',
    int size = 4,
    bool hardLimit = false,
    double? cost,
    bool friends = false,
    List<String> onlyFriends = const [],
    List<String> groups = const [],
    Set<int> repeat = const {},
    List<String> going = const [],
    bool approval = false,
    List<String> asking = const [],
    Duration? lasts,
    int? days,
  }) {
    final p = place(at ?? startingFrom);
    final draft = OutingDraft()
      ..what = what
      ..category = category
      ..placeName = placeText ?? p.name
      ..placeAddress = placeText == null ? p.address : ''
      ..lat = p.lat
      ..lng = p.lng
      ..startsAt = when
      // [lasts]: an end time. [days]: a range of dates with no end time.
      ..endsAt = days != null
          ? DateTime(when.year, when.month, when.day + days - 1, 23, 59)
          : (lasts == null ? null : when.add(lasts))
      ..hasEndTime = days == null
      ..expectedSize = size
      ..hardLimit = hardLimit
      ..requiresApproval = approval
      ..estimatedCost = cost
      ..isPublic = !friends && onlyFriends.isEmpty && groups.isEmpty
      ..shareWithFriends = friends
      ..specificFriendIds = {...onlyFriends}
      ..groupIds = {...groups}
      ..repeatDays = {...repeat};
    repo.createOutingAs(host, draft)
      ..memberIds.addAll(going)
      ..requestedIds.addAll(asking);
  }

  // From the Figma frames.
  outing(demoUserId, 'Boba run on Telegraph', Category.food, today(20),
      at: 'Asha Tea House',
      size: 6,
      hardLimit: true,
      cost: 6,
      friends: true,
      groups: ['unit2'],
      going: ['maya', 'jordan', 'priya']);
  outing('maya', 'Target run on Shattuck', Category.errands, today(18, 30),
      at: 'Target Berkeley Central',
      size: 4,
      hardLimit: true,
      cost: 0,
      going: ['sam']);
  outing('jordan', 'South Bay trip to Santana Row', Category.trips,
      next(DateTime.saturday, 10),
      placeText: 'Leaving from Unit 2',
      size: 4,
      hardLimit: true,
      cost: 15,
      lasts: const Duration(hours: 7),
      going: ['elena', 'noah']);
  outing('maya', 'Data 8 study session', Category.study,
      next(DateTime.sunday, 14),
      at: 'Moffitt Library',
      size: 6,
      hardLimit: true,
      cost: 0,
      going: ['alex', 'priya', 'ben']);
  outing('priya', 'Gym session at the RSF', Category.active,
      next(DateTime.monday, 7),
      at: 'Recreational Sports Facility',
      size: 4,
      hardLimit: true,
      cost: 0,
      groups: ['unit2'],
      repeat: {1, 3, 5},
      going: ['jordan', 'liam']);
  outing('jordan', 'Late-night ramen run', Category.food,
      next(DateTime.friday, 23),
      at: 'Ramen Shop',
      size: 8,
      cost: 18,
      groups: ['unit2'],
      going: ['priya', 'maya', 'sam', 'alex']);

  // Public outings for Explore.
  outing('liam', 'Pickup basketball at the RSF', Category.active, inAnHour,
      at: 'Recreational Sports Facility',
      size: 10,
      cost: 0,
      going: ['ben', 'tessa', 'dev']);
  outing('elena', 'Dinner at Crossroads', Category.food, today(19),
      at: 'Crossroads Dining Commons', size: 6, going: ['zoe']);
  outing('ben', 'CS 61A midterm review', Category.study, today(19, 30),
      at: 'Moffitt Library',
      size: 8,
      cost: 0,
      lasts: const Duration(hours: 2),
      going: ['dev', 'sam', demoUserId]);
  outing('aisha', 'Trader Joe\'s grocery run', Category.errands, day(1, 11),
      at: 'Trader Joe\'s', size: 3, hardLimit: true);
  outing('zoe', 'Fire trails sunset hike', Category.active, day(1, 17),
      at: 'Big C Trailhead', size: 8, cost: 0, going: ['liam', 'priya']);
  outing('noah', 'Pizza at Cheese Board', Category.food, day(1, 18),
      at: 'Cheese Board Pizza', size: 5, cost: 12, going: ['aisha']);
  outing('alex', 'Board games at Victory Point', Category.social, day(1, 19),
      at: 'Victory Point Cafe',
      size: 6,
      hardLimit: true,
      cost: 8,
      lasts: const Duration(hours: 3),
      going: ['liam', 'aisha', 'zoe', 'tessa']);
  // Over already, for the "Past" chip. (Posted like any other, then moved
  // back: an outing can't be posted in the past.)
  void pastOuting(String host, String what, Category category, DateTime when,
      String where, List<String> going) {
    final draft = OutingDraft()
      ..what = what
      ..category = category
      ..placeName = where
      ..lat = campusCenter.lat
      ..lng = campusCenter.lng
      ..startsAt = now.add(const Duration(days: 1));
    repo.createOutingAs(host, draft)
      ..startsAt = when
      ..memberIds.addAll(going);
  }

  pastOuting('liam', 'Intramural soccer at Underhill', Category.active,
      day(-1, 16), 'Underhill Field', ['ben', 'dev']);
  pastOuting('aisha', 'Dumpling night at Great China', Category.food,
      day(-3, 19), 'Great China', ['noah', 'zoe']);
  pastOuting('tessa', 'Haas career fair walkthrough', Category.events,
      day(-6, 11), 'Haas School of Business', ['ben']);

  // A range of dates with no end time: Friday to Sunday.
  outing('tessa', 'Yosemite camping weekend', Category.trips,
      next(DateTime.friday, 16),
      placeText: 'Leaving from Unit 2',
      size: 6,
      cost: 40,
      days: 3,
      going: ['ben']);
  outing('zoe', 'Thrifting on Telegraph', Category.other, day(2, 15),
      at: 'Mars Mercantile', size: 4, going: ['maya']);
  outing('tessa', 'Farmers\' market and brunch', Category.food,
      next(DateTime.saturday, 10, 30),
      at: 'Downtown Berkeley Farmers\' Market',
      size: 6,
      cost: 15,
      going: ['maya', 'elena']);
  outing('dev', 'Movie night on the Glade', Category.events,
      next(DateTime.saturday, 20),
      at: 'Memorial Glade',
      size: 15,
      cost: 0,
      going: ['alex', 'sam', 'zoe', 'noah']);
  outing('sam', 'Berkeley Bowl produce run', Category.errands,
      next(DateTime.sunday, 13),
      at: 'Berkeley Bowl', size: 4, hardLimit: true, going: ['tessa']);
  outing('jordan', 'SF day trip: Ferry Building', Category.trips,
      next(DateTime.sunday, 9, 30),
      placeText: 'Leaving from Downtown Berkeley BART',
      startingFrom: 'Downtown Berkeley BART',
      size: 5,
      cost: 20,
      going: ['noah']);
  outing(demoUserId, 'Sunrise run to the Big C', Category.active,
      next(DateTime.tuesday, 7),
      at: 'Big C Trailhead',
      size: 6,
      cost: 0,
      repeat: {2, 4},
      // Yours and open to everyone, so people ask first. Two are waiting.
      going: ['noah'],
      asking: ['zoe', 'ben']);

  // Shared with friends or groups only.
  outing('priya', 'Coffee and problem sets', Category.study, day(1, 10),
      at: 'Caffe Strada',
      size: 4,
      cost: 5,
      friends: true,
      going: ['jordan']);
  outing('jordan', 'Sushi at Kiraku', Category.food, day(3, 19),
      at: 'Kiraku',
      size: 3,
      hardLimit: true,
      cost: 30,
      onlyFriends: [demoUserId, 'priya'],
      going: ['priya']);
  outing('elena', 'Foothill movie night', Category.social, day(1, 21),
      at: 'Foothill',
      size: 12,
      cost: 0,
      groups: ['foothill'],
      going: ['noah', 'liam']);
  outing('dev', '61A project party', Category.study, day(2, 18),
      at: 'Soda Hall',
      size: 6,
      cost: 0,
      groups: ['cs61a'],
      going: ['ben', 'sam']);
}
