import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../models/app_notification.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/list_row.dart';
import '../widgets/page.dart';
import '../widgets/sheets.dart';
import '../widgets/wide.dart';

/// Notifications inbox  ·  /notifications
///
/// Outings that were shared with you, outings you joined that were
/// cancelled, and the host's answer when you asked to join one. This is how
/// "app notification" alerts are seen (F9, F11, F12).
/// People asking to join an outing you host are listed first.
/// There is no Figma frame for it; it is built from the same top bar and
/// list rows as the Friends and Groups pages.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  /// What was unread when the page opened. Opening the page marks everything
  /// read, but these keep their "New" label for the rest of the visit.
  Set<String>? _newIds;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_newIds != null) return;
    final repo = RepoScope.read(context);
    _newIds = {
      for (final n in repo.notifications)
        if (n.unread) n.id,
    };
    // After this frame, so the list is drawn before anything changes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) tryRule(context, repo.markNotificationsRead);
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final items = repo.notifications;
    final requests = repo.joinRequestsForMe;

    return AppPage(
      gap: 14,
      children: [
        const TopBar(title: 'Notifications'),
        if (items.isEmpty && requests.isEmpty)
          const EmptyNote('Nothing yet. Invitations, cancellations, people '
              'asking to join your outings and answers to your own requests '
              'show up here.'),
        // These stay until you answer them on the outing's page.
        if (requests.isNotEmpty) ...[
          Text('Waiting for your answer', style: AppText.section),
          Tiles([
            for (final r in requests)
              ListRow(
                person: repo.person(r.userId),
                title: '${repo.person(r.userId).firstName} asked to join',
                subtitle: '${whenLabel(r.outing.startsAt, repo.now)} · '
                    '${r.outing.what}',
                trailing: 'Answer',
                onTap: () => context.push('/outings/${r.outing.id}'),
              ),
          ], maxColumns: 2, gap: 14),
          if (items.isNotEmpty) Text('Earlier', style: AppText.section),
        ],
        Tiles([for (final n in items) _row(context, n)],
            maxColumns: 2, gap: 14),
      ],
    );
  }

  Widget _row(BuildContext context, AppNotification n) {
    final repo = RepoScope.of(context);
    // The inbox only lists notifications whose outing is loaded.
    final outing = repo.outing(n.outingId)!;
    final host = repo.person(outing.hostId);
    final isNew = _newIds!.contains(n.id) || n.unread;
    return ListRow(
      person: host,
      title: switch (n.kind) {
        NotificationKind.invite => '${host.firstName} invited you',
        NotificationKind.cancelled => '${host.firstName} cancelled an outing',
        NotificationKind.requestAccepted =>
          '${host.firstName} accepted your request',
        NotificationKind.requestDeclined =>
          '${host.firstName} declined your request',
        // Not listed here (see Repo.notifications), but every kind has words.
        NotificationKind.joinRequest =>
          '${repo.person(n.actorId ?? outing.hostId).firstName} asked to join',
      },
      // Time first: when the line is too long, it is the name that is cut.
      subtitle: '${whenLabel(outing.startsAt, repo.now)} · ${outing.what}',
      trailing: isNew ? 'New' : null,
      onTap: () => context.push('/outings/${outing.id}'),
    );
  }
}
