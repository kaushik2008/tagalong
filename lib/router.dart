import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'data/repo.dart';
import 'screens/edit_outing.dart';
import 'screens/feed.dart';
import 'screens/friends.dart';
import 'screens/group_page.dart';
import 'screens/groups.dart';
import 'screens/login.dart';
import 'screens/map.dart';
import 'screens/notifications.dart';
import 'screens/onboarding.dart';
import 'screens/outing_detail.dart';
import 'screens/post_outing.dart';
import 'screens/profile.dart';
import 'screens/settings.dart';
import 'widgets/side_nav.dart';

/// Every route in the app. The same paths are web URLs in the browser and
/// screens on phones.
///
///   /login              Sign in
///   /onboarding         Profile setup
///   /                   Feed
///   /map                Map view
///   /new                Post an outing
///   /outings/:id        Outing detail
///   /outings/:id/edit   Edit or cancel (host only)
///   /groups             My groups
///   /groups/:id         Group page
///   /join/:code         Invite link: joins the group, then shows it
///   /friends            Friends
///   /me                 Your profile
///   /people/:id         Another student's profile
///   /settings           Notification preference and profile details
///   /notifications      Inbox: outings shared with you, and cancellations
GoRouter createRouter(Repo repo) {
  // Tabs switch without a slide animation.
  Page<void> tab(Widget child) => NoTransitionPage(child: child);
  Widget framed(GoRouterState state, Widget child) =>
      WideFrame(location: state.uri.path, child: child);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: repo.session,
    redirect: (context, state) {
      final path = state.matchedLocation;
      if (!repo.signedIn) {
        if (path == '/login') return null;
        // Remember where an invite or share link was heading. (Google
        // sign-in adds its own ?code=... on the way back; drop that.)
        if (path != '/' && path != '/onboarding') {
          repo.pendingLocation = state.uri.path;
        }
        return '/login';
      }
      if (!repo.onboarded) return path == '/onboarding' ? null : '/onboarding';
      if (path == '/login' || path == '/onboarding') {
        final next = repo.pendingLocation ?? '/';
        repo.pendingLocation = null;
        return next;
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),

      // Screens that show the bottom navigation (the side menu when the
      // website is wide).
      ShellRoute(
        builder: (context, state, child) =>
            ShellFrame(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/', pageBuilder: (_, _) => tab(const FeedScreen())),
          GoRoute(path: '/map', pageBuilder: (_, _) => tab(const MapScreen())),
          GoRoute(
            path: '/groups',
            pageBuilder: (_, _) => tab(const GroupsScreen()),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) =>
                    GroupPageScreen(groupId: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/friends',
            pageBuilder: (_, _) => tab(const FriendsScreen()),
          ),
          GoRoute(path: '/me', pageBuilder: (_, _) => tab(const ProfileScreen())),
          GoRoute(
            path: '/people/:id',
            builder: (_, state) =>
                ProfileScreen(personId: state.pathParameters['id']!),
          ),
        ],
      ),

      // Full-screen pages. (When the website is wide they keep the side
      // menu; on a phone the frame adds nothing.)
      GoRoute(path: '/new', builder: (_, state) => framed(state, const PostOutingScreen())),
      GoRoute(
        path: '/outings/:id',
        builder: (_, state) => framed(state,
            OutingDetailScreen(outingId: state.pathParameters['id']!)),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (_, state) => framed(state,
                EditOutingScreen(outingId: state.pathParameters['id']!)),
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        builder: (_, state) => framed(state, const SettingsScreen()),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, state) => framed(state, const NotificationsScreen()),
      ),
      GoRoute(
        path: '/join/:code',
        redirect: (_, state) async {
          try {
            final group = await repo.joinGroup(state.pathParameters['code']!);
            return '/groups/${group.id}';
          } on RuleError {
            return '/groups';
          }
        },
      ),
    ],
  );
}
