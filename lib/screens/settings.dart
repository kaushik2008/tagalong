import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../theme.dart';
import '../widgets/buttons.dart';
import '../widgets/list_row.dart';
import '../widgets/notify_preference.dart';
import '../widgets/page.dart';
import '../widgets/sheets.dart';
import '../widgets/stamp.dart';
import 'onboarding.dart';

/// Notification preference, phone number and profile details  ·  /settings
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _name = TextEditingController();
  final _major = TextEditingController();
  String _year = '';
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final me = RepoScope.read(context).me;
    _name.text = me.name;
    _major.text = me.major;
    _year = me.year;
  }

  @override
  void dispose() {
    _name.dispose();
    _major.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = RepoScope.read(context);
    final ok = await tryRule(
      context,
      () => repo.updateProfile(
          name: _name.text, year: _year, major: _major.text),
    );
    if (ok && mounted) toast(context, 'Profile saved.');
  }

  Future<void> _signOut() async {
    final repo = RepoScope.read(context);
    final yes = await confirm(
      context,
      title: 'Sign out?',
      confirmLabel: 'Sign out',
    );
    if (yes && mounted) await tryRule(context, repo.signOut);
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    if (!repo.signedIn) return const SizedBox.shrink();
    final blocked = repo.blockedIds.map(repo.person).toList();

    return AppPage(
      gap: 20,
      children: [
        const TopBar(title: 'Settings'),
        const NotifyPreference(),
        const DashedDivider(color: AppColors.onSurfaceVariant),
        ProfileFields(
          name: _name,
          major: _major,
          year: _year,
          onYearChanged: (y) => setState(() => _year = y),
        ),
        AppButton.primary('Save profile', onPressed: _save),
        if (blocked.isNotEmpty) ...[
          Text('Blocked', style: AppText.section),
          for (final p in blocked)
            ListRow(
              initials: p.initials,
              title: p.name,
              subtitle: 'You don\'t see their outings',
              trailing: 'Unblock',
              onTrailingTap: () =>
                  tryRule(context, () => repo.unblockUser(p.id)),
            ),
        ],
        Text('Signed in as ${repo.me.email}', style: AppText.caption),
        AppButton.danger('Sign out', onPressed: _signOut),
      ],
    );
  }
}
