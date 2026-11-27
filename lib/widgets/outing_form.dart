import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/places.dart';
import '../data/repo_scope.dart';
import '../models/category.dart';
import '../models/outing.dart';
import '../theme.dart';
import '../util/format.dart';
import 'buttons.dart';
import 'fields.dart';
import 'friend_picker.dart';
import 'pick_chip.dart';
import 'pickers.dart';
import 'sheets.dart';
import 'stamp.dart';
import 'wide.dart';

/// The fields shared by "New outing" and "Edit outing".
/// Calls [onSubmit] with a filled-in [OutingDraft] when the button is tapped.
class OutingForm extends StatefulWidget {
  const OutingForm({
    super.key,
    required this.initial,
    required this.submitLabel,
    required this.onSubmit,
    this.showCategory = true,
    this.showRepeats = true,
    this.busy = false,
  });

  final OutingDraft initial;
  final String submitLabel;
  final ValueChanged<OutingDraft> onSubmit;

  /// Disables the button while the outing is being saved.
  final bool busy;

  /// The edit screen in Figma leaves out category and repeat days.
  final bool showCategory;
  final bool showRepeats;

  @override
  State<OutingForm> createState() => _OutingFormState();
}

class _OutingFormState extends State<OutingForm> {
  late final OutingDraft _d = widget.initial;
  late final _what = TextEditingController(text: _d.what);
  late final _where = TextEditingController(text: _place(_d));
  late final _cost = TextEditingController(text: costFieldText(_d.estimatedCost));
  late DateTime _date;
  late TimeOfDay _time;

  /// The last day of a range of dates. Null for a one-day outing.
  DateTime? _endDate;

  /// Null when the host gives no end time.
  TimeOfDay? _endTime;
  List<Place> _suggestions = const [];

  // Place search on the server: asked once typing pauses. The number tells
  // a late answer apart from the current one.
  Timer? _searchTimer;
  int _searchNo = 0;

  static String _place(OutingDraft d) => d.placeAddress.isEmpty
      ? d.placeName
      : '${d.placeName}, ${d.placeAddress}';

  @override
  void initState() {
    super.initState();
    final start = _d.startsAt;
    if (start != null) {
      _date = dateOnly(start);
      _time = TimeOfDay.fromDateTime(start);
    }
    // Editing: show the end the way it was entered.
    final end = _d.endsAt;
    if (start != null && end != null) {
      final severalDays = !_d.hasEndTime ||
          end.difference(start) >= const Duration(hours: 24);
      if (severalDays) _endDate = dateOnly(end);
      if (_d.hasEndTime) _endTime = TimeOfDay.fromDateTime(end);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_d.startsAt == null) {
      // Default to the next full hour, at least 30 minutes away.
      final soon = RepoScope.read(context).now.add(const Duration(minutes: 90));
      _d.startsAt = DateTime(soon.year, soon.month, soon.day, soon.hour);
      _date = dateOnly(_d.startsAt!);
      _time = TimeOfDay.fromDateTime(_d.startsAt!);
    }
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _what.dispose();
    _where.dispose();
    _cost.dispose();
    super.dispose();
  }

  // ---- Where --------------------------------------------------------------

  void _whereChanged(String text) {
    setState(() {
      // Typing over a picked place turns it back into free text.
      _d
        ..placeName = text
        ..placeAddress = ''
        ..lat = null
        ..lng = null;
      // The built-in Berkeley places answer at once...
      _suggestions = suggestPlaces(text);
    });
    // ...then real places from the server replace them, if it has any.
    _searchTimer?.cancel();
    final asked = ++_searchNo;
    final repo = RepoScope.read(context);
    _searchTimer = Timer(const Duration(milliseconds: 350), () async {
      final found = await repo.searchPlaces(text);
      // Too late if the text has changed or a place was picked meanwhile.
      if (!mounted || asked != _searchNo || found == null) return;
      setState(() => _suggestions = found.take(5).toList());
    });
  }

  void _pickPlace(Place p) {
    setState(() {
      _d
        ..placeName = p.name
        ..placeAddress = p.address
        ..lat = p.lat
        ..lng = p.lng;
      _where.text = p.address.isEmpty ? p.name : '${p.name}, ${p.address}';
      _suggestions = const [];
    });
    // Drop any search still on its way.
    _searchTimer?.cancel();
    _searchNo++;
    FocusScope.of(context).unfocus();
  }

  // ---- When ---------------------------------------------------------------

