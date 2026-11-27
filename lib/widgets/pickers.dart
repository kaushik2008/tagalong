import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../util/format.dart';
import 'app_icon.dart';
import 'buttons.dart';
import 'fields.dart';
import 'segmented_tabs.dart';
import 'stamp.dart';

// The date and time pop-ups, drawn in the app's own style (cream panel,
// navy outline, stamped buttons) instead of the stock Material ones.

/// What the date picker gives back: one day, or a first and a last day.
class DateChoice {
  const DateChoice(this.start, [this.end]);

  final DateTime start;

  /// Null for a single day.
  final DateTime? end;
}

/// Opens the calendar. With [allowRange] the student can switch to "Several
/// days" and tap a first and a last day. Returns null if they cancel.
Future<DateChoice?> pickDates(
  BuildContext context, {
  required DateTime start,
  DateTime? end,
  required DateTime first,
  required DateTime last,
  bool allowRange = true,
}) =>
    showDialog<DateChoice>(
      context: context,
      builder: (_) => _DateDialog(
        start: start,
        end: end,
        first: dateOnly(first),
        last: dateOnly(last),
        allowRange: allowRange,
      ),
    );

/// What the time picker gives back. [time] is null when "No end time" was
/// chosen.
class TimeChoice {
  const TimeChoice(this.time);

  final TimeOfDay? time;
}

/// Opens the time picker. With [allowNone] it also offers "No end time".
/// Returns null if they cancel.
Future<TimeChoice?> pickTime(
  BuildContext context, {
  required String title,
  required TimeOfDay initial,
  bool allowNone = false,
}) =>
    showDialog<TimeChoice>(
      context: context,
      builder: (_) =>
          _TimeDialog(title: title, initial: initial, allowNone: allowNone),
    );

