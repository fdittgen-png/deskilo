// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the Demo person's own calendar, read from the Demo itself as me_calendar_v1 reads the server: in each
// house where the persona is an active member, their bookings (not a cancelled one); from a business that bills them
// through a grant they accepted and that stands (Kessler Conseil, for Lindner Beratung), the invoices they received on
// their issue and due days, with their amounts, and the reminders sent for them. Ordered by when, then kind, then id,
// one page at a time. And the persona's meetings (#4735 M3); the classes they teach; and in a house of their own whose
// project book is on, its projects' work, first and last days.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;

import '../../../features/me/domain/me_calendar.dart';
import '../../../features/projects/domain/project.dart';
import '../../../features/sessions/domain/session_plan.dart';
import '../../calendar/class_role.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart' show demoFirstSpaceId;
import '../demo_spaces.dart';
import 'demo_me_meetings.dart';
import 'demo_money.dart';
import 'demo_sessions.dart' show demoPractitionerOf, demoSessionCalendar;
import 'fake_billing_access.dart';

class DemoMeCalendarRepository implements MeCalendarRepository {
  DemoMeCalendarRepository(this.fixture, this.grants, {this.meetings, this.projectBook, this.plan});

  final DemoFixture fixture;
  final FakeBillingAccessRepository grants;

  /// #4735 M3 -- the persona's meetings, of no business.
  final DemoMeMeetings? meetings;

  /// The project book of a business, as its projects' page reads it; null leaves the projects out.
  final Future<ProjectBook> Function(String workspaceId)? projectBook;

  /// The Demo's timetable, for the classes the persona teaches; null leaves them out.
  final SessionPlanReader? plan;

  String _name(String workspaceId) =>
      [
        for (final w in fixture.workspaces.workspaces)
          if (w.id == workspaceId) w.name,
      ].firstOrNull ??
      DemoSpaceKey.of(workspaceId).label;

  /// Whether the persona is an active member of the house [key].
  bool _memberOf(DemoSpaceKey key) {
    final mine = fixture.space(key).workspaces.myMember;
    return mine.userId == fixture.profiles.myUserId && mine.workspaceId == key.id && mine.status.name == 'active';
  }

  /// The persona's bookings in each house where it is an active member.
  Iterable<MeCalendarItem> _bookings(DateTime from, DateTime to) sync* {
    for (final key in DemoSpaceKey.values) {
      if (!_memberOf(key)) continue;
      final mine = fixture.space(key).workspaces.myMember;
      for (final r in fixture.spaceReservations.at(key).reservations) {
        if (r.memberId != mine.id || r.status.name == 'cancelled') continue;
        if (!r.startsAt.isBefore(to) || !r.endsAt.isAfter(from)) continue;
        yield MeCalendarItem(
          kind: MeCalendarKind.booking,
          id: r.id,
          businessId: key.id,
          business: _name(key.id),
          member: true,
          at: r.startsAt,
          until: r.endsAt,
          title: r.spaceLabel ?? '',
          state: r.status.name,
          key: '${MeCalendarKind.booking.wire}:${r.id}',
        );
      }
    }
  }

  /// The invoices of the subjects the persona holds a grant for, in businesses it is not a member of (a business it
  /// belongs to shows its own dates, not as received).
  Iterable<(String, Invoice, DemoMoney)> _receivedInvoices() sync* {
    for (final (:workspaceId, :subjectId) in grants.heldBy(fixture.profiles.myUserId)) {
      final key = DemoSpaceKey.of(workspaceId);
      if (_memberOf(key)) continue;
      final money = fixture.spaceMoney.at(key);
      for (final i in money.invoices) {
        if (i.memberId == subjectId && !i.isVoided && i.number.isNotEmpty) yield (workspaceId, i, money);
      }
    }
  }

  /// An invoice's dates: its issue, its due day, and each reminder sent for it.
  static Iterable<(MeCalendarKind, DateTime)> _datesOf(Invoice i, DemoMoney money) sync* {
    yield (MeCalendarKind.invoice, i.issuedAt);
    if (i.dueOn case final due?) yield (MeCalendarKind.invoiceDue, due);
    for (final sent in money.invoiceReminders[i.id] ?? const <DateTime>[]) {
      yield (MeCalendarKind.reminder, sent);
    }
  }

  /// The documents the persona received, on their dates in [from]..[to].
  Iterable<MeCalendarItem> _received(DateTime from, DateTime to) sync* {
    for (final (ws, i, money) in _receivedInvoices()) {
      for (final (kind, at) in _datesOf(i, money)) {
        if (at.isBefore(from) || !at.isBefore(to)) continue;
        final reminder = kind == MeCalendarKind.reminder;
        final id = reminder ? '${i.id}@${at.toIso8601String()}' : i.id;
        yield MeCalendarItem(
          kind: kind,
          id: id,
          businessId: ws,
          business: _name(ws),
          member: false,
          at: at,
          title: i.title,
          amountMinor: reminder ? null : i.totalCents,
          currency: i.currency,
          number: i.number,
          key: '${kind.wire}:$id',
        );
      }
    }
  }

