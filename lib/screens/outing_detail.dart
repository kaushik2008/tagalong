import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/category.dart';
import '../services/texting.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/app_icon.dart';
import '../widgets/avatar.dart';
import '../widgets/buttons.dart';
import '../widgets/list_row.dart';
import '../widgets/outing_map.dart';
import '../widgets/page.dart';
import '../widgets/pick_chip.dart';
import '../widgets/request_card.dart';
import '../widgets/sheets.dart';
import '../widgets/stamp.dart';
import '../widgets/wide.dart';

/// Where a person's row leads: your own profile tab, or theirs.
String profilePath(Repo repo, String personId) =>
    personId == repo.meId ? '/me' : '/people/$personId';

/// The word at the end of a person's row.
String friendWord(Repo repo, String personId) =>
    switch (repo.friendStatus(personId)) {
      FriendStatus.self => 'You',
      FriendStatus.friends => 'Friend',
      FriendStatus.requested => 'Requested',
      FriendStatus.incoming => 'Wants to add you',
      FriendStatus.none => 'View',
    };

/// 04 Outing detail  ·  /outings/:id
class OutingDetailScreen extends StatefulWidget {
  const OutingDetailScreen({super.key, required this.outingId});

  final String outingId;

  @override
  State<OutingDetailScreen> createState() => _OutingDetailScreenState();
}

class _OutingDetailScreenState extends State<OutingDetailScreen> {
  String? _statsLoadedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "12 outings hosted" is the host's real total, which only the server
    // knows. Ask once per host.
    final repo = RepoScope.read(context);
    final hostId = repo.outing(widget.outingId)?.hostId;
    if (hostId != null && hostId != _statsLoadedFor) {
      _statsLoadedFor = hostId;
      repo.loadStats(hostId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final outingId = widget.outingId;
    final o = repo.outing(outingId);

    // Missing, or not shared with this student.
    if (o == null || !repo.canSee(o)) {
      return const AppPage(children: [
        TopBar(title: 'Outing'),
        EmptyNote('This outing isn\'t available. It may have been removed, '
            'or it isn\'t shared with you.'),
      ]);
    }

    final host = repo.person(o.hostId);
    final isHost = o.hostId == repo.meId;
    final joined = o.memberIds.contains(repo.meId);
    // Asked to join and waiting for the host (F9).
    final asked = o.requestedIds.contains(repo.meId);
    final friendsGoing = repo.friendsGoingCount(o);
    final cost = costLong(o.estimatedCost);
    final spots = o.hardLimit
        ? (o.isFull ? 'Full' : '${plural(o.spotsLeft, 'spot')} left')
        : 'No limit';

    void share() {
      Clipboard.setData(
          ClipboardData(text: '${AppConfig.linkBase}/outings/${o.id}'));
      toast(context, 'Link copied.');
    }

    void showAttendees() => showListSheet(
          context,
          title: 'Who\'s going',
          builder: (sheetContext) {
            // Looked up again on every rebuild, so the list stays live while
            // the sheet is open.
            final live = RepoScope.of(sheetContext);
            final now = live.outing(outingId) ?? o;
            return [
              for (final id in now.memberIds)
                ListRow(
                  person: live.person(id),
                  title: live.person(id).name,
                  subtitle: id == now.hostId ? 'Host' : live.personSubtitle(id),
                  trailing: friendWord(live, id),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.push(profilePath(live, id));
                  },
                ),
            ];
          },
        );

    final Widget action;
    if (o.cancelled) {
      action = const AppButton.secondary('Cancelled');
    } else if (isHost) {
      action = AppButton.primary(
        'Edit outing',
        onPressed: () => context.push('/outings/${o.id}/edit'),
      );
    } else if (joined) {
      action = AppButton.secondary(
        'Leave outing',
        onPressed: () => tryRule(context, () => repo.leaveOuting(o.id)),
      );
    } else if (asked) {
      action = AppButton.secondary(
        'Withdraw request',
        onPressed: () => tryRule(context, () => repo.leaveOuting(o.id)),
      );
    } else {
      // When the host approves people first, the button asks instead.
      final asks = o.requiresApproval;
      action = AppButton.primary(
        o.isFull ? 'Full' : (asks ? 'Ask to join' : 'Join outing'),
        onPressed: o.isFull
            ? null
            : () async {
                final ok = await tryRule(context, () => repo.joinOuting(o.id));
                if (ok && context.mounted) {
                  toast(
                      context,
                      asks
                          ? 'Request sent. ${host.firstName} will answer.'
                          : 'You\'re going.');
                }
              },
      );
    }

    final wide = Wide.columns(context);
    // How many spots are left, beside the Join button. Pinned to the
    // bottom on a phone; a card in the side column when the website is
    // wide.
    final joinRow = Row(
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(spots,
                style: AppText.section.copyWith(color: AppColors.secondary)),
            const SizedBox(height: 2),
            if (isHost)
              Text('You\'re hosting', style: AppText.caption)
            else if (asked)
              Text('Waiting for ${host.firstName}', style: AppText.caption)
            else
              TextAction(
                'Report',
                style: AppText.caption,
                onPressed: () => showReportSheet(context, outingId: o.id),
              ),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(child: action),
      ],
    );

