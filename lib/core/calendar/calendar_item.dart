import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'class_role.dart';
// SPDX-License-Identifier: AGPL-3.0-or-later

/// The kinds of dated fact the calendar hub shows (#718). Wire names
/// match `calendar_items()` (0133) one for one.
enum CalendarKind {
  reservation('reservation'),
  checkIn('checkin'),
  checkOut('checkout'),
  event('event'),
  message('message'),
  invoice('invoice'),
  payment('payment'),
  consumption('consumption'),
  reminder('reminder'),

  /// #818 — the payment term of an OPEN invoice (issue date + the
  /// reminder rules' first delay): the day the money is expected.
  due('due'),

  /// #818 — a scheduled expense's occurrence falling due (#767).
  scheduled('scheduled'),

  /// #2569 — the premises lease's notice deadline and end, for the member
  /// responsible for it.
  lease('lease'),

  /// #3636 — a class: one the person booked or waits for, or, for who may
  /// manage the services, a scheduled session of the business.
  session('session'),

  /// #843 — somebody decided about an event: validated or refused. It
  /// sits at the moment of the DECISION, not of the event, because the
  /// two are often days apart and "when was this released" is the
  /// question the timeline is being asked.
  validation('validation'),

  /// #5012 -- a project's dated work: a recorded time or a task that carries its date and hour. The server's
  /// calendar never sends it: the app reads it from the projects and the hub shows it in its own section.
  project('project');

  const CalendarKind(this.wire);
  final String wire;

  static CalendarKind? fromWire(String? wire) =>
      values.where((k) => k.wire == wire).firstOrNull;

  /// The kinds that are somebody's MONEY — gated together by
  /// `may_view_member_finances()` and logged when read about others.
  bool get isMoney =>
      this == invoice ||
      this == payment ||
      this == consumption ||
      this == due ||
      this == scheduled;

  /// #818 — the three families the views colour and the legend names.
  CalendarGroup get group => switch (this) {
        reservation || checkIn || checkOut || reminder || session || project =>
          CalendarGroup.bookings,
        event || message || validation => CalendarGroup.activity,
        invoice || payment || consumption || due || scheduled || lease =>
          CalendarGroup.money,
      };
}

/// Whether the calendar offers [kind]'s chip: the decisions while they are on the timeline (#843), the classes while
/// the sessions are on (#3636), the projects' work to who may see the projects (#5012), every other kind always.
bool calendarKindOffered(
  CalendarKind kind, {
  required bool validations,
  required bool sessions,
  required bool projects,
}) => switch (kind) {
  CalendarKind.validation => validations,
  CalendarKind.session => sessions,
  CalendarKind.project => projects,
  _ => true,
};

/// #818 — what a marker on a day means at a glance: a booking or a
/// presence, an alert or a message, money.
enum CalendarGroup { bookings, activity, money }

/// Where a row leads when tapped. The hub never renders a dead end: a
/// fact you can see is a fact you can open (#718).
sealed class CalendarLink {
  const CalendarLink();

  static CalendarLink? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final id = json['id'] as String?;
    return switch ((json['type'], id)) {
      ('reservation', final String id) => ReservationLink(id),
      ('conversation', final String id) => ConversationLink(id),
      ('event', final String id) => EventLink(id),
      ('invoice', final String id) => InvoiceLink(id),
      ('ledger', _) => LedgerLink(json['period'] as String),
      // #3636 — a class: the classes for whoever booked it, the timetable for who runs it.
      ('session', final String id) => SessionLink(id, roster: JsonReader(json, context: 'calendar_link').isTrue('roster')),
      ('timetable', final String id) => SessionLink(id, staff: true),
      _ => null,
    };
  }
}

class ReservationLink extends CalendarLink {
  const ReservationLink(this.id);
  final String id;
}

class ConversationLink extends CalendarLink {
  const ConversationLink(this.id);
  final String id;
}

class EventLink extends CalendarLink {
  const EventLink(this.id);
  final String id;
}

class InvoiceLink extends CalendarLink {
  const InvoiceLink(this.id);
  final String id;
}

class LedgerLink extends CalendarLink {
  const LedgerLink(this.period);

  /// `yyyy-MM` — the Money tab opens on that month.
  final String period;
}

/// #3636 — a class: the timetable for who runs it ([staff]), its roster for who leads it ([roster]), else the classes
/// to book.
class SessionLink extends CalendarLink {
  const SessionLink(this.id, {this.staff = false, this.roster = false});
  final String id;
  final bool staff;

  /// The person leads the class: it opens who comes.
  final bool roster;
}

/// #5012 -- a project's dated work: the project's record.
class ProjectLink extends CalendarLink {
  const ProjectLink(this.id, {this.milestones = false});

  /// The project's id.
  final String id;

  /// Whether it leads to the project's milestones, not to its work.
  final bool milestones;
}

/// A member's own work on a project: their page Time, where they record it.
class MemberTimeLink extends CalendarLink {
  const MemberTimeLink(this.project);

  /// The project's id, by which the work of one project stands together.
  final String project;
}

/// #4418 -- the verb of an event or a decision row's `type.action` title:
/// what happened to it. A verb a newer server writes is [unknown] and shown
/// as written.
enum CalendarVerb {
  created,
  modified,
  cancelled,
  submitted,
  approved,
  rejected,

