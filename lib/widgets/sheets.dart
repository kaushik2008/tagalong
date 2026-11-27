import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../theme.dart';
import 'buttons.dart';
import 'fields.dart';
import 'pick_chip.dart';

/// Short message at the bottom of the screen.
void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Runs [action] and waits for it. If a rule says no (or the server can't be
/// reached), shows why. Returns true when it worked.
Future<bool> tryRule(
  BuildContext context,
  FutureOr<void> Function() action,
) async {
  // Looked up now, because the screen may be gone by the time this finishes.
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } on RuleError catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

/// Yes/no dialog. Returns true when the user confirms.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  String cancelLabel = 'Not now',
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title, style: AppText.topBar),
      content: message == null ? null : Text(message, style: AppText.small),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        Row(
          children: [
            Expanded(
              child: AppButton.smallSecondary(
                cancelLabel,
                expand: true,
                onPressed: () => Navigator.pop(context, false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: danger
                  ? _SmallDanger(confirmLabel,
                      onPressed: () => Navigator.pop(context, true))
                  : AppButton.smallPrimary(
                      confirmLabel,
                      expand: true,
                      onPressed: () => Navigator.pop(context, true),
                    ),
            ),
          ],
        ),
      ],
    ),
  );
  return result ?? false;
}

class _SmallDanger extends StatelessWidget {
  const _SmallDanger(this.label, {required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.danger),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppText.smallStrong.copyWith(color: AppColors.danger),
          ),
        ),
      ),
    );
  }
}

/// Dialog with one text field. Returns the text, or null if dismissed.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? hint,
  required String confirmLabel,
  int? maxLength,
}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title, style: AppText.topBar),
      content: AppTextField(
        controller: controller,
        hint: hint,
        maxLength: maxLength,
        autofocus: true,
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        AppButton.primary(
          confirmLabel,
          onPressed: () => Navigator.pop(context, controller.text),
        ),
      ],
    ),
  );
}

/// Bottom sheet with a title and a scrolling list. [builder] runs again
/// whenever the data changes, so rows stay current while the sheet is open.
Future<void> showListSheet(
  BuildContext context, {
  required String title,
  required List<Widget> Function(BuildContext context) builder,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (context, scrollController) {
        final rows = builder(context);
        return ListView.separated(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          itemCount: rows.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) =>
              i == 0 ? Text(title, style: AppText.topBar) : rows[i - 1],
        );
      },
    ),
  );
}

const _reportReasons = ['Spam', 'Unsafe', 'Harassment', 'Not a real outing', 'Other'];

/// Report an outing or a person (F9).
Future<void> showReportSheet(
  BuildContext context, {
  String? outingId,
  String? userId,
}) async {
  String? reason;
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              outingId != null ? 'Report this outing' : 'Report this person',
              style: AppText.topBar,
            ),
            const SizedBox(height: 6),
            Text('What\'s wrong? Only the TagAlong team sees reports.',
                style: AppText.small),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in _reportReasons)
                  PickChip(
                    label: r,
                    selected: reason == r,
                    onTap: () => setState(() => reason = r),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            AppButton.primary(
              'Send report',
              onPressed:
                  reason == null ? null : () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    ),
  );
  if (sent != true || !context.mounted) return;
  final repo = RepoScope.read(context);
  final ok = await tryRule(
    context,
    () => repo.report(outingId: outingId, userId: userId, reason: reason!),
  );
  if (ok && context.mounted) toast(context, 'Report sent.');
}
