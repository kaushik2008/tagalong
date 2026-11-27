import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/repo_scope.dart';
import '../models/group.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/avatar.dart';
import '../widgets/buttons.dart';
import '../widgets/list_row.dart';
import '../widgets/outing_card.dart';
import '../widgets/page.dart';
import '../widgets/sheets.dart';
import '../widgets/wide.dart';
import 'outing_detail.dart';

/// 07 Group page  ·  /groups/:id
class GroupPageScreen extends StatelessWidget {
  const GroupPageScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final g = repo.group(groupId);

    if (g == null || !g.hasMember(repo.meId)) {
      return const AppPage(children: [
        TopBar(title: 'Group'),
        EmptyNote('You\'re not in this group. Ask a member for the invite '
            'code.'),
      ]);
    }

    final admin = g.isAdmin(repo.meId);
    final outings = repo.groupOutings(g.id);
    final shownMembers = g.memberIds.take(5).toList();
    final more = g.memberCount - shownMembers.length;

    Future<void> leave() async {
      final yes = await confirm(
        context,
        title: 'Leave ${g.name}?',
        message: 'You\'ll stop seeing its new outings. Outings you already '
            'joined stay on your profile.',
        confirmLabel: 'Leave group',
        cancelLabel: 'Stay',
        danger: true,
      );
      if (!yes || !context.mounted) return;
      final ok = await tryRule(context, () => repo.leaveGroup(g.id));
      if (ok && context.mounted) context.go('/groups');
    }

    Future<void> resetCode() async {
      final yes = await confirm(
        context,
        title: 'Reset the invite code?',
        message: 'The old code and link stop working. Current members stay.',
        confirmLabel: 'Reset code',
      );
      if (!yes || !context.mounted) return;
      final ok = await tryRule(context, () => repo.resetInviteCode(g.id));
      // Read the group again: g is the copy from before the reset.
      final code = repo.group(g.id)?.inviteCode;
      if (ok && code != null && context.mounted) {
        toast(context, 'New code: $code');
      }
    }

    void copyLink() {
      Clipboard.setData(
          ClipboardData(text: '${AppConfig.linkBase}/join/${g.inviteCode}'));
      toast(context, 'Invite link copied.');
    }

    return AppPage(
      gap: 14,
      children: [
        TopBar(
          title: g.name,
          action: TextAction('Leave', onPressed: leave),
        ),
        Aside(
          child: Text(
            plural(g.memberCount, 'member') +
                (admin ? ' · You\'re an admin' : ''),
            style: AppText.small,
          ),
        ),
        Aside(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: stampDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppText.caps('Invite code'), style: AppText.label),
                const SizedBox(height: 10),
                SelectableText(g.inviteCode, style: AppText.code),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    AppButton.smallPrimary('Copy invite link',
                        onPressed: copyLink),
                    if (admin)
                      AppButton.smallSecondary('Reset code',
                          onPressed: resetCode),
                  ],
                ),
              ],
            ),
          ),
        ),
        Text('Upcoming in this group', style: AppText.section),
        if (outings.isEmpty)
          const EmptyNote('Nothing yet. Post an outing and pick this group '
              'under "Who sees it".'),
        Tiles([for (final o in outings) OutingCardView(o)], maxColumns: 2),
        Aside(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showMembers(context, g),
            child: Row(
              children: [
                AvatarStack([for (final id in shownMembers) repo.person(id)]),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    more > 0
                        ? '+${plural(more, 'member')}'
                        : 'See ${plural(g.memberCount, 'member')}',
                    style: AppText.small.copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Everyone in the group. Admins can remove members.
void _showMembers(BuildContext context, Group group) {
  showListSheet(
    context,
    title: 'Members',
    builder: (sheetContext) {
      // Looked up again on every rebuild, so the list stays live while the
      // sheet is open.
      final repo = RepoScope.of(sheetContext);
      final g = repo.group(group.id) ?? group;
      final admin = g.isAdmin(repo.meId);
      return [
        for (final id in g.memberIds)
          ListRow(
            person: repo.person(id),
            title: repo.person(id).name,
            subtitle: g.isAdmin(id) ? 'Admin' : repo.person(id).yearAndMajor,
            trailing: id == repo.meId
                ? 'You'
                : admin
                    ? 'Remove'
                    : 'View',
            onTrailingTap: admin && id != repo.meId
                ? () async {
                    final yes = await confirm(
                      sheetContext,
                      title: 'Remove ${repo.person(id).firstName}?',
                      message: 'They lose access to this group\'s new outings. '
                          'Reset the code so they can\'t rejoin.',
                      confirmLabel: 'Remove',
                      cancelLabel: 'Keep',
                      danger: true,
                    );
                    if (yes && sheetContext.mounted) {
                      await tryRule(sheetContext,
                          () => repo.removeGroupMember(g.id, id));
                    }
                  }
                : null,
            onTap: () {
              Navigator.pop(sheetContext);
              context.push(profilePath(repo, id));
            },
          ),
      ];
    },
  );
}
