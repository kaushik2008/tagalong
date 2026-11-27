import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/category.dart';
import '../models/person.dart';
import '../theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/fields.dart';
import '../widgets/list_row.dart';
import '../widgets/page.dart';
import '../widgets/request_card.dart';
import '../widgets/sheets.dart';
import '../widgets/wide.dart';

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
    final search = AppTextField(
      controller: _search,
      hint: 'Search Berkeley students',
      textCapitalization: TextCapitalization.words,
      prefix: const AppIcon(AppIcons.search),
      onChanged: (_) => setState(() {}),
    );

    return AppPage(
      gap: 14,
      children: [
        const PageTitle('Friends'),
        // A search box doesn't need the whole width of a laptop screen.
        if (Wide.of(context))
          Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(width: 520, child: search),
          )
        else
          search,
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
      _tiles([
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
            FriendStatus.requested =>
              _row(context, repo, p, trailing: 'Requested'),
            _ => _row(context, repo, p, trailing: 'View'),
          },
      ]),
    ];
  }

  List<Widget> _lists(BuildContext context, Repo repo) {
    final incoming = repo.incomingRequests;
    final sent = repo.sentRequests;
    final friends = repo.myFriends;
    return [
      if (incoming.isNotEmpty) ...[
        Text('Requests (${incoming.length})', style: AppText.section),
        _tiles([for (final p in incoming) _RequestRow(person: p)]),
      ],
      if (sent.isNotEmpty) ...[
        Text('Sent (${sent.length})', style: AppText.section),
        _tiles([
          for (final p in sent) _row(context, repo, p, trailing: 'Requested'),
        ]),
      ],
      Text('Your friends (${friends.length})', style: AppText.section),
      if (friends.isEmpty)
        const EmptyNote('Search for a student above, or add people from an '
            'outing\'s "Who\'s going" list.'),
      _tiles([
        for (final p in friends) _row(context, repo, p, trailing: 'View'),
      ]),
    ];
  }

  /// People, one under another on a phone and in columns when the website
  /// is wide.
  Widget _tiles(List<Widget> rows) => Tiles(rows, gap: 14);

  Widget _row(
    BuildContext context,
    Repo repo,
    Person p, {
    required String trailing,
    VoidCallback? onTrailingTap,
  }) {
    return ListRow(
      person: p,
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
    return RequestCard(
      person: p,
      subtitle: repo.personSubtitle(p.id),
      onAccept: () async {
        // Looked up now: this row is gone once it's accepted.
        final messenger = ScaffoldMessenger.of(context);
        final ok = await tryRule(
            context, () => repo.respondFriendRequest(p.id, accept: true));
        if (ok) {
          messenger.showSnackBar(SnackBar(
            content: Text('You and ${p.firstName} are friends.'),
          ));
        }
      },
      onDecline: () => tryRule(
          context, () => repo.respondFriendRequest(p.id, accept: false)),
    );
  }
}
