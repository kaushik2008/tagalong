import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../models/social.dart';
import '../theme.dart';
import '../widgets/buttons.dart';
import '../widgets/list_row.dart';
import '../widgets/notify_preference.dart';
import '../widgets/page.dart';
import '../widgets/profile_photo.dart';
import '../widgets/sheets.dart';
import '../widgets/socials.dart';
import '../widgets/stamp.dart';
import '../widgets/wide.dart';
import 'onboarding.dart';

/// Notification preference, phone number and profile details (photo, name,
/// year, major, social handles)  ·  /settings
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _name = TextEditingController();
  final _major = TextEditingController();
  final _socials = {
    for (final network in SocialNetwork.values)
      network: TextEditingController(),
  };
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
    _showSavedSocials();
  }

  /// Puts the handles as saved into the fields ("@maya.r" typed, "maya.r"
  /// kept).
  void _showSavedSocials() {
    final saved = RepoScope.read(context).me.socials;
    for (final network in SocialNetwork.values) {
      _socials[network]!.text = saved[network] ?? '';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _major.dispose();
    for (final c in _socials.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final repo = RepoScope.read(context);
    final ok = await tryRule(
      context,
      () => repo.updateProfile(
        name: _name.text,
        year: _year,
        major: _major.text,
        socials: {
          for (final network in SocialNetwork.values)
            network: _socials[network]!.text,
        },
      ),
    );
    if (ok && mounted) {
      _showSavedSocials();
      toast(context, 'Profile saved.');
    }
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

    final wide = Wide.columns(context);

    // When the website is wide: your profile on the left; notifications,
    // blocked students and Sign out on the right.
    return AppPage(
      gap: 20,
      children: [
        const TopBar(title: 'Settings'),
        const Aside(child: NotifyPreference()),
        if (!wide) const DashedDivider(color: AppColors.onSurfaceVariant),
        const PhotoSetting(),
        ProfileFields(
          name: _name,
          major: _major,
          year: _year,
          onYearChanged: (y) => setState(() => _year = y),
        ),
        SocialFields(_socials),
        AppButton.primary('Save profile', onPressed: _save),
        if (blocked.isNotEmpty) ...[
          Aside(child: Text('Blocked', style: AppText.section)),
          for (final p in blocked)
            Aside(
              child: ListRow(
                person: p,
                title: p.name,
                subtitle: 'You don\'t see their outings',
                trailing: 'Unblock',
                onTrailingTap: () =>
                    tryRule(context, () => repo.unblockUser(p.id)),
              ),
            ),
        ],
        Aside(
          child: Text('Signed in as ${repo.me.email}', style: AppText.caption),
        ),
        Aside(child: AppButton.danger('Sign out', onPressed: _signOut)),
      ],
    );
  }
}
