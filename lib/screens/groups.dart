import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/group.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/buttons.dart';
import '../widgets/list_row.dart';
import '../widgets/page.dart';
import '../widgets/sheets.dart';
import '../widgets/wide.dart';

/// 06 Groups  ·  /groups
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final repo = RepoScope.read(context);
    final Group group;
    try {
      group = await repo.joinGroup(_code.text);
    } on RuleError catch (e) {
      if (mounted) toast(context, e.message);
      return;
    }
    if (!mounted) return;
    _code.clear();
    FocusScope.of(context).unfocus();
    toast(context, 'You joined ${group.name}.');
    context.go('/groups/${group.id}');
  }

  Future<void> _create() async {
    final repo = RepoScope.read(context);
    final name = await promptText(
      context,
      title: 'Name your group',
      hint: 'Unit 2, Floor 4',
      confirmLabel: 'Create group',
      maxLength: 40,
    );
    if (name == null || !mounted) return;
    final Group group;
    try {
      group = await repo.createGroup(name);
    } on RuleError catch (e) {
      if (mounted) toast(context, e.message);
      return;
    }
    if (mounted) context.go('/groups/${group.id}');
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final groups = repo.myGroups;

    return AppPage(
      children: [
        const PageTitle('Groups'),
        // The code box and the Create button sit in the side column when
        // the website is wide.
        Aside(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: stampDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppText.caps('Have an invite code?'), style: AppText.tag),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        // A plain input: white, like every other field.
                        decoration: stampDecoration(
                            radius: 10, shadow: AppShadows.sm),
                        child: TextField(
                          controller: _code,
                          style: AppText.bodyMedium,
                          cursorColor: AppColors.secondary,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp('[a-zA-Z0-9]')),
                            LengthLimitingTextInputFormatter(6),
                          ],
                          onSubmitted: (_) => _join(),
                          decoration: InputDecoration(
                            isCollapsed: true,
                            border: InputBorder.none,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 12),
                            hintText: 'Enter 6-character code',
                            hintStyle: AppText.body
                                .copyWith(color: AppColors.onSurfaceVariant),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    AppButton.smallPrimary('Join', onPressed: _join),
                  ],
                ),
              ],
            ),
          ),
        ),
        Aside(
          child: AppButton.secondary('+ Create a group', onPressed: _create),
        ),
        Text('Your groups (${groups.length})', style: AppText.section),
        if (groups.isEmpty)
          const EmptyNote('You\'re not in a group yet. Create one for your '
              'floor, or join with a code.'),
        Tiles([
          for (final g in groups)
            ListRow(
              initials: g.shortLabel,
              title: g.name,
              subtitle: plural(g.memberCount, 'member') +
                  (g.isAdmin(repo.meId) ? ' · Admin' : ''),
              trailing: 'View',
              onTap: () => context.go('/groups/${g.id}'),
            ),
        ], minWidth: 270, maxColumns: 2),
      ],
    );
  }
}