    return AppPage(
      gap: 14,
      bottomBar: wide
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: appBorderSide),
              ),
              padding: EdgeInsets.fromLTRB(20, 14, 24,
                  28 + MediaQuery.paddingOf(context).bottom * 0.5),
              child: joinRow,
            ),
      children: [
        TopBar(
          title: 'Outing',
          action: TextAction('Share', onPressed: share),
        ),
        MapPreview(lat: o.lat, lng: o.lng, height: wide ? 240 : 130),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CategoryTag(o.category),
            const SizedBox(height: 8),
            Flourish(o.what, style: AppText.h1),
          ],
        ),
        Container(
          decoration: stampDecoration(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            children: [
              _Detail(AppIcons.clock, outingWhenLong(o, repo.now)),
              _Detail(AppIcons.pin18, o.place),
              if (cost != null) _Detail(AppIcons.dollar, cost),
              if (o.isRepeating)
                _Detail(
                    AppIcons.repeat, 'Repeats ${repeatList(o.repeatDays)}'),
              if (o.requiresApproval)
                _Detail(
                    AppIcons.approve,
                    isHost
                        ? 'You approve each person before they join'
                        : '${host.firstName} approves each person before they join'),
              _Detail(
                AppIcons.users18,
                'Visible to ${repo.visibilityLabel(o)}',
                last: true,
              ),
            ],
          ),
        ),
        ListRow(
          person: host,
          title: 'Hosted by ${host.shortName}',
          subtitle: [
            '${plural(repo.hostedCount(host.id), 'outing')} hosted',
            if (host.year.isNotEmpty) host.year,
          ].join(' · '),
          trailing: friendWord(repo, host.id),
          onTap: () => context.push(profilePath(repo, host.id)),
        ),
        // Free-mode texting (F12): people who chose text messages, for the
        // host's own phone to text.
        if (isHost && canTextFromThisDevice && repo.textsWaitingFor(o.id) > 0)
          _SendTextsCard(
            count: repo.textsWaitingFor(o.id),
            onOpen: () async {
              final messenger = ScaffoldMessenger.of(context);
              void say(String text) =>
                  messenger.showSnackBar(SnackBar(content: Text(text)));
              try {
                final texts = await repo.claimDeviceTexts(o.id);
                if (texts.phones.isEmpty) {
                  repo.dismissDeviceTexts(o.id);
                  say('Nobody is waiting for a text any more.');
                } else if (!await openMessages(texts.phones, texts.message)) {
                  say('Couldn\'t open Messages on this device.');
                }
              } on RuleError catch (e) {
                say(e.message);
              }
            },
            onDone: () => repo.dismissDeviceTexts(o.id),
          ),
        // The host's list of people asking to join (F9).
        if (isHost && !o.cancelled && o.requestedIds.isNotEmpty) ...[
          Text('Asking to join · ${o.requestedIds.length}',
              style: AppText.section),
          for (final id in o.requestedIds)
            RequestCard(
              key: ValueKey('join-request-$id'),
              person: repo.person(id),
              subtitle: repo.personSubtitle(id),
              onAccept: () async {
                final name = repo.person(id).firstName;
                // Looked up now: this card is gone once it's answered.
                final messenger = ScaffoldMessenger.of(context);
                final ok = await tryRule(context,
                    () => repo.respondJoinRequest(o.id, id, accept: true));
                if (ok) {
                  messenger
                      .showSnackBar(SnackBar(content: Text('$name is going.')));
                }
              },
              onDecline: () => tryRule(context,
                  () => repo.respondJoinRequest(o.id, id, accept: false)),
            ),
        ],
        if (wide)
          Aside(
            child: Container(
              decoration: stampDecoration(),
              padding: const EdgeInsets.all(16),
              child: joinRow,
            ),
          ),
        Aside(
          child: HighlightCard(
            onTap: showAttendees,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  o.hardLimit
                      ? 'Who\'s going · ${o.goingCount} of ${o.expectedSize}'
                      : 'Who\'s going · ${o.goingCount}',
                  style: AppText.section.copyWith(color: AppColors.onSecondary),
                ),
                const SizedBox(height: 12),
                // How full it is, against the size the host expects.
                ProgressBar(o.goingCount / o.expectedSize),
                const SizedBox(height: 12),
                Row(
                  children: [
                    AvatarStack(
                      [
                        for (final id in o.memberIds.take(5)) repo.person(id),
                      ],
                      size: 40,
                      overlap: 10,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        friendsGoing > 0
                            ? '${plural(friendsGoing, 'friend')} going'
                            : 'See everyone',
                        style: AppText.small
                            .copyWith(color: AppColors.onSecondaryMuted),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Offers to open Messages with the invitation and the people who asked to
/// be texted (free-mode texting, F12).
class _SendTextsCard extends StatelessWidget {
  const _SendTextsCard({
    required this.count,
    required this.onOpen,
    required this.onDone,
  });

  final int count;
  final VoidCallback onOpen;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: stampDecoration(radius: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            count == 1
                ? '1 person asked to be texted'
                : '$count people asked to be texted',
            style: AppText.section,
          ),
          const SizedBox(height: 4),
          Text(
            'TagAlong can\'t send texts itself yet, but your phone can. '
            'Messages opens with the invitation and their numbers filled '
            'in, and you tap Send.',
            style: AppText.caption,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton.smallPrimary('Open Messages',
                    expand: true, onPressed: onOpen),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton.smallSecondary('Done',
                    expand: true, onPressed: onDone),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One icon + text line (time, place, cost, who can see it).
class _Detail extends StatelessWidget {
  const _Detail(this.icon, this.text, {this.last = false});

  final AppIconData icon;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: Center(
              child: AppIcon(icon, color: AppColors.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: AppText.body)),
        ],
      ),
    );
  }
}
