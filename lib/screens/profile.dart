import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/category.dart';
import '../models/person.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/avatar.dart';
import '../widgets/buttons.dart';
import '../widgets/outing_card.dart';
import '../widgets/page.dart';
import '../widgets/pick_chip.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/sheets.dart';

/// 08 Profile  ·  /me (your own) and /people/:id (another student)
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.personId});

  /// Null shows the signed-in student.
  final String? personId;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _tab = 0; // 0 = Hosted, 1 = Joined
  String? _statsLoadedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Hosted, joined and friend counts cover outings and friendships you
    // can't see, so they come from the server. Ask once per profile.
    final repo = RepoScope.read(context);
    final id = widget.personId ?? repo.meId;
    if (id != _statsLoadedFor) {
      _statsLoadedFor = id;
      repo.loadStats(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final id = widget.personId ?? repo.meId;
    final p = repo.people[id];
    final isMe = id == repo.meId;

    if (p == null) {
      return const AppPage(children: [
        TopBar(title: 'Profile'),
        EmptyNote('We couldn\'t find this student.'),
      ]);
    }

    final blocked = repo.blockedIds.contains(id);
    final mutual = isMe ? 0 : repo.mutualFriendCount(id);
    final outings = _tab == 0 ? repo.hostedBy(id) : repo.joinedBy(id);

    return AppPage(
      children: [
        TopBar(
          title: 'Profile',
          showBack: !isMe,
          action: isMe
              ? TextAction('Settings',
                  onPressed: () => context.push('/settings'))
              : TextAction('Report',
                  onPressed: () => _showSafetyMenu(context, repo, p)),
        ),
        Column(
          children: [
            Avatar(p.initials, size: 84, radius: 42),
            const SizedBox(height: 6),
            Text(p.name, textAlign: TextAlign.center, style: AppText.h2),
            if (p.yearAndMajor.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(p.yearAndMajor, style: AppText.small),
            ],
            if (mutual > 0) ...[
              const SizedBox(height: 6),
              Text(
                plural(mutual, 'mutual friend'),
                style: AppText.label.copyWith(color: AppColors.navy),
              ),
            ],
          ],
        ),
        if (!isMe) _FriendButton(person: p, blocked: blocked),
        if (isMe && repo.myGroups.isNotEmpty)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in repo.myGroups)
                GestureDetector(
                  onTap: () => context.go('/groups/${g.id}'),
                  child: CategoryTag(g.name),
                ),
            ],
          ),
        Row(
          children: [
            _Stat(repo.hostedCount(id), 'Hosted'),
            const SizedBox(width: 10),
            _Stat(repo.joinedCount(id), 'Joined'),
            const SizedBox(width: 10),
            _Stat(repo.friendCount(id), 'Friends'),
          ],
        ),
        SegmentedTabs(
          labels: const ['Hosted', 'Joined'],
          selected: _tab,
          verticalPadding: 9,
          onChanged: (i) => setState(() => _tab = i),
        ),
        if (blocked)
          const EmptyNote('You blocked this student, so their outings are '
              'hidden.')
        else if (outings.isEmpty)
          EmptyNote(_tab == 0
              ? (isMe
                  ? 'You haven\'t hosted anything yet. Tap + to post one.'
                  : 'No hosted outings you can see.')
              : (isMe
                  ? 'Outings you join show up here.'
                  : 'No joined outings you can see.')),
        if (!blocked)
          for (final o in outings) OutingCardView(o),
      ],
    );
  }
}

/// Add friend → Requested → Friends.
class _FriendButton extends StatelessWidget {
  const _FriendButton({required this.person, required this.blocked});

  final Person person;
  final bool blocked;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final id = person.id;

    if (blocked) {
      return AppButton.secondary('Unblock',
          onPressed: () => tryRule(context, () => repo.unblockUser(id)));
    }
    switch (repo.friendStatus(id)) {
      case FriendStatus.none:
        return AppButton.primary(
          'Add friend',
          onPressed: () => tryRule(context, () => repo.sendFriendRequest(id)),
        );
      case FriendStatus.requested:
        return AppButton.secondary(
          'Requested',
          onPressed: () async {
            final ok =
                await tryRule(context, () => repo.cancelFriendRequest(id));
            if (ok && context.mounted) toast(context, 'Request cancelled.');
          },
        );
      case FriendStatus.incoming:
        return AppButton.primary(
          'Accept friend request',
          onPressed: () => tryRule(
              context, () => repo.respondFriendRequest(id, accept: true)),
        );
      case FriendStatus.friends:
        return AppButton.secondary(
          'Friends',
          onPressed: () async {
            final yes = await confirm(
              context,
              title: 'Remove ${person.firstName} as a friend?',
              message: 'You\'ll stop seeing each other\'s friends-only '
                  'outings.',
              confirmLabel: 'Remove friend',
              cancelLabel: 'Keep',
              danger: true,
            );
            if (yes && context.mounted) {
              await tryRule(context, () => repo.removeFriend(id));
            }
          },
        );
      case FriendStatus.self:
        return const SizedBox.shrink();
    }
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text('$value',
                style: AppText.h1.copyWith(fontSize: 20, color: AppColors.navy)),
            const SizedBox(height: 2),
            Text(label, style: AppText.meta.copyWith(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

/// "Report" on someone's profile: report them or block them (F9).
void _showSafetyMenu(BuildContext context, Repo repo, Person p) {
  showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(p.name, style: AppText.topBar),
          const SizedBox(height: 14),
          AppButton.secondary(
            'Report ${p.firstName}',
            onPressed: () {
              Navigator.pop(sheetContext);
              showReportSheet(context, userId: p.id);
            },
          ),
          const SizedBox(height: 10),
          if (repo.blockedIds.contains(p.id))
            AppButton.secondary(
              'Unblock ${p.firstName}',
              onPressed: () {
                Navigator.pop(sheetContext);
                tryRule(context, () => repo.unblockUser(p.id));
              },
            )
          else
            AppButton.danger(
              'Block ${p.firstName}',
              onPressed: () async {
                Navigator.pop(sheetContext);
                final yes = await confirm(
                  context,
                  title: 'Block ${p.firstName}?',
                  message: 'You won\'t see their outings, and you\'ll stop '
                      'being friends. They aren\'t told.',
                  confirmLabel: 'Block',
                  danger: true,
                );
                if (yes && context.mounted) {
                  await tryRule(context, () => repo.blockUser(p.id));
                }
              },
            ),
        ],
      ),
    ),
  );
}