  /// One day, or a first and last day ("Several days" in the calendar).
  Future<void> _pickDate() async {
    final today = dateOnly(RepoScope.read(context).now);
    final picked = await pickDates(
      context,
      start: _date.isBefore(today) ? today : _date,
      end: _endDate,
      first: today,
      last: today.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      _date = picked.start;
      _endDate = picked.end;
    });
  }

  Future<void> _pickStart() async {
    final picked =
        await pickTime(context, title: 'Start time', initial: _time);
    final time = picked?.time;
    if (time != null) setState(() => _time = time);
  }

  /// Optional. The picker offers "No end time" to take it off again.
  Future<void> _pickEnd() async {
    final picked = await pickTime(
      context,
      title: 'End time',
      // An hour after the start is the likeliest answer.
      initial: _endTime ??
          TimeOfDay(hour: (_time.hour + 1) % 24, minute: _time.minute),
      allowNone: true,
    );
    if (picked != null) setState(() => _endTime = picked.time);
  }

  /// The end as one moment, from the last day and end time (either, both
  /// or neither may be given).
  (DateTime?, bool) _end(DateTime start) {
    final endDate = _endDate;
    final endTime = _endTime;
    if (endTime != null) {
      final day = endDate ?? _date;
      var end = DateTime(
          day.year, day.month, day.day, endTime.hour, endTime.minute);
      // "10 PM to 1 AM" ends the next morning.
      if (endDate == null && !end.isAfter(start)) {
        end = DateTime(
            day.year, day.month, day.day + 1, endTime.hour, endTime.minute);
      }
      return (end, true);
    }
    if (endDate != null) {
      // Only a last day: it runs to the end of that day.
      return (DateTime(endDate.year, endDate.month, endDate.day, 23, 59), false);
    }
    return (null, true);
  }

  // ---- Who sees it --------------------------------------------------------

  void _afterVisibilityChange() {
    // With nothing narrower chosen, it goes back to Everyone.
    _d.isPublic = !_d.shareWithFriends &&
        _d.specificFriendIds.isEmpty &&
        _d.groupIds.isEmpty;
  }

  void _chooseEveryone() => setState(() {
        _d
          ..isPublic = true
          ..shareWithFriends = false
          ..specificFriendIds = {}
          ..groupIds = {};
      });

  void _toggleFriends() => setState(() {
        _d.shareWithFriends = !_d.shareWithFriends;
        if (_d.shareWithFriends) _d.specificFriendIds = {};
        _afterVisibilityChange();
      });

  Future<void> _pickSpecificFriends() async {
    final picked =
        await showFriendPicker(context, selected: _d.specificFriendIds);
    if (picked == null) return;
    setState(() {
      _d.specificFriendIds = picked;
      if (picked.isNotEmpty) _d.shareWithFriends = false;
      _afterVisibilityChange();
    });
  }

  void _toggleGroup(String id) => setState(() {
        _d.groupIds.contains(id) ? _d.groupIds.remove(id) : _d.groupIds.add(id);
        _afterVisibilityChange();
      });

  // ---- Submit -------------------------------------------------------------

  void _submit() {
    final (cost, costError) = parseCost(_cost.text);
    if (costError != null) {
      toast(context, costError);
      return;
    }
    final start = DateTime(
        _date.year, _date.month, _date.day, _time.hour, _time.minute);
    final (end, hasEndTime) = _end(start);
    _d
      ..what = _what.text
      ..estimatedCost = cost
      ..startsAt = start
      ..endsAt = end
      ..hasEndTime = hasEndTime;
    if (_d.placeName.trim().isEmpty) _d.placeName = _where.text;
    widget.onSubmit(_d);
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final friendCount = _d.specificFriendIds.length;

    final sections = <Widget>[
      AppTextField(
        label: 'What are you doing?',
        controller: _what,
        hint: 'Dinner at Crossroads, Target run…',
        maxLength: 100,
      ),
      if (widget.showCategory)
        Labeled(
          'Category',
          gap: 8,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in Category.values)
                PickChip(
                  label: c.label,
                  category: c,
                  selected: _d.category == c,
                  onTap: () => setState(() => _d.category = c),
                ),
            ],
          ),
        ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            label: 'Where',
            controller: _where,
            hint: 'Search a place or type your own',
            textCapitalization: TextCapitalization.words,
            onChanged: _whereChanged,
          ),
          if (_suggestions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              decoration: inputDecoration(),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final p in _suggestions)
                    InkWell(
                      onTap: () => _pickPlace(p),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Real addresses can be long: both shorten
                            // with "…" instead of running off the edge.
                            Flexible(
                              flex: 3,
                              child: Text(p.name,
                                  style: AppText.body,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              flex: 2,
                              child: Text(p.address,
                                  style: AppText.caption,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
      // When: one day or a range of dates, a start time and, if the host
      // wants, an end time.
      TapField(
        key: const ValueKey('date-field'),
        label: _endDate == null ? 'Date' : 'Dates',
        value: switch (_endDate) {
          null => dateFieldLabel(_date, repo.now),
          final last => '${dateFieldLabel(_date, repo.now)} – '
              '${dateFieldLabel(last, repo.now)}',
        },
        onTap: _pickDate,
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TapField(
              key: const ValueKey('start-time-field'),
              label: 'Starts',
              value: _time.format(context),
              onTap: _pickStart,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TapField(
              key: const ValueKey('end-time-field'),
              label: 'Ends (optional)',
              value: _endTime?.format(context) ?? 'Add a time',
              muted: _endTime == null,
              onTap: _pickEnd,
            ),
          ),
        ],
      ),
      Labeled(
        'Expected group size',
        gap: 8,
        child: Row(
          children: [
            _Stepper(
              value: _d.expectedSize,
              onChanged: (v) => setState(() => _d.expectedSize = v),
            ),
            const SizedBox(width: 16),
            InkWell(
              onTap: () => setState(() => _d.hardLimit = !_d.hardLimit),
              borderRadius: BorderRadius.circular(6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CheckBox(checked: _d.hardLimit),
                  const SizedBox(width: 8),
                  Text('Hard limit',
                      style: AppText.small
                          .copyWith(color: AppColors.onSurface)),
                ],
              ),
            ),
          ],
        ),
      ),
      AppTextField(
        label: 'Estimated cost per person (optional)',
        controller: _cost,
        hint: 'Free or \$6.00',
        keyboardType: TextInputType.text,
      ),
      if (widget.showRepeats)
        Labeled(
          'Repeats (optional)',
          gap: 8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var day = 1; day <= 7; day++)
                    _DayDot(
                      letter: 'MTWTFSS'[day - 1],
                      selected: _d.repeatDays.contains(day),
                      onTap: () => setState(() => _d.repeatDays.contains(day)
                          ? _d.repeatDays.remove(day)
                          : _d.repeatDays.add(day)),
                    ),
                ],
              ),
              if (_d.repeatDays.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Creates an outing every ${repeatSentence(_d.repeatDays)} '
                  'for the next 4 weeks. Each date has its own attendee list.',
                  style: AppText.caption,
                ),
              ],
            ],
          ),
        ),
      Labeled(
        'Who sees it',
        gap: 8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                PickChip(
                  label: 'Everyone',
                  selected: _d.isPublic,
                  onTap: _chooseEveryone,
                ),
                PickChip(
                  label: 'Friends',
                  selected: _d.shareWithFriends,
                  onTap: _toggleFriends,
                ),
                PickChip(
                  label: friendCount == 0
                      ? 'Specific friends'
                      : plural(friendCount, 'friend'),
                  selected: friendCount > 0,
                  onTap: _pickSpecificFriends,
                ),
                for (final g in repo.myGroups)
                  PickChip(
                    label: g.name,
                    selected: _d.groupIds.contains(g.id),
                    onTap: () => _toggleGroup(g.id),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            // "Approve requests" (F9): people ask, and you accept or decline.
            // Open to everyone: always on, and the box can't be changed.
            // Friends or groups only: the host's choice.
            InkWell(
              key: const ValueKey('approve-requests'),
              onTap: _d.isPublic
                  ? null
                  : () => setState(
                      () => _d.requiresApproval = !_d.requiresApproval),
              borderRadius: BorderRadius.circular(6),
              child: Opacity(
                opacity: _d.isPublic ? 0.55 : 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CheckBox(checked: _d.needsApproval),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text('Approve each person before they join',
                          style: AppText.small
                              .copyWith(color: AppColors.onSurface)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _d.isPublic
                  ? 'Always on when an outing is open to everyone: people '
                      'ask, and you accept or decline.'
                  : 'Your choice when it\'s only for friends or groups.',
              key: const ValueKey('approve-requests-note'),
              style: AppText.caption,
            ),
          ],
        ),
      ),
      AppButton.primary(
        widget.submitLabel,
        onPressed: widget.busy ? null : _submit,
      ),
    ];

    Widget column(List<Widget> items) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: 20),
              items[i],
            ],
          ],
        );

    // The wide website, where there is room: what, where and when on the
    // left; size, cost, who sees it and the button on the right.
    if (Wide.columns(context)) {
      final split = widget.showCategory ? 5 : 4;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: column(sections.sublist(0, split))),
          const SizedBox(width: 40),
          Expanded(child: column(sections.sublist(split))),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0) const SizedBox(height: 20),
          sections[i],
        ],
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget button(String sign, int next) {
      final enabled = next >= 2 && next <= 20;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged(next) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            sign,
            style: AppText.smallStrong.copyWith(
              fontSize: 18,
              color: enabled ? AppColors.secondary : AppColors.divider,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: inputDecoration(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button('−', value - 1),
          SizedBox(
            width: 24,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: AppText.smallStrong.copyWith(fontSize: 17),
            ),
          ),
          button('+', value + 1),
        ],
      ),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({
    required this.letter,
    required this.selected,
    required this.onTap,
  });

  final String letter;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // A round stamp: navy when the day is picked.
    return Stamp(
      onTap: onTap,
      color: selected ? AppColors.secondary : AppColors.surface,
      radius: 20,
      depth: 2,
      width: 40,
      height: 40,
      alignment: Alignment.center,
      child: Text(
        letter,
        style: AppText.smallStrong.copyWith(
          color: selected ? AppColors.onSecondary : AppColors.onSurfaceVariant,
        ),
      ),
    );
  }
}
