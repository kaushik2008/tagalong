import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The bordered box everything is made of: a 2 px navy outline and a solid
/// offset shadow, like a sticker pressed onto paper.
///
/// With [onTap] it is also the app's one press effect ("StampPressable" in
/// DESIGN.md): on touch it moves 2 px down and right and its shadow shrinks
/// by the same amount, as if stamped into the page. Every button, chip and
/// tappable card is built on this.
class Stamp extends StatefulWidget {
  const Stamp({
    super.key,
    required this.child,
    this.onTap,
    this.color = AppColors.surface,
    this.pressedColor,
    this.radius = 16,
    this.depth = 4,
    this.padding,
    this.width,
    this.height,
    this.alignment,
    this.bordered = true,
    this.semanticLabel,
  });

  final Widget child;

  /// Null makes it a plain box (a card that isn't tappable).
  final VoidCallback? onTap;
  final Color color;

  /// The fill while pressed. Defaults to [color].
  final Color? pressedColor;
  final double radius;

  /// How far the shadow is offset: 4 for cards and main buttons, 2 for
  /// chips, inputs and small buttons, 0 for none.
  final double depth;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final AlignmentGeometry? alignment;
  final bool bordered;

  /// For icon-only buttons, which have no text to read out.
  final String? semanticLabel;

  @override
  State<Stamp> createState() => _StampState();
}

class _StampState extends State<Stamp> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down && mounted) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final tappable = widget.onTap != null;
    final pressed = tappable && _down;
    final shift = pressed ? 2.0 : 0.0;
    final depth = max(0.0, widget.depth - shift);

    Widget box = AnimatedContainer(
      duration: const Duration(milliseconds: 80),
      width: widget.width,
      height: widget.height,
      alignment: widget.alignment,
      padding: widget.padding,
      transform: Matrix4.translationValues(shift, shift, 0),
      decoration: BoxDecoration(
        color: pressed ? (widget.pressedColor ?? widget.color) : widget.color,
        borderRadius: BorderRadius.circular(widget.radius),
        border: widget.bordered ? appBorder : null,
        boxShadow: depth == 0
            ? null
            : [BoxShadow(color: AppColors.shadow, offset: Offset(depth, depth))],
      ),
      child: widget.child,
    );
    if (!tappable) return box;

    box = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: box,
    );
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: box,
    );
  }
}

/// The dashed line before a card's footer.
class DashedDivider extends StatelessWidget {
  const DashedDivider({super.key, this.color = AppColors.divider});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 2,
      width: double.infinity,
      child: CustomPaint(painter: _DashPainter(color)),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dash = 5.0;
    const gap = 5.0;
    final y = size.height / 2;
    for (var x = 1.0; x < size.width; x += dash + gap) {
      canvas.drawLine(Offset(x, y), Offset(min(x + dash, size.width), y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// How full an outing is: a gold bar on the navy card's darker track.
class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key});

  /// 0 to 1.
  final double value;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 8,
        color: AppColors.secondaryTrack,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
      ),
    );
  }
}

/// The navy card: the one loud surface on a screen. A faint grid of white
/// dots fills its top-right corner, like printer's halftone.
class HighlightCard extends StatelessWidget {
  const HighlightCard({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Stamp(
      onTap: onTap,
      color: AppColors.secondary,
      radius: 20,
      child: ClipRRect(
        // Inside the 2 px border.
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            const Positioned(
              top: 0,
              right: 0,
              width: 128,
              height: 128,
              child: CustomPaint(painter: _DotGridPainter()),
            ),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  const _DotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.onSecondary.withValues(alpha: 0.2);
    for (var y = 8.0; y < size.height; y += 16) {
      for (var x = 8.0; x < size.width; x += 16) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGridPainter old) => false;
}
