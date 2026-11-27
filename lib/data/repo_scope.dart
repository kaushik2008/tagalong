import 'package:flutter/widgets.dart';

import 'repo.dart';

/// Makes the [Repo] available to every screen. A widget that calls
/// `RepoScope.of(context)` rebuilds whenever the data changes, which is what
/// keeps spot counts and attendee lists live.
class RepoScope extends InheritedNotifier<Repo> {
  const RepoScope({super.key, required Repo repo, required super.child})
      : super(notifier: repo);

  static Repo of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RepoScope>()!.notifier!;

  /// For callbacks (button taps) that should not subscribe to changes.
  static Repo read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RepoScope>()!.notifier!;
}