  /// The persona's meetings: of no business.
  Iterable<MeCalendarItem> _meetings(DateTime from, DateTime to) sync* {
    for (final m in meetings?.calendarMeetings(from, to) ?? const <Never>[]) {
      yield MeCalendarItem(
        kind: MeCalendarKind.meeting,
        id: m.id,
        businessId: '',
        business: '',
        member: true,
        at: m.startsAt,
        until: m.endsAt,
        title: m.title,
        state: m.state,
        key: '${MeCalendarKind.meeting.wire}:${m.id}',
      );
    }
  }

  /// The classes the persona teaches in each house where they are an active member.
  Future<List<MeCalendarItem>> _teaching(DateTime from, DateTime to) async => [
    if (plan case final plan?)
      for (final key in DemoSpaceKey.values)
        if (_memberOf(key))
          if (demoPractitionerOf(key.id, fixture.space(key).workspaces.myMember.id) case final me?)
            for (final s in await plan.sessions(key.id, from: from.subtract(const Duration(days: 1)), to: to))
              if (s.practitionerId == me && s.state != PlannedSessionState.cancelled && s.endsAt.isAfter(from) && s.startsAt.isBefore(to))
                MeCalendarItem(
                  kind: MeCalendarKind.teaching,
                  id: s.id,
                  businessId: key.id,
                  business: _name(key.id),
                  member: true,
                  at: s.startsAt,
                  until: s.endsAt,
                  title: s.serviceName,
                  state: s.state.name,
                  role: ClassRole.teacher,
                  key: '${MeCalendarKind.teaching.wire}:${s.id}',
                ),
  ];

  /// Whether the persona may read the project book of the house [key]: their own, with the book on.
  bool _readsProjects(DemoSpaceKey key) =>
      _memberOf(key) &&
      fixture.space(key).workspaces.myMember.isOwner &&
      fixture.workspaces.workspaces.any((w) => w.id == key.id && w.featureFlags['standaloneInvoicing'] == true);

  /// The projects of each house whose project book the persona may read.
  Future<List<MeCalendarItem>> _projects(DateTime from, DateTime to) async => [
    if (projectBook case final read?)
      for (final key in DemoSpaceKey.values)
        if (_readsProjects(key)) ...meProjectItems(await read(key.id), key.id, _name(key.id), from, to),
  ];

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async {
    final classes = demoSessionCalendar(fixture.money, fixture.actor.memberId);
    final all = [
      for (final c in classes)
        if (c.at.isBefore(to) && (c.until ?? c.at).isAfter(from))
          MeCalendarItem(
            kind: MeCalendarKind.attendedClass, id: c.id, businessId: demoFirstSpaceId,
            business: _name(demoFirstSpaceId), member: true, at: c.at, until: c.until,
            title: c.title, state: c.status, key: 'class:${c.id}',
          ),
      ..._bookings(from, to), ..._received(from, to), ..._meetings(from, to), ...await _teaching(from, to), ...await _projects(from, to)]
      ..sort((a, b) {
        final c = a.at.compareTo(b.at);
        return c != 0 ? c : a.key.compareTo(b.key);
      });
    final rest = [
      for (final i in all)
        if (after == null || i.at.isAfter(after.at) || (i.at == after.at && i.key.compareTo(after.key) > 0)) i,
    ];
    if (rest.length <= limit) return MeCalendarPage(rest);
    final page = rest.take(limit).toList();
    return MeCalendarPage(page, next: (at: page.last.at, key: page.last.key));
  }
}

/// The dates of [book] in the business [businessId] named [business] that touch [from]..[to], as me_calendar_page answers
/// them: the work at its hour or for its day, each project's first day, and its last when it has one. The title alone.
List<MeCalendarItem> meProjectItems(ProjectBook book, String businessId, String business, DateTime from, DateTime to) {
  MeCalendarItem item(String project, String title, MeProjectDate date, String key, {DateTime? day, DateTime? at, DateTime? until}) =>
      MeCalendarItem(
        kind: MeCalendarKind.project,
        id: project,
        businessId: businessId,
        business: business,
        member: true,
        at: at ?? day!,
        until: until,
        day: day,
        title: title,
        state: date.wire,
        key: '${MeCalendarKind.project.wire}:$key',
      );
  // a day is answered a little around the period, as the server does: the reader keeps the days of theirs
  bool near(DateTime day) =>
      day.subtract(const Duration(hours: 14)).isBefore(to) && day.add(const Duration(hours: 36)).isAfter(from);
  return [
    for (final e in book.entries)
      if (e.atTime case final at?) ...[
        if (at.add(Duration(minutes: e.minutes)) case final until when at.isBefore(to) && until.isAfter(from))
          item(e.project, e.label, MeProjectDate.entry, e.id, at: at, until: until),
      ] else if (DateTime.parse(e.day) case final day when near(day))
        item(e.project, e.label, MeProjectDate.entry, e.id, day: day),
    for (final p in book.projects) ...[
      if (DateTime.parse(p.starts) case final day when near(day)) item(p.id, p.title, MeProjectDate.first, '${p.id}:first', day: day),
      if (p.ends case final ends?)
        if (DateTime.parse(ends) case final day when near(day)) item(p.id, p.title, MeProjectDate.last, '${p.id}:last', day: day),
    ],
  ];
}
