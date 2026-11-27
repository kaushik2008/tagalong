import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../services/photo_picker.dart';
import '../theme.dart';
import '../util/photo.dart';
import 'app_icon.dart';
import 'avatar.dart';
import 'buttons.dart';
import 'fields.dart';
import 'photo_crop.dart';
import 'sheets.dart';

/// Opens the device's picker, then the crop pop-up, and puts the framed
/// part up as your profile photo. Does nothing if either is closed.
Future<void> changePhoto(BuildContext context) async {
  final repo = RepoScope.read(context);
  final picked = await PhotoPicker.pick();
  if (picked == null || !context.mounted) return;
  // Said before the crop step, which couldn't show it anyway.
  if (photoType(picked) == null) {
    toast(context, 'Pick a JPG, PNG or WebP photo.');
    return;
  }
  final cropped = await PhotoCropper.crop(context, picked);
  if (cropped == null || !context.mounted) return;
  final ok = await tryRule(context, () => repo.setPhoto(cropped));
  if (ok && context.mounted) toast(context, 'Photo updated.');
}

/// Takes your photo down, after asking.
Future<void> removePhoto(BuildContext context) async {
  final repo = RepoScope.read(context);
  final yes = await confirm(
    context,
    title: 'Remove your photo?',
    message: 'Your initials are shown instead.',
    confirmLabel: 'Remove',
    cancelLabel: 'Keep',
    danger: true,
  );
  if (!yes || !context.mounted) return;
  final ok = await tryRule(context, repo.removePhoto);
  if (ok && context.mounted) toast(context, 'Photo removed.');
}

/// Your avatar at the top of your own profile, with a small camera button
/// on its corner for changing the photo.
class MyAvatar extends StatelessWidget {
  const MyAvatar({super.key, this.size = 84});

  final double size;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    return Semantics(
      button: true,
      label: repo.hasPhoto ? 'Change photo' : 'Add a photo',
      child: GestureDetector(
        key: const ValueKey('change-photo'),
        behavior: HitTestBehavior.opaque,
        onTap: () => changePhoto(context),
        child: SizedBox(
          // Room for the button to hang over the corner.
          width: size + 8,
          height: size + 4,
          child: Stack(
            children: [
              Positioned(
                left: 4,
                top: 0,
                child: PersonAvatar(repo.me, size: size, radius: size / 2),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                    border: appBorder,
                  ),
                  child:
                      const AppIcon(AppIcons.camera, color: AppColors.onPrimary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Settings: your photo with "Add a photo" / "Change photo" and "Remove".
class PhotoSetting extends StatefulWidget {
  const PhotoSetting({super.key});

  @override
  State<PhotoSetting> createState() => _PhotoSettingState();
}

class _PhotoSettingState extends State<PhotoSetting> {
  bool _busy = false;

  Future<void> _run(Future<void> Function(BuildContext) action) async {
    setState(() => _busy = true);
    await action(context);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final has = repo.hasPhoto;
    return Labeled(
      'Photo',
      gap: 8,
      child: Row(
        children: [
          PersonAvatar(repo.me, size: 72, radius: 36),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton.smallSecondary(
                      _busy
                          ? 'Working...'
                          : (has ? 'Change photo' : 'Add a photo'),
                      onPressed: _busy ? null : () => _run(changePhoto),
                    ),
                    if (has)
                      AppButton.smallSecondary(
                        'Remove',
                        onPressed: _busy ? null : () => _run(removePhoto),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Optional. JPG, PNG or WebP. Other students see it next '
                  'to your name.',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
