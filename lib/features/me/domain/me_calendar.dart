// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's own calendar: the dates of every business they are connected to, read one page at a time
// over a bounded period (me_calendar_v1). Pure Dart: the CLI and the tests read it as the app does.

import '../../../core/calendar/class_role.dart';
import '../../../core/time/personal_day.dart';
import '../../events/domain/workspace_event.dart' show EventType;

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

  /// A project's dated work, its first day or its last, in a business whose project book the person may read; elsewhere the
  /// work that was given to them and the time they recorded.
  project('project'),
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

  /// What the person asked for, or what somebody decided on it: a record on the day it was written, and no day the person
  /// has to be somewhere, to pay or to work.
  bool get onRequest => this == request || this == decision;
}

/// How a date stands, read from the server's word for it; a word this app does not know leaves it settled.
enum MeCalendarStanding {
  settled,

  /// Somebody's word is awaited: an invitation not answered, a waiting list, a request.
  open,
  calledOff;

  static MeCalendarStanding of(String state) => switch (state) {
    'pending' || 'waiting' || 'offered' => open,
    'cancelled' => calledOff,
    _ => settled,
  };
}

/// How the invoice of a due day stands.
enum MeInvoiceDue {
  /// The amount of the date is still to pay.
  toPay('due'),

  /// A payment for all that is left waits for the business to accept it.
  waiting('waiting'),

  /// Nothing is to pay any more.
  settled('paid');

  const MeInvoiceDue(this.wire);

  /// The word the server writes as the item's state.
  final String wire;

  /// The standing [state] names; null for a word this app does not know.
  static MeInvoiceDue? of(String state) => values.where((d) => d.wire == state).firstOrNull;
}

/// Which date of a project a project's item is.
enum MeProjectDate {
  /// Work of the project: a time, a sale, a task.
  entry('entry'),

  /// The day the project starts.
  first('first'),

  /// The day it ends.
  last('last');

  const MeProjectDate(this.wire);

  /// The word the server writes as the item's state.
  final String wire;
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
    this.role,
    this.day,
    this.about,
    this.place,
    this.own = false,
    this.invoiceId,
    this.billedAs,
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

  /// The server's word: see [standing] and [mine].
  final String state;

  /// Only on a document the person received.
  final int? amountMinor;
  final String? currency;
  final String? number;

  /// How the person leads the class of a [MeCalendarKind.teaching] item; null where the server does not say.
  final ClassRole? role;

  /// The date of an all-day item, which is a day of its business and no hour: the same day on every clock. Null for an
  /// item at an hour.
  final DateTime? day;

  /// What a request or a decision is about; null for any other item, and where the server does not say.
  final EventType? about;

  /// Where the date takes place, when it says so.
  final String? place;

  /// Work of the person themselves in a business whose project book they do not read: it opens their page Time.
  final bool own;

  /// The invoice a date is about, as the server names it; null for another kind of date and from a server that does not say.
  final String? invoiceId;

  /// Whose invoice it is, as the business names them; null where nobody says.
  final String? billedAs;

  /// The invoice a tap opens: the one the server names, else the record of the date itself, which for a reminder is no invoice.
  String? get opensInvoice => switch (kind) {
    MeCalendarKind.invoice || MeCalendarKind.invoiceDue => invoiceId ?? id,
    _ => invoiceId,
  };

  /// How the invoice of a due day stands; null for another date, and from a server that names the whole amount whatever was paid.
  MeInvoiceDue? get dueStands =>
      kind == MeCalendarKind.invoiceDue && invoiceId != null ? MeInvoiceDue.of(state) : null;

  /// Whether the item is a day without an hour.
  bool get allDay => day != null;

  /// Which date of a project this is; null for another kind of item.
  MeProjectDate? get projectDate =>
      kind == MeCalendarKind.project ? MeProjectDate.values.where((d) => d.wire == state).firstOrNull : null;

  /// The day the item stands on in the person's calendar: its own day, or the day of its hour on the person's clock.
  DateTime get shownOn => day ?? personalDateOf(at);

  /// Its place in the order of the calendar, after its time.
  final String key;

  MeCalendarStanding get standing => MeCalendarStanding.of(state);

  /// A meeting the person organises: the only date they move from their own calendar.
  bool get mine => kind == MeCalendarKind.meeting && state == 'organiser';
}

/// One page of the calendar, and where the next one starts (null: it was the last).
class MeCalendarPage {
  const MeCalendarPage(this.items, {this.next});

  final List<MeCalendarItem> items;
  final MeCalendarCursor? next;
}

/// The dates a business named [business] puts on a person's calendar between [from] and [to].
typedef MeBusinessDates =
    Future<List<MeCalendarItem>> Function(String workspaceId, String business, DateTime from, DateTime to);

/// The person's calendar, read for the person only.
abstract interface class MeCalendarRepository {
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200});
}

/// The pages most a period is read in: a period beyond them is shown with what was read.
const _maxPages = 10;

/// The order items are shown in: by day, the all-day items at the head of theirs, then by hour.
int _compareShown(MeCalendarItem a, MeCalendarItem b) {
  final byDay = a.shownOn.compareTo(b.shownOn);
  if (byDay != 0) return byDay;
  if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
  final byHour = a.at.compareTo(b.at);
  return byHour != 0 ? byHour : a.key.compareTo(b.key);
}

/// Every date of [from]..[to], page after page, at most ten pages, in the order they are shown. The server does not know
/// the person's clock and answers an all-day item near an edge of the period too: those of another day are left out here.
Future<List<MeCalendarItem>> readMeCalendar(MeCalendarRepository repository, DateTime from, DateTime to) async {
  final out = <MeCalendarItem>[];
  MeCalendarCursor? after;
  for (var i = 0; i < _maxPages; i++) {
    final page = await repository.page(from, to, after: after);
    out.addAll(page.items);
    after = page.next;
    if (after == null) break;
  }
  final first = personalDateOf(from);
  final end = deviceWall(to);
  bool inPeriod(DateTime day) => !day.isBefore(first) && day.isBefore(end);
  return [
    for (final i in out)
      if (!i.allDay || inPeriod(i.shownOn)) i,
  ]..sort(_compareShown);
}
