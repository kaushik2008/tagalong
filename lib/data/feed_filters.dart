import 'package:flutter/widgets.dart';

import '../models/category.dart';

/// The filter chips. Shared by the feed and the map so both show the same
/// outings.
class FeedFilters extends ChangeNotifier {
  FeedTab tab = FeedTab.explore;
  TimeFilter? time;
  final Set<Category> categories = {};
  bool friendsGoing = false;
  FeedSort sort = FeedSort.soonest;

  /// Whether "Friends going" is narrowing what is shown. It is a chip on
  /// Explore only: Friends & Groups is your friends' outings already.
  bool get friendsGoingApplies => tab == FeedTab.explore && friendsGoing;

  void setTab(FeedTab value) {
    tab = value;
    notifyListeners();
  }

  /// Tapping the selected time chip again clears it.
  void toggleTime(TimeFilter value) {
    time = time == value ? null : value;
    notifyListeners();
  }

  void toggleCategory(Category value) {
    categories.contains(value) ? categories.remove(value) : categories.add(value);
    notifyListeners();
  }

  void toggleFriendsGoing() {
    friendsGoing = !friendsGoing;
    notifyListeners();
  }

  /// "See all friends' outings" on the Friends page: the feed on [value],
  /// with "Friends going" on (which narrows Explore; see
  /// [friendsGoingApplies]).
  void showFriendsGoing(FeedTab value) {
    tab = value;
    friendsGoing = true;
    notifyListeners();
  }

  void toggleSort() {
    sort = sort == FeedSort.soonest ? FeedSort.nearest : FeedSort.soonest;
    notifyListeners();
  }
}

class FiltersScope extends InheritedNotifier<FeedFilters> {
  const FiltersScope({super.key, required FeedFilters filters, required super.child})
      : super(notifier: filters);

  static FeedFilters of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FiltersScope>()!.notifier!;
}
