import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'stamp.dart';
import 'wide.dart';

/// Figma Chip/Default and Chip/Selected.
///
/// A plain chip (time filters, "who sees it") turns navy when selected.
/// Give it a [category] and it becomes a category chip: a dot in that
/// category's colour, and when selected the whole chip takes the colour and
/// the dot becomes a check, so the choice never relies on colour alone.
///
/// Under the mouse (laptops) a chip previews its selected colour: navy for
/// a plain chip, its own colour for a category chip, whose dot goes away
/// while it does (the chip is the colour now), leaving the label centred.
/// The check still only appears once it is selected.
class PickChip extends StatefulWidget {
  const PickChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.category,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Category? category;

  @override
  State<PickChip> createState() => _PickChipState();
}

class _PickChipState extends State<PickChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    final selected = widget.selected;
    final lit = selected || _hovered;
    // A category chip under the mouse, not yet selected.
    final noDot = cat != null && _hovered && !selected;
    final fill =
        lit ? (cat?.color ?? AppColors.secondary) : AppColors.surface;
    final ink =
        lit ? (cat?.onColor ?? AppColors.onSecondary) : AppColors.onSurface;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Stamp(
        onTap: widget.onTap,
        color: fill,
        radius: 999,
        depth: 2,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cat != null && !noDot) ...[
              if (selected)
                Icon(AppIcons.check.icon, size: 12, color: ink)
              else
                CategoryDot(cat),
              const SizedBox(width: 6),
            ],
            // No dot under the mouse: the whole chip is the category's
            // colour. The room the dot took (8 px and a 6 px gap) is split
            // either side, so the label sits in the middle and the chip
            // stays the size it was.
            if (noDot) const SizedBox(width: 7),
            Text(
              AppText.caps(widget.label),
              semanticsLabel: widget.label,
              style: AppText.chip.copyWith(color: ink),
            ),
            if (noDot) const SizedBox(width: 7),
          ],
        ),
      ),
    );
  }
}

/// The 8 px dot that says which category something is.
class CategoryDot extends StatelessWidget {
  const CategoryDot(this.category, {super.key});

  final Category category;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: category.color,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.border, width: 1),
      ),
    );
  }
}

/// One horizontally scrolling line of chips (feed and map filters).
/// Scrolls edge to edge while lining up with the 20 px page margin.
///
/// When there are more chips than fit, a small round arrow sits at the end
/// they continue past. Tapping it slides the row along, so the chips can be
/// reached without dragging. An arrow is there only while there is
/// somewhere to go: none on the left at the start, none on the right at
/// the end, and none at all when every chip fits.
class ChipScroller extends StatefulWidget {
  const ChipScroller({
    super.key,
    required this.children,
    this.inset = 20,
    this.backdrop = AppColors.background,
  });

  final List<Widget> children;
  final double inset;

  /// What is behind the row. An arrow stands on a strip of it, so the chips
  /// slide out of sight under the strip instead of showing around the
  /// arrow. Null where the row floats over something else (the map): the
  /// arrow then sits straight on the chips.
  final Color? backdrop;

  @override
  State<ChipScroller> createState() => _ChipScrollerState();
}

class _ChipScrollerState extends State<ChipScroller> {
  final _scroll = ScrollController();

  /// Chips hidden off the left edge, and off the right.
  bool _back = false;
  bool _more = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _measure(_scroll.position));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _measure(ScrollMetrics row) {
    // A few pixels of slack, so a row that is a hair off its end doesn't
    // keep an arrow that leads nowhere.
    final back = row.pixels > row.minScrollExtent + 4;
    final more = row.pixels < row.maxScrollExtent - 4;
    if (back != _back || more != _more) {
      setState(() {
        _back = back;
        _more = more;
      });
    }
  }

  /// Slides most of a screen's worth of chips in one direction.
  void _slide(int direction) {
    final row = _scroll.position;
    _scroll.animateTo(
      (row.pixels + direction * row.viewportDimension * 0.7)
          .clamp(row.minScrollExtent, row.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final children = widget.children;
    final inset = widget.inset;
    // The wide website has the room to show every chip: they wrap onto
    // more lines instead of scrolling sideways.
    if (Wide.of(context)) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: inset),
        child: Wrap(spacing: 8, runSpacing: 10, children: children),
      );
    }
    return Stack(
      children: [
        // Hears when the row's size changes (a chip added or removed, the
        // screen turned), as well as when it is first laid out.
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (changed) {
            _measure(changed.metrics);
            return false;
          },
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            // Room below for the chips' shadows, which a scroll view would
            // cut off.
            padding: EdgeInsets.fromLTRB(inset, 0, inset, 4),
            child: Row(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  children[i],
                ],
              ],
            ),
          ),
        ),
        if (_back)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: _ChipArrow(
              key: const ValueKey('chips-back'),
              icon: AppIcons.chevronLeft,
              label: 'Earlier filters',
              backdrop: widget.backdrop,
              onTap: () => _slide(-1),
            ),
          ),
        if (_more)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            child: _ChipArrow(
              key: const ValueKey('chips-more'),
              icon: AppIcons.chevronRight,
              label: 'More filters',
              backdrop: widget.backdrop,
              onTap: () => _slide(1),
            ),
          ),
      ],
    );
  }
}

/// The small round arrow at an end of a [ChipScroller]. The button is 32 px
/// across; the area that takes the tap is 48 px, enough for a finger. It
/// stands on a strip of [backdrop], which the chips slide under.
class _ChipArrow extends StatelessWidget {
  const _ChipArrow({
    super.key,
    required this.icon,
    required this.label,
    required this.backdrop,
    required this.onTap,
  });

  final AppIconData icon;
  final String label;
  final Color? backdrop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 48,
        color: backdrop,
        // The row keeps 4 px under the chips for their shadows; the arrow
        // lines up with the chips, not with that.
        padding: const EdgeInsets.only(bottom: 4),
        child: Center(
          child: Stamp(
            onTap: onTap,
            semanticLabel: label,
            radius: 999,
            depth: 2,
            width: 32,
            height: 32,
            alignment: Alignment.center,
            child: AppIcon(AppIconData(icon.icon, 16)),
          ),
        ),
      ),
    );
  }
}

/// A small white pill holding a word (a group's name on a profile).
class LabelTag extends StatelessWidget {
  const LabelTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: appBorder,
      ),
      child: Text(AppText.caps(text), semanticsLabel: text, style: AppText.tag),
    );
  }
}

/// Figma Category Tag: a white pill with the category's dot. No shadow.
class CategoryTag extends StatelessWidget {
  const CategoryTag(this.category, {super.key});

  final Category category;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: appBorder,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CategoryDot(category),
          const SizedBox(width: 6),
          Text(
            AppText.caps(category.label),
            semanticsLabel: category.label,
            style: AppText.tag,
          ),
        ],
      ),
    );
  }
}