/// The frame both pop-ups share: a narrow panel that scrolls if the screen
/// is short, with Cancel and Done at the bottom.
class _PickerPanel extends StatelessWidget {
  const _PickerPanel({
    required this.title,
    required this.children,
    required this.onDone,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flourish(title, style: AppText.topBar),
              const SizedBox(height: 14),
              ...children,
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: AppButton.smallSecondary(
                      'Cancel',
                      expand: true,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton.smallPrimary('Done',
                        expand: true, onPressed: onDone),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Dates ------------------------------------------------------------------

class _DateDialog extends StatefulWidget {
  const _DateDialog({
    required this.start,
    required this.end,
    required this.first,
    required this.last,
    required this.allowRange,
  });

  final DateTime start;
  final DateTime? end;
  final DateTime first;
  final DateTime last;
  final bool allowRange;

  @override
  State<_DateDialog> createState() => _DateDialogState();
}

class _DateDialogState extends State<_DateDialog> {
  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];

  late DateTime _start = dateOnly(widget.start);
  late DateTime? _end = widget.end == null ? null : dateOnly(widget.end!);
  late bool _range = widget.allowRange && widget.end != null;

  /// Just switched to "Several days": the next tap is the first day, so a
  /// trip doesn't have to start on the day that happened to be chosen.
  bool _pickFirst = false;

  /// The first day of the month on show.
  late DateTime _month = DateTime(_start.year, _start.month);

  bool _allowed(DateTime day) =>
      !day.isBefore(widget.first) && !day.isAfter(widget.last);

  void _tap(DateTime day) => setState(() {
        if (!_range || _pickFirst || _end != null || day.isBefore(_start)) {
          // One day, or the first day of a new range.
          _start = day;
          _end = null;
          _pickFirst = false;
        } else if (day.isAfter(_start)) {
          _end = day;
        }
      });

  void _setRange(bool range) => setState(() {
        _range = range;
        _pickFirst = range;
        _end = null;
      });

  void _turn(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  String get _summary {
    if (!_range) return dayLabel(_start);
    if (_pickFirst) return 'Tap the first day';
    final end = _end;
    return end == null
        ? '${dayLabel(_start)} – tap the last day'
        : '${dayLabel(_start)} – ${dayLabel(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final lead = _month.weekday % 7; // weeks start on Sunday
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final weeks = ((lead + daysInMonth) / 7).ceil();
    final today = dateOnly(DateTime.now());
    final canGoBack =
        DateTime(_month.year, _month.month).isAfter(widget.first);
    final canGoOn = DateTime(_month.year, _month.month + 1, 0)
        .isBefore(widget.last);

    return _PickerPanel(
      title: _range ? 'Pick the dates' : 'Pick a date',
      onDone: () =>
          Navigator.pop(context, DateChoice(_start, _range ? _end : null)),
      children: [
        if (widget.allowRange) ...[
          SegmentedTabs(
            labels: const ['One day', 'Several days'],
            selected: _range ? 1 : 0,
            verticalPadding: 8,
            onChanged: (i) => _setRange(i == 1),
          ),
          const SizedBox(height: 14),
        ],
        Text(_summary,
            key: const ValueKey('date-summary'), style: AppText.section),
        const SizedBox(height: 14),
        Row(
          children: [
            _StepButton(
              icon: AppIcons.chevronLeft,
              label: 'Previous month',
              onTap: canGoBack ? () => _turn(-1) : null,
            ),
            Expanded(
              child: Text(
                '${_months[_month.month - 1]} ${_month.year}',
                textAlign: TextAlign.center,
                style: AppText.rowTitle,
              ),
            ),
            _StepButton(
              icon: AppIcons.chevronRight,
              label: 'Next month',
              onTap: canGoOn ? () => _turn(1) : null,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final letter in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
              Expanded(
                child: Text(letter,
                    textAlign: TextAlign.center, style: AppText.label),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var week = 0; week < weeks; week++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                for (var column = 0; column < 7; column++)
                  Expanded(
                    child: switch (week * 7 + column - lead + 1) {
                      final n when n < 1 || n > daysInMonth =>
                        const SizedBox(height: 40),
                      final n => _dayCell(
                          DateTime(_month.year, _month.month, n), today),
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _dayCell(DateTime day, DateTime today) {
    final end = _end;
    final isEdge = day == _start || day == end;
    return _DayCell(
      key: ValueKey('day-${day.month}-${day.day}'),
      day: day.day,
      label: '${_months[day.month - 1]} ${day.day}',
      enabled: _allowed(day),
      selected: isEdge,
      between: end != null && day.isAfter(_start) && day.isBefore(end),
      today: day == today,
      onTap: () => _tap(day),
    );
  }
}

/// One day in the calendar: navy when it is the chosen day (or either end of
/// the range), pale for the days in between, ringed in gold when it is
/// today, faint when it can't be picked.
class _DayCell extends StatefulWidget {
  const _DayCell({
    super.key,
    required this.day,
    required this.label,
    required this.enabled,
    required this.selected,
    required this.between,
    required this.today,
    required this.onTap,
  });

  final int day;
  final String label;
  final bool enabled;
  final bool selected;
  final bool between;
  final bool today;
  final VoidCallback onTap;

  @override
  State<_DayCell> createState() => _DayCellState();
}

class _DayCellState extends State<_DayCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final BoxDecoration? box;
    if (w.selected) {
      box = BoxDecoration(
        color: AppColors.secondary,
        borderRadius: BorderRadius.circular(10),
      );
    } else if (w.between) {
      box = BoxDecoration(
        color: AppColors.avatarFill,
        borderRadius: BorderRadius.circular(10),
      );
    } else if (_hovered && w.enabled) {
      box = BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: appBorder,
      );
    } else if (w.today) {
      box = BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primary, width: 2),
      );
    } else {
      box = null;
    }
    final cell = Center(
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: box,
        child: Text(
          '${w.day}',
          style: AppText.smallStrong.copyWith(
            color: w.selected
                ? AppColors.onSecondary
                : (w.enabled ? AppColors.onSurface : AppColors.divider),
          ),
        ),
      ),
    );
    if (!w.enabled) return ExcludeSemantics(child: cell);
    return Semantics(
      button: true,
      selected: w.selected,
      label: w.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: w.onTap,
          child: cell,
        ),
      ),
    );
  }
}

/// A small square button with an arrow (previous and next month).
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final AppIconData icon;
  final String label;

  /// Null when there is nowhere further to go.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.35 : 1,
      child: Stamp(
        onTap: onTap,
        semanticLabel: label,
        radius: 10,
        depth: 2,
        width: 40,
        height: 40,
        alignment: Alignment.center,
        child: AppIcon(icon),
      ),
    );
  }
}

// ---- Times ------------------------------------------------------------------

class _TimeDialog extends StatefulWidget {
  const _TimeDialog({
    required this.title,
    required this.initial,
    required this.allowNone,
  });

  final String title;
  final TimeOfDay initial;
  final bool allowNone;

  @override
  State<_TimeDialog> createState() => _TimeDialogState();
}

class _TimeDialogState extends State<_TimeDialog> {
  /// 1 to 12.
  late int _hour = widget.initial.hourOfPeriod == 0
      ? 12
      : widget.initial.hourOfPeriod;
  late int _minute = widget.initial.minute;
  late bool _pm = widget.initial.period == DayPeriod.pm;

  TimeOfDay get _time =>
      TimeOfDay(hour: _hour % 12 + (_pm ? 12 : 0), minute: _minute);

  String get _text =>
      '$_hour:${_minute.toString().padLeft(2, '0')} ${_pm ? 'PM' : 'AM'}';

  /// Twelve cells in two rows of six.
  Widget _grid(List<_Cell> cells) => Column(
        children: [
          for (var row = 0; row < 2; row++)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 8),
              child: Row(
                children: [
                  for (var i = row * 6; i < row * 6 + 6; i++) ...[
                    if (i % 6 > 0) const SizedBox(width: 6),
                    Expanded(child: cells[i]),
                  ],
                ],
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return _PickerPanel(
      title: widget.title,
      onDone: () => Navigator.pop(context, TimeChoice(_time)),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: stampDecoration(radius: 14, shadow: AppShadows.sm),
          alignment: Alignment.center,
          child: Text(_text,
              key: const ValueKey('time-shown'), style: AppText.h1),
        ),
        const SizedBox(height: 16),
        Labeled(
          'Hour',
          gap: 8,
          child: _grid([
            for (var h = 1; h <= 12; h++)
              _Cell(
                key: ValueKey('hour-$h'),
                label: '$h',
                selected: _hour == h,
                onTap: () => setState(() => _hour = h),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        Labeled(
          'Minute',
          gap: 8,
          child: _grid([
            for (var m = 0; m < 60; m += 5)
              _Cell(
                key: ValueKey('minute-$m'),
                label: m.toString().padLeft(2, '0'),
                selected: _minute == m,
                onTap: () => setState(() => _minute = m),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        SegmentedTabs(
          labels: const ['AM', 'PM'],
          selected: _pm ? 1 : 0,
          verticalPadding: 8,
          onChanged: (i) => setState(() => _pm = i == 1),
        ),
        if (widget.allowNone) ...[
          const SizedBox(height: 14),
          Center(
            child: TextAction(
              'No end time',
              onPressed: () => Navigator.pop(context, const TimeChoice(null)),
            ),
          ),
        ],
      ],
    );
  }
}

/// One choice in the time picker's grids: a small stamp that is navy when
/// chosen, and while the mouse is over it.
class _Cell extends StatefulWidget {
  const _Cell({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Cell> createState() => _CellState();
}

class _CellState extends State<_Cell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final lit = widget.selected || _hovered;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Stamp(
        onTap: widget.onTap,
        color: lit ? AppColors.secondary : AppColors.surface,
        radius: 10,
        depth: 2,
        height: 40,
        alignment: Alignment.center,
        child: Text(
          widget.label,
          style: AppText.smallStrong.copyWith(
            color: lit ? AppColors.onSecondary : AppColors.onSurface,
          ),
        ),
      ),
    );
  }
}
