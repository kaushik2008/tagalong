import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'buttons.dart';
import 'sheets.dart';
import 'stamp.dart';

/// The step between choosing a picture and putting it up: the student
/// frames the part they want.
abstract final class PhotoCropper {
  /// Returns the framed part as a JPG, or null if they cancelled.
  /// A variable so tests can skip the pop-up.
  static Future<Uint8List?> Function(BuildContext context, Uint8List picture)
      crop = _cropInDialog;

  static Future<Uint8List?> _cropInDialog(
      BuildContext context, Uint8List picture) async {
    final ui.Image image;
    try {
      final codec = await ui.instantiateImageCodec(picture);
      image = (await codec.getNextFrame()).image;
    } catch (e) {
      debugPrint('Could not read the picture: $e');
      if (context.mounted) {
        toast(context, 'Couldn\'t open that picture. Try another one.');
      }
      return null;
    }
    if (!context.mounted) return null;
    return showDialog<Uint8List>(
      context: context,
      // A stray click outside shouldn't throw the framing away.
      barrierDismissible: false,
      builder: (_) => PhotoCropDialog(image: image),
    );
  }
}

/// The side of the saved photo, in pixels. Avatars are shown far smaller.
const croppedPhotoSize = 512;

/// The part of the picture that shows through the square frame, in the
/// picture's own pixels.
///
/// At [scale] 1 the picture's shorter side exactly fills the [frame].
/// [offset] is where the picture's top-left corner sits relative to the
/// frame's (zero or negative: the picture always covers the frame).
Rect cropRect({
  required Size picture,
  required double frame,
  required double scale,
  required Offset offset,
}) {
  final perPixel = frame / math.min(picture.width, picture.height) * scale;
  final shown = Rect.fromLTWH(
    -offset.dx / perPixel,
    -offset.dy / perPixel,
    frame / perPixel,
    frame / perPixel,
  );
  // Rounding can leave it a hair outside the picture.
  return shown.intersect(Offset.zero & picture);
}

/// Cuts [area] out of [image] and returns it as a square JPG, at most
/// [croppedPhotoSize] pixels a side (never enlarged).
Future<Uint8List> cropToJpeg(ui.Image image, Rect area) async {
  final side = math.max(1, math.min(croppedPhotoSize, area.shortestSide.round()));
  final whole = Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble());
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    // White behind a see-through PNG, since a JPG has no transparency.
    ..drawRect(whole, Paint()..color = const Color(0xFFFFFFFF))
    ..drawImageRect(
        image, area, whole, Paint()..filterQuality = FilterQuality.high);
  final cut = await recorder.endRecording().toImage(side, side);
  final pixels = await cut.toByteData(format: ui.ImageByteFormat.rawRgba);
  cut.dispose();
  final picture = img.Image.fromBytes(
    width: side,
    height: side,
    bytes: pixels!.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return img.encodeJpg(picture, quality: 88);
}

/// "Crop your photo": the picture in a square frame. Drag to move it,
/// pinch, scroll or use the buttons to zoom. The faint circle shows how it
/// will look on a profile.
class PhotoCropDialog extends StatefulWidget {
  const PhotoCropDialog({super.key, required this.image});

  final ui.Image image;

  @override
  State<PhotoCropDialog> createState() => _PhotoCropDialogState();
}

class _PhotoCropDialogState extends State<PhotoCropDialog> {
  static const _maxScale = 5.0;

  final _view = TransformationController();
  double? _frame;
  bool _saving = false;

  Size get _picture => Size(
      widget.image.width.toDouble(), widget.image.height.toDouble());

  /// The picture's size on screen at scale 1 (shorter side = the frame).
  Size _fitted(double frame) =>
      _picture * (frame / math.min(_picture.width, _picture.height));

  double get _scale => _view.value.entry(0, 0);
  Offset get _offset =>
      Offset(_view.value.entry(0, 3), _view.value.entry(1, 3));

