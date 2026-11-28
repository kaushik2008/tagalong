import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/feed_filters.dart';
import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/category.dart';
import '../models/person.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/avatar.dart';
import '../widgets/buttons.dart';
import '../widgets/fields.dart';
import '../widgets/list_row.dart';
import '../widgets/page.dart';
import '../widgets/request_card.dart';
import '../widgets/sheets.dart';
import '../widgets/stamp.dart';
import '../widgets/wide.dart';

/// 09 Friends  ·  /friends
///
/// The title and the search box across the top. Under them, two columns
/// when the website has the room, one on a phone (the second under the
/// first):
///
///   main    Requests · Your friends · Sent (folded away until tapped)
///   side    People you may know · "Your friends are going to…"
///
/// The side column is there to get people out the door: outings a friend is
/// already going to, with one button to tag along.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _search = TextEditingController();

  /// "Sent" starts folded away.
  bool _sentOpen = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final searching = _search.text.trim().isNotEmpty;
    final suggestions = searching ? const <Suggestion>[] : repo.suggestions;

    return AppPage(
      gap: 14,
      children: [
        // The first child stays across both columns.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageTitle('Friends'),
            const SizedBox(height: 14),
            AppTextField(
              controller: _search,
              hint: 'Search Berkeley students',
              textCapitalization: TextCapitalization.words,
              prefix: const AppIcon(AppIcons.search),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        if (searching)
          ..._results(context, repo)
        else ...[
          ..._lists(context, repo),
          // Hidden altogether when there is nobody to suggest.
          if (suggestions.isNotEmpty)
            Aside(child: _PeopleYouMayKnow(suggestions)),
          const Aside(child: _FriendsOutingsPanel()),
        ],
      ],
    );
  }

  List<Widget> _results(BuildContext context, Repo repo) {
    final found = repo.searchPeople(_search.text);
    return [
      Text('Students (${found.length})', style: AppText.section),
      if (found.isEmpty) const EmptyNote('No student matches that name.'),
      Tiles([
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
      ], gap: 14),
    ];
  }

  /// The main column: who is asking, your friends, who you asked.
  List<Widget> _lists(BuildContext context, Repo repo) {
    final incoming = repo.incomingRequests;
    final sent = repo.sentRequests;
    final friends = repo.myFriends;
    return [
      Text('Requests (${incoming.length})', style: AppText.section),
      if (incoming.isEmpty)
        Text('No pending requests.',
            key: const ValueKey('no-requests'), style: AppText.small)
      else
        Tiles(
          [for (final p in incoming) _RequestRow(person: p)],
          gap: 14,
          minWidth: 260,
          maxColumns: 2,
          fill: true,
        ),
      Text('Your friends (${friends.length})', style: AppText.section),
      if (friends.isEmpty)
        const EmptyNote('Search for a student above, or add people from an '
            'outing\'s "Who\'s going" list.')
      else
        // Two across when there is room, one on a phone. A single friend
        // takes the whole row rather than leaving half of it empty.
        Tiles(
          [
            for (final p in friends)
              ListRow(
                key: ValueKey('friend-${p.id}'),
                person: p,
                title: p.name,
                subtitle: repo.friendStatusLine(p.id),
                trailing: 'View',
                onTap: () => context.push('/people/${p.id}'),
              ),
          ],
          gap: 14,
          minWidth: 260,
          maxColumns: 2,
          fill: true,
        ),
      // Requests you sent: at the bottom, folded away, and not there at all
      // when you have none waiting.
      if (sent.isNotEmpty) ...[
        _FoldHeader(
          key: const ValueKey('sent-header'),
          title: 'Sent (${sent.length})',
          open: _sentOpen,
          onTap: () => setState(() => _sentOpen = !_sentOpen),
        ),
        if (_sentOpen)
          Tiles(
            [for (final p in sent) _SentRow(person: p)],
            gap: 10,
            minWidth: 240,
            maxColumns: 2,
            fill: true,
          ),
      ],
    ];
  }

  /// A row in the search results.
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

/// An incoming friend request with Accept and Decline. Either one takes the
/// card away at once; if the server then says no, it comes back with the
/// reason.
class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.person});

  final Person person;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final p = person;
    return RequestCard(
      key: ValueKey('request-${p.id}'),
      person: p,
      subtitle: repo.requestContext(p.id),
      tallButtons: true,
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

/// The heading of a section that folds away: its title and an arrow that
/// points down when it is open.
class _FoldHeader extends StatelessWidget {
  const _FoldHeader({
    super.key,
    required this.title,
    required this.open,
    required this.onTap,
  });

  final String title;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      expanded: open,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          // Tall enough for a finger.
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Text(title, style: AppText.section),
              const SizedBox(width: 6),
              AppIcon(open ? AppIcons.chevronDown : AppIcons.chevronRight),
            ],
          ),
        ),
      ),
    );
  }
}

