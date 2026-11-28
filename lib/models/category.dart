/// The fixed category list (F3). Must match the `category` Postgres enum
/// in supabase/migrations.
enum Category {
  food('Food'),
  errands('Errands'),
  trips('Trips'),
  study('Study'),
  active('Active'),
  social('Social'),
  events('Events'),
  other('Other');

  const Category(this.label);
  final String label;
}

/// How a user wants to hear about outings shared with them (F11).
enum NotifyChannel {
  app('App notification'),
  text('Text message'),
  call('Phone call');

  const NotifyChannel(this.label);
  final String label;
}

/// Feed time filters (F4).
enum TimeFilter {
  today('Today'),
  tomorrow('Tomorrow'),
  weekend('This weekend'),

  /// Not a window of time like the others: the outings that are over and
  /// have left the feed, by date, the most recent first.
  past('Past');

  const TimeFilter(this.label);
  final String label;
}

enum FeedTab { explore, friendsAndGroups }

enum FeedSort { soonest, nearest }

enum FriendStatus { self, none, requested, incoming, friends }
