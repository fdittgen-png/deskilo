// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's own calendar: the dates of every business they are connected to, read one page at a time
// over a bounded period (me_calendar_v1). Pure Dart: the CLI and the tests read it as the app does.

/// What a date of the person's calendar is. A kind this app does not know is read as [unknown]: shown with its words
/// left out, never as a known kind.
enum MeCalendarKind {
  booking('booking'),
  attendedClass('class'),
  teaching('teaching'),
  request('request'),
  decision('decision'),
  invoice('invoice'),
  invoiceDue('invoice_due'),
  reminder('reminder'),

  /// #4735 M3 -- a meeting the person organises or is invited to: of no business.
  meeting('meeting'),
  unknown('');

  const MeCalendarKind(this.wire);

  final String wire;

  static MeCalendarKind of(String? wire) {
    for (final k in values) {
      if (k != unknown && k.wire == wire) return k;
    }
    return unknown;
  }

  /// A date of a document a business sent the person (not as its member).
  bool get received => this == invoice || this == invoiceDue || this == reminder;
}

/// Where a page ends: the next page starts after this item.
typedef MeCalendarCursor = ({DateTime at, String key});

/// One date of the person's calendar.
class MeCalendarItem {
  const MeCalendarItem({
    required this.kind,
    required this.id,
    required this.businessId,
    required this.business,
    required this.member,
    required this.at,
    required this.title,
    required this.key,
    this.until,
    this.state = '',
    this.amountMinor,
    this.currency,
    this.number,
  });

  final MeCalendarKind kind;
  final String id;
  /// Empty for a date of no business (a meeting).
  final String businessId;

  /// The business's name; empty for a date of no business.
  final String business;

  /// Whether the person is a member of that business: a member opens its page, anyone else the document received.
  final bool member;
  final DateTime at;
  final DateTime? until;
  final String title;
  final String state;

  /// Only on a document the person received.
  final int? amountMinor;
  final String? currency;
  final String? number;

  /// Its place in the order of the calendar, after its time.
  final String key;
}

/// One page of the calendar, and where the next one starts (null: it was the last).
class MeCalendarPage {
  const MeCalendarPage(this.items, {this.next});

  final List<MeCalendarItem> items;
  final MeCalendarCursor? next;
}

/// The person's calendar, read for the person only.
abstract interface class MeCalendarRepository {
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200});
}

/// The pages most a period is read in: a period beyond them is shown with what was read.
const _maxPages = 10;

/// Every date of [from]..[to], page after page, at most ten pages.
Future<List<MeCalendarItem>> readMeCalendar(MeCalendarRepository repository, DateTime from, DateTime to) async {
  final out = <MeCalendarItem>[];
  MeCalendarCursor? after;
  for (var i = 0; i < _maxPages; i++) {
    final page = await repository.page(from, to, after: after);
    out.addAll(page.items);
    after = page.next;
    if (after == null) break;
  }
  return out;
}