  /// #843 -- the two verbs a decision can carry.
  validated,
  refused,

  unknown;

  /// [raw] as this app reads it (the verb is its own name).
  static CalendarVerb fromWire(String raw) {
    for (final v in values) {
      if (v != unknown && v.name == raw) return v;
    }
    return unknown;
  }
}

/// A lease row's status when it marks the last day to give notice.
const _leaseNoticeDeadline = 'notice_deadline';

/// A decision row's status when the decision accepted.
const _decisionAccepted = 'accept';

/// #4418 -- a booking row's state (`reservations.status`), as a booking's calendar row names it.
enum CalendarBookingState {
  reserved('reserved'),
  checkedIn('checked_in'),
  completed('completed'),
  cancelled('cancelled'),
  released('released'),

  /// Not a booking state: another kind of row, or a state a newer server sent.
  unknown('');

  const CalendarBookingState(this.wire);
  final String wire;

  static CalendarBookingState of(String? wire) =>
      values.firstWhere((s) => s != unknown && s.wire == wire, orElse: () => unknown);
}

/// One dated fact, whatever its source.
class CalendarItem implements SystemStamped {
  const CalendarItem({
    required this.kind,
    required this.id,
    required this.at,
    required this.memberId,
    required this.title,
    this.until,
    this.body = '',
    this.status = '',
    this.amountCents,
    this.currency,
    this.category = '',
    this.link,
    this.role,
    this.allDay = false,
    this.system = SystemColumns.none,
  });

  /// #992 — the server's stamp on this row.
  @override
  final SystemColumns system;

  final CalendarKind kind;
  final String id;

  /// When it is or begins; for an [allDay] item the begin of the business's day.
  final DateTime at;
  final DateTime? until;

  /// It belongs to its day and has no hour to show.
  final bool allDay;
  final String memberId;
  final String title;
  final String body;
  final String status;
  final int? amountCents;
  final String? currency;
  final String category;
  final CalendarLink? link;

  /// How the person leads the class of a [CalendarKind.session] row; null when they do not.
  final ClassRole? role;

  /// A lease row marking the notice deadline, not the lease's end.
  bool get isLeaseNotice => status == _leaseNoticeDeadline;

  /// A decision row that accepted what it decided.
  bool get decisionAccepted => status == _decisionAccepted;

  /// A booking row's state.
  CalendarBookingState get bookingState => CalendarBookingState.of(status);

  factory CalendarItem.fromRow(Map<String, dynamic> row) => CalendarItem(
            system: SystemColumns.fromRow(row),
        kind: CalendarKind.fromWire(row['kind'] as String?) ??
            CalendarKind.event,
        id: row['id'] as String,
        at: DateTime.parse(row['at'] as String).toUtc(),
        until: row['until'] == null
            ? null
            : DateTime.parse(row['until'] as String).toUtc(),
        memberId: row['member_id'] as String? ?? '',
        title: row['title'] as String? ?? '',
        body: row['body'] as String? ?? '',
        status: row['status'] as String? ?? '',
        amountCents: row['amount_cents'] as int?,
        currency: row['currency'] as String?,
        category: row['category'] as String? ?? '',
        role: ClassRole.of(JsonReader(row, context: 'calendar_item').stringOrNull('role')),
        link: CalendarLink.fromJson(
          (row['link'] as Map?)?.cast<String, dynamic>(),
        ),
      );
}

/// The answer to one range query: the items, and the kinds the server
/// declined for this subject — so the screen can say "locked" rather
/// than show an empty list that reads like "nothing happened".
class CalendarPage {
  const CalendarPage({
    required this.subjectMemberId,
    required this.items,
    required this.locked,
  });

  final String subjectMemberId;
  final List<CalendarItem> items;
  final Set<CalendarKind> locked;

  factory CalendarPage.fromJson(Map<String, dynamic> json) {
    final r = JsonReader(json, context: 'calendar_page');
    return CalendarPage(
      subjectMemberId: r.stringOr('subject_member_id'),
      items: r.objects('items', (row) => CalendarItem.fromRow(row.json)),
      locked: {
        for (final k in r.strings('locked')) ?CalendarKind.fromWire(k),
      },
    );
  }

  static const empty = CalendarPage(subjectMemberId: '', items: [], locked: {});
}

/// What the hub asks for. Value-equal, so a Riverpod family caches per
/// query and a re-tap of the same day costs nothing.
class CalendarQuery {
  const CalendarQuery({
    required this.from,
    required this.to,
    this.kinds,
    this.memberId,
  });

  /// Half-open UTC range `[from, to)`.
  final DateTime from;
  final DateTime to;

  /// Null = every kind.
  final Set<CalendarKind>? kinds;

  /// Null = the caller.
  final String? memberId;

  @override
  bool operator ==(Object other) =>
      other is CalendarQuery &&
      other.from == from &&
      other.to == to &&
      other.memberId == memberId &&
      _sameKinds(other.kinds, kinds);

  static bool _sameKinds(Set<CalendarKind>? a, Set<CalendarKind>? b) {
    if (a == null || b == null) return a == b;
    return a.length == b.length && a.containsAll(b);
  }

  @override
  int get hashCode => Object.hash(
        from,
        to,
        memberId,
        kinds == null ? null : Object.hashAllUnordered(kinds!),
      );
}