  /// A plain "zoom by [scale], then move by [offset]" matrix, kept so the
  /// picture always covers the frame.
  void _show(double scale, Offset offset) {
    final frame = _frame!;
    final size = _fitted(frame) * scale;
    final dx = offset.dx.clamp(frame - size.width, 0.0);
    final dy = offset.dy.clamp(frame - size.height, 0.0);
    _view.value = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, dx)
      ..setEntry(1, 3, dy);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_frame != null) return;
    // As large as fits: the window, less the pop-up's margins and padding.
    final window = MediaQuery.sizeOf(context);
    final frame =
        math.min(320.0, math.min(window.width - 80, window.height - 330));
    _frame = math.max(140.0, frame);
    // Start with the middle of the picture in the frame.
    final size = _fitted(_frame!);
    _show(1, Offset((_frame! - size.width) / 2, (_frame! - size.height) / 2));
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  /// Zooms about the middle of the frame.
  void _zoom(double factor) {
    final frame = _frame!;
    final from = _scale;
    final to = (from * factor).clamp(1.0, _maxScale);
    final middle = Offset(frame / 2, frame / 2);
    _show(to, middle - (middle - _offset) * (to / from));
  }

  Future<void> _use() async {
    setState(() => _saving = true);
    final area = cropRect(
      picture: _picture,
      frame: _frame!,
      scale: _scale,
      offset: _offset,
    );
    final Uint8List cropped;
    try {
      cropped = await cropToJpeg(widget.image, area);
    } catch (e) {
      debugPrint('Could not crop the picture: $e');
      if (mounted) {
        setState(() => _saving = false);
        toast(context, 'Couldn\'t crop that picture. Try another one.');
      }
      return;
    }
    if (mounted) Navigator.pop(context, cropped);
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame!;
    final fitted = _fitted(frame);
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
              Flourish('Crop your photo', style: AppText.topBar),
              const SizedBox(height: 4),
              Text('Drag to move it. Pinch, scroll or use the buttons to zoom.',
                  style: AppText.small),
              const SizedBox(height: 14),
              Center(
                child: Container(
                  key: const ValueKey('crop-frame'),
                  width: frame,
                  height: frame,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.avatarFill,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: appBorder,
                  ),
                  child: Stack(
                    children: [
                      InteractiveViewer(
                        transformationController: _view,
                        constrained: false,
                        minScale: 1,
                        maxScale: _maxScale,
                        child: SizedBox(
                          width: fitted.width,
                          height: fitted.height,
                          child: RawImage(
                              image: widget.image, fit: BoxFit.fill),
                        ),
                      ),
                      const Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(painter: _CircleGuide()),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _ZoomButton(
                    sign: '−',
                    label: 'Zoom out',
                    onTap: () => _zoom(1 / 1.25),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text(AppText.caps('Zoom'), style: AppText.label),
                  ),
                  _ZoomButton(
                    sign: '+',
                    label: 'Zoom in',
                    onTap: () => _zoom(1.25),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: AppButton.smallSecondary(
                      'Cancel',
                      expand: true,
                      onPressed: _saving ? null : () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton.smallPrimary(
                      _saving ? 'Saving...' : 'Use photo',
                      expand: true,
                      onPressed: _saving ? null : _use,
                    ),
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

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({
    required this.sign,
    required this.label,
    required this.onTap,
  });

  final String sign;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stamp(
      onTap: onTap,
      semanticLabel: label,
      radius: 10,
      depth: 2,
      width: 44,
      height: 44,
      alignment: Alignment.center,
      child: ExcludeSemantics(
        child: Text(
          sign,
          style: AppText.smallStrong.copyWith(
            fontSize: 20,
            color: AppColors.secondary,
          ),
        ),
      ),
    );
  }
}

/// A white circle touching the frame's edges, with the corners outside it
/// slightly dimmed: the round shape the photo takes on a profile. (In lists
/// it is shown as the whole rounded square.)
class _CircleGuide extends CustomPainter {
  const _CircleGuide();

  @override
  void paint(Canvas canvas, Size size) {
    final circle = Rect.fromLTWH(0, 0, size.width, size.height).deflate(2);
    final corners = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addOval(circle),
    );
    canvas
      ..drawPath(
          corners, Paint()..color = AppColors.shadow.withValues(alpha: 0.35))
      ..drawOval(
        circle,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AppColors.surface,
      );
  }

  @override
  bool shouldRepaint(_CircleGuide old) => false;
}