/// Someone you asked, who hasn't answered: a smaller card than a friend's.
class _SentRow extends StatelessWidget {
  const _SentRow({required this.person});

  final Person person;

  @override
  Widget build(BuildContext context) {
    final p = person;
    return Stamp(
      key: ValueKey('sent-${p.id}'),
      onTap: () => context.push('/people/${p.id}'),
      radius: 12,
      depth: 2,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          PersonAvatar(p, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              p.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.smallStrong,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            AppText.caps('Requested'),
            semanticsLabel: 'Requested',
            style: AppText.tag.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// "Your friends are going to…": the navy panel. Up to three outings a
/// friend is going to and you aren't, each with a button to tag along.
class _FriendsOutingsPanel extends StatelessWidget {
  const _FriendsOutingsPanel();

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final items = repo.friendsOutings;
    final onNavy = AppColors.onSecondary;

    return HighlightCard(
      key: const ValueKey('friends-outings'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your friends are going to…',
              style: AppText.section.copyWith(color: onNavy)),
          const SizedBox(height: 12),
          if (items.isEmpty) ...[
            Text(
              'None of your friends have plans yet.',
              style:
                  AppText.small.copyWith(color: AppColors.onSecondaryMuted),
            ),
            _PanelLink(
              'Post an outing →',
              onTap: () => context.push('/new'),
            ),
          ] else ...[
            for (final item in items) ...[
              _TagAlongCard(item),
              const SizedBox(height: 10),
            ],
            _PanelLink(
              'See all friends\' outings →',
              // The feed, on the tab the first of them is on, with
              // "Friends going" switched on.
              onTap: () {
                FiltersScope.of(context).showFriendsGoing(
                    items.first.outing.isPublic
                        ? FeedTab.explore
                        : FeedTab.friendsAndGroups);
                context.go('/');
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// A gold text link on the navy panel, tall enough for a finger.
class _PanelLink extends StatelessWidget {
  const _PanelLink(this.text, {required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      link: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            style: AppText.smallStrong.copyWith(color: AppColors.primary),
          ),
        ),
      ),
    );
  }
}

/// One outing in the navy panel: what and when, which friends are going,
/// how many in all, and the gold button.
class _TagAlongCard extends StatelessWidget {
  const _TagAlongCard(this.item);

  final FriendsOuting item;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final o = item.outing;
    // Open to everyone means the host says yes first, so the button asks.
    final asks = o.requiresApproval;
    void open() => context.push('/outings/${o.id}');

    return Container(
      key: ValueKey('tag-along-${o.id}'),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: appBorder,
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: open,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    o.what,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.rowTitle,
                  ),
                  const SizedBox(height: 4),
                  Text(outingWhen(o, repo.now), style: AppText.meta),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      AvatarStack(item.friends.take(3).toList(), size: 28),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${item.names} · ${o.goingCount} going',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.meta
                              .copyWith(color: AppColors.onSurface),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          AppButton.smallPrimary(
            asks ? 'Ask to join' : 'Tag along',
            expand: true,
            tall: true,
            onPressed: () async {
              // Looked up now: this card is gone the moment it works.
              final messenger = ScaffoldMessenger.of(context);
              final host = repo.person(o.hostId).firstName;
              final ok = await tryRule(context, () => repo.joinOuting(o.id));
              if (ok) {
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    content: Text(asks
                        ? 'Request sent. $host will answer.'
                        : 'You\'re going to ${o.what}.'),
                  ));
              }
            },
          ),
        ],
      ),
    );
  }
}

/// "People you may know": up to three students you share a group or an
/// outing with, each with a button to send a friend request.
class _PeopleYouMayKnow extends StatelessWidget {
  const _PeopleYouMayKnow(this.people);

  final List<Suggestion> people;

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    return Container(
      key: const ValueKey('people-you-may-know'),
      decoration: stampDecoration(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('People you may know', style: AppText.section),
          for (final s in people)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => context.push('/people/${s.person.id}'),
                        child: Row(
                          children: [
                            PersonAvatar(s.person, size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.person.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.rowTitle,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    s.reason,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.caption,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppButton.smallSecondary(
                    '+ Add',
                    key: ValueKey('add-${s.person.id}'),
                    tall: true,
                    onPressed: () async {
                      // Looked up now: this row is gone the moment it works.
                      final messenger = ScaffoldMessenger.of(context);
                      final ok = await tryRule(context,
                          () => repo.sendFriendRequest(s.person.id));
                      if (ok) {
                        messenger
                          ..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(
                            content: Text(
                                'Request sent to ${s.person.firstName}.'),
                          ));
                      }
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
