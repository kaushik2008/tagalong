import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/category.dart';
import '../models/person.dart';
import '../theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/avatar.dart';
import '../widgets/buttons.dart';
import '../widgets/fields.dart';
import '../widgets/list_row.dart';
import '../widgets/page.dart';
import '../widgets/sheets.dart';

/// 09 Friends  ·  /friends
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final searching = _search.text.trim().isNotEmpty;

    return AppPage(
      gap: 14,
      children: [
        Text('Friends', style: AppText.h1),
        AppTextField(
          controller: _search,
          hint: 'Search Berkeley students',
          textCapitalization: TextCapitalization.words,
          prefix: const AppIcon(AppIcons.search),
          onChanged: (_) => setState(() {}),
        ),
        if (searching)
          ..._results(context, repo)
        else
          ..._lists(context, repo),
      ],
    );
  }

  List<Widget> _results(BuildContext context, Repo repo) {
    final found = repo.searchPeople(_search.text);
    return [
      Text('Students (${found.length})', style: AppText.section),
      if (found.isEmpty) const EmptyNote('No student matches that name.'),
      for (final p in found)
        switch (repo.friendStatus(p.id)) {
          FriendStatus.none => _row(context, repo, p,
              trailing: 'Add',
              onTrailingTap: () =>
                  tryRule(context, () => repo.sendFriendRequest(p.id))),
          FriendStatus.incoming => _row(context, repo, p,
              trailing: 'Accept',
              onTrailingTap: () => tryRule(context,
                  () => repo.respondFriendRequest(p.id, accept: true))),
          FriendStatus.requested => _row(context, repo, p, trailing: 'Requested'),
          _ => _row(context, repo, p, trailing: 'View'),
        },
    ];
  }

  List<Widget> _lists(BuildContext context, Repo repo) {
    final incoming = repo.incomingRequests;
    final sent = repo.sentRequests;
    final friends = repo.myFriends;
    return [
      if (incoming.isNotEmpty) ...[
        Text('Requests (${incoming.length})', style: AppText.section),
        for (final p in incoming) _RequestRow(person: p),
      ],
      if (sent.isNotEmpty) ...[
        Text('Sent (${sent.length})', style: AppText.section),
        for (final p in sent) _row(context, repo, p, trailing: 'Requested'),
      ],
      Text('Your friends (${friends.length})', style: AppText.section),
      if (friends.isEmpty)
        const EmptyNote('Search for a student above, or add people from an '
            'outing\'s "Who\'s going" list.'),
      for (final p in friends) _row(context, repo, p, trailing: 'View'),
    ];
  }

  Widget _row(
    BuildContext context,
    Repo repo,
    Person p, {
    required String trailing,
    VoidCallback? onTrailingTap,
  }) {
    return ListRow(
      initials: p.initials,
      title: p.name,
      subtitle: repo.personSubtitle(p.id),
      trailing: trailing,
      onTrailingTap: onTrailingTap,
      onTap: () => context.push('/people/${p.id}'),
    );
  }
}

/// An incoming friend request with Accept and Decline.
class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.person});

  final Person person;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final p = person;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          children: [
            InkWell(
              onTap: () => context.push('/people/${p.id}'),
              child: Row(
                children: [
                  Avatar(p.initials, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: AppText.section),
                        const SizedBox(height: 2),
                        Text(repo.personSubtitle(p.id), style: AppText.caption),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton.smallPrimary(
                    'Accept',
                    expand: true,
                    onPressed: () async {
                      // Looked up now: this row is gone once it's accepted.
                      final messenger = ScaffoldMessenger.of(context);
                      final ok = await tryRule(context,
                          () => repo.respondFriendRequest(p.id, accept: true));
                      if (ok) {
                        messenger.showSnackBar(SnackBar(
                          content: Text('You and ${p.firstName} are friends.'),
                        ));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton.smallSecondary(
                    'Decline',
                    expand: true,
                    onPressed: () => tryRule(context,
                        () => repo.respondFriendRequest(p.id, accept: false)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
