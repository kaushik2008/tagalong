import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../models/outing.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/buttons.dart';
import '../widgets/outing_form.dart';
import '../widgets/page.dart';
import '../widgets/pick_chip.dart';
import '../widgets/sheets.dart';

/// 05 Edit outing  ·  /outings/:id/edit  (host only)
class EditOutingScreen extends StatefulWidget {
  const EditOutingScreen({super.key, required this.outingId});

  final String outingId;

  @override
  State<EditOutingScreen> createState() => _EditOutingScreenState();
}

class _EditOutingScreenState extends State<EditOutingScreen> {
  OutingDraft? _draft;

  /// For a repeating outing: change every upcoming date, or just this one.
  bool _wholeSeries = false;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final o = RepoScope.read(context).outing(widget.outingId);
    if (_draft == null && o != null) _draft = OutingDraft.from(o);
  }

  Future<void> _save(OutingDraft draft) async {
    final repo = RepoScope.read(context);
    setState(() => _saving = true);
    final ok = await tryRule(
      context,
      () => repo.updateOuting(widget.outingId, draft, wholeSeries: _wholeSeries),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    toast(context, _wholeSeries ? 'Series updated.' : 'Changes saved.');
    goBack(context);
  }

  Future<void> _cancel(Outing o) async {
    final repo = RepoScope.read(context);
    final series = o.isRepeating && _wholeSeries;
    final yes = await confirm(
      context,
      title: series ? 'Cancel the whole series?' : 'Cancel this outing?',
      message: series
          ? 'Every upcoming date is removed for everyone who joined.'
          : 'It is removed for everyone who joined.',
      confirmLabel: series ? 'Cancel series' : 'Cancel outing',
      cancelLabel: 'Keep it',
      danger: true,
    );
    if (!yes || !mounted) return;
    setState(() => _saving = true);
    final ok = await tryRule(
      context,
      () => repo.cancelOuting(o.id, wholeSeries: series),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    toast(context, series ? 'Series cancelled.' : 'Outing cancelled.');
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final o = repo.outing(widget.outingId);

    if (o == null || o.hostId != repo.meId || o.cancelled || _draft == null) {
      return const AppPage(children: [
        TopBar(title: 'Edit outing'),
        EmptyNote('Only the host can edit an outing.'),
      ]);
    }

    return AppPage(
      gap: 20,
      children: [
        const TopBar(title: 'Edit outing'),
        if (o.isRepeating)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.goldTint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AppIcon(AppIcons.repeat),
                    const SizedBox(width: 8),
                    Text(
                      'Repeats ${repeatList(o.repeatDays)}',
                      style: AppText.smallStrong.copyWith(color: AppColors.navy),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Apply changes to:', style: AppText.caption),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    PickChip(
                      label: 'This date only',
                      selected: !_wholeSeries,
                      onTap: () => setState(() => _wholeSeries = false),
                    ),
                    PickChip(
                      label: 'Whole series',
                      selected: _wholeSeries,
                      onTap: () => setState(() => _wholeSeries = true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        OutingForm(
          initial: _draft!,
          submitLabel: 'Save changes',
          onSubmit: _save,
          busy: _saving,
          showCategory: false,
          showRepeats: false,
        ),
        AppButton.danger(
          'Cancel outing',
          onPressed: _saving ? null : () => _cancel(o),
        ),
      ],
    );
  }
}
