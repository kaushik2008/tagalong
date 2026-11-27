import 'package:intl/intl.dart';

final _time = DateFormat('h:mm a');
final _weekday = DateFormat('E');
final _monthDay = DateFormat('MMM d');

const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _dayLetters = ['M', 'T', 'W', 'Th', 'F', 'Sa', 'Su'];

DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

int _daysFromToday(DateTime t, DateTime now) =>
    dateOnly(t).difference(dateOnly(now)).inDays;

/// "8:00 PM"
String clockLabel(DateTime t) => _time.format(t);

/// "Tonight", "Today", "Tomorrow", "Sat" or "Dec 6".
String dayWord(DateTime t, DateTime now) {
  final days = _daysFromToday(t, now);
  if (days == 0) return t.hour >= 17 ? 'Tonight' : 'Today';
  if (days == 1) return 'Tomorrow';
  if (days > 1 && days < 7) return _weekday.format(t);
  return _monthDay.format(t);
}

/// Card and detail line: "Tonight · 8:00 PM", "Sat · 10:00 AM".
String whenLabel(DateTime t, DateTime now) =>
    '${dayWord(t, now)} · ${clockLabel(t)}';

/// Date field in the forms: "Today, Nov 19", "Mon, Nov 24".
String dateFieldLabel(DateTime t, DateTime now) {
  final days = _daysFromToday(t, now);
  final lead = days == 0
      ? 'Today'
      : days == 1
          ? 'Tomorrow'
          : _weekday.format(t);
  return '$lead, ${_monthDay.format(t)}';
}

String _money(double amount) => amount == amount.roundToDouble()
    ? '\$${amount.round()}'
    : '\$${amount.toStringAsFixed(2)}';

/// On cards: "Free", "~$12", or null when the host gave no cost.
String? costShort(double? cost) {
  if (cost == null) return null;
  return cost == 0 ? 'Free' : '~${_money(cost)}';
}

/// On the outing page: "Free" or "About $6 per person".
String? costLong(double? cost) {
  if (cost == null) return null;
  return cost == 0 ? 'Free' : 'About ${_money(cost)} per person';
}

/// In the cost field: "", "Free" or "$6.00".
String costFieldText(double? cost) {
  if (cost == null) return '';
  return cost == 0 ? 'Free' : '\$${cost.toStringAsFixed(2)}';
}

/// Reads the cost field. Returns (cost, error). Empty means "not given".
(double?, String?) parseCost(String input) {
  final text = input.trim().replaceAll('\$', '');
  if (text.isEmpty) return (null, null);
  if (text.toLowerCase() == 'free') return (0, null);
  final value = double.tryParse(text);
  if (value == null) return (null, 'Cost should be "Free" or a dollar amount.');
  if (value == 0) return (0, null);
  if (value < 0.01 || value > 999.99) {
    return (null, 'Cost must be between \$0.01 and \$999.99.');
  }
  return ((value * 100).round() / 100, null);
}

String distanceLabel(double miles) =>
    miles >= 10 ? '${miles.round()} mi' : '${miles.toStringAsFixed(1)} mi';

List<int> _sorted(Set<int> days) => days.toList()..sort();

/// "M/W/F"
String repeatShort(Set<int> days) =>
    _sorted(days).map((d) => _dayLetters[d - 1]).join('/');

/// "Mon, Wed, Fri"
String repeatList(Set<int> days) =>
    _sorted(days).map((d) => _dayNames[d - 1]).join(', ');

/// "Mon, Wed and Fri"
String repeatSentence(Set<int> days) => joinWithAnd(
      _sorted(days).map((d) => _dayNames[d - 1]).toList(),
    );

/// "A", "A and B", "A, B and C"
String joinWithAnd(List<String> items) {
  if (items.isEmpty) return '';
  if (items.length == 1) return items.first;
  return '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';
}

/// plural(1, 'spot') -> "1 spot", plural(2, 'spot') -> "2 spots"
String plural(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';
