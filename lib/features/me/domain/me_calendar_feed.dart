// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- the person's calendar outside the app: a file of the period on screen, and an address a calendar client
// subscribes to (served by the me-calendar-feed function from me_calendar_feed_read_v1, 1132). Pure Dart.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import '../../../core/calendar/calendar_file_format.dart';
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

/// A date's UID in the file and in the feed: the same for the same date, naming no row (as me_calendar_feed_read_v1).
@visibleForTesting
String meCalendarUid(MeCalendarItem item) =>
    '${sha256.convert(utf8.encode('deskilo-me|${item.key}'))}@deskilo.app';

/// The product identifier of the person's calendar file.
const _meCalendarProdId = '-//DesKilo//Calendar//EN';

/// The file of [items]: each date with its title ([titleOf]) and business; an all-day item is its own day, and a date
/// without an end is a whole day too, the day [dayOf] gives it.
String meCalendarFileText(
  List<MeCalendarItem> items, {
  required DateTime now,
  required String Function(MeCalendarItem) titleOf,
  required DateTime Function(DateTime) dayOf,
}) => serializeCalendarEvents([
  for (final i in items)
    if (i.until case final until? when !i.allDay)
      CalendarSnapshot(
        uid: meCalendarUid(i),
        stampUtc: now.toUtc(),
        startUtc: i.at.toUtc(),
        endUtc: until.toUtc(),
        summary: titleOf(i),
        location: i.business,
        status: CalendarEventStatus.confirmed,
      )
    else if (i.day ?? dayOf(i.at) case final day)
      CalendarSnapshot(
        uid: meCalendarUid(i),
        stampUtc: now.toUtc(),
        startUtc: DateTime.utc(day.year, day.month, day.day),
        endUtc: DateTime.utc(day.year, day.month, day.day + 1),
        summary: titleOf(i),
        location: i.business,
        status: CalendarEventStatus.confirmed,
        allDay: true,
      ),
], prodId: _meCalendarProdId);
