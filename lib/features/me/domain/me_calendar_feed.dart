// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- the person's calendar outside the app: the name of a date in a file, and the address a calendar client
// subscribes to (served by the me-calendar-feed function from me_calendar_feed_read_v1, 1132). Pure Dart.
import '../../../core/calendar/calendar_uid.dart';
import 'me_calendar.dart';

/// What the address shows: the times the person is taken (the default), or every date with its title and business.
enum MeCalendarFeedDetail {
  busy('busy'),
  full('full');

  const MeCalendarFeedDetail(this.wire);

  final String wire;

  static MeCalendarFeedDetail of(String? wire) =>
      wire == full.wire ? full : busy;
}

/// The person's address as the server tells it. [token] is there only in the answer that made it: it is never shown
/// again.
class MeCalendarFeed {
  const MeCalendarFeed({
    required this.active,
    this.detail = MeCalendarFeedDetail.busy,
    this.busyLabel = '',
    this.madeAt,
    this.token,
  });

  static const none = MeCalendarFeed(active: false);

  final bool active;
  final MeCalendarFeedDetail detail;
  final String busyLabel;
  final DateTime? madeAt;
  final String? token;
}

/// Where the person's address is kept.
abstract interface class MeCalendarFeedRepository {
  Future<MeCalendarFeed> read();

  /// A new address (the one before no longer answers), shown once.
  Future<MeCalendarFeed> rotate({
    MeCalendarFeedDetail? detail,
    String? busyLabel,
  });

  /// What the address shows.
  Future<MeCalendarFeed> show(MeCalendarFeedDetail detail, {String? busyLabel});

  /// No address any more.
  Future<MeCalendarFeed> revoke();
}

/// The function that serves the addresses.
const _meCalendarFeedSlug = 'me-calendar-feed';

/// The address a calendar client subscribes to, on the backend at [backendUrl]: https, or null without a backend (the
/// Demo, tests) or a token.
Uri? meCalendarFeedUri(String backendUrl, String? token) {
  final base = Uri.tryParse(backendUrl.trim());
  if (token == null || base == null || !base.hasAuthority) return null;
  if (base.scheme != 'https' && base.scheme != 'http') return null;
  final path = base.path.replaceAll(RegExp(r'/+$'), '');
  return base.replace(
    path: '$path/functions/v1/$_meCalendarFeedSlug/$token.ics',
  );
}

/// The same address for the clients that open `webcal:` (Apple Calendar, Outlook).
Uri meCalendarWebcalUri(Uri feed) => feed.replace(scheme: 'webcal');

/// A date's name in the file and in the feed: the same for the same date, naming no row (as me_calendar_feed_read_v1).
String meCalendarUid(MeCalendarItem item) => calendarUid('deskilo-me|${item.key}');
