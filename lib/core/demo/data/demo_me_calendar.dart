// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the Demo person's own calendar, read from the Demo itself as me_calendar_v1 reads the server: in each
// house where the persona is an active member, their bookings (not a cancelled one); from a business that bills them
// through a grant they accepted and that stands (Kessler Conseil, for Lindner Beratung), the invoices they received on
// their issue and due days, with whose they are, their amounts, on a due day what is still to pay, and the reminders sent. And what they asked for in a house, while it
// waits and once it is decided, with what it is about and no title. Ordered by when, then kind, then id,
// one page at a time. And the persona's meetings (#4735 M3); the classes they lead; and in a house of their own whose
// project book is on, its projects' work, first and last days, and in the house they work in the work given to them.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;

import '../../../features/me/domain/me_calendar.dart';
import '../../calendar/class_role.dart';
import '../demo_fixture.dart';
import '../demo_spaces.dart';
import 'demo_me_meetings.dart';
import 'demo_money.dart';
import 'demo_sessions.dart' show demoClassesLedBy, demoPractitionerOf, demoSessionCalendarNow;
import 'fake_billing_access.dart';
import 'money/demo_payment_apply.dart' show demoInvoiceBalance;

class DemoMeCalendarRepository implements MeCalendarRepository {
  DemoMeCalendarRepository(this.fixture, this.grants, {this.meetings, this.projects, this.ownWork});

  final DemoFixture fixture;
  final FakeBillingAccessRepository grants;

  /// #4735 M3 -- the persona's meetings, of no business.
  final DemoMeMeetings? meetings;

  /// The projects of a business the persona owns, where the app is assembled; null leaves them out.
  final MeBusinessDates? projects;

  /// The persona's own work in the house they came from, where they do not read its project book; null leaves it out.
  final MeBusinessDates? ownWork;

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

  /// What the persona asked for in each house where it is an active member: a request that waits, on the day it was made,
  /// and one that was decided, on the day of the decision. Each says what it is about and has no title.
  Iterable<MeCalendarItem> _asked(DateTime from, DateTime to) sync* {
    for (final key in DemoSpaceKey.values) {
      if (!_memberOf(key)) continue;
      final space = fixture.space(key), mine = space.workspaces.myMember;
      for (final e in space.events.events) {
        final at = e.isPending ? e.createdAt : e.decidedAt;
        if (e.actorMemberId != mine.id || e.workspaceId != key.id) continue;
        if (at == null || at.isBefore(from) || !at.isBefore(to)) continue;
        final kind = e.isPending ? MeCalendarKind.request : MeCalendarKind.decision;
        yield MeCalendarItem(
          kind: kind,
          id: e.id,
          businessId: key.id,
          business: _name(key.id),
          member: true,
          at: at,
          title: '',
          state: e.status.name,
          about: e.type,
          key: '${kind.wire}:${e.id}',
        );
      }
    }
  }

  /// The invoices of the subjects the persona holds a grant for, also in a house it is a member of; its own record there is
  /// not received.
  Iterable<(String, Invoice, DemoMoney)> _receivedInvoices() sync* {
    for (final (:workspaceId, :subjectId) in grants.heldBy(fixture.profiles.myUserId)) {
      final key = DemoSpaceKey.of(workspaceId);
      if (_memberOf(key) && fixture.space(key).workspaces.myMember.id == subjectId) continue;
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

  /// How the due day of [invoice] stands and what is still to pay on it, from the one balance of the Demo.
  static (MeInvoiceDue, int?) _dueOf(DemoMoney money, Invoice invoice) {
    final balance = demoInvoiceBalance(money, invoice);
    if (balance.toCollect > 0) return (MeInvoiceDue.toPay, balance.toCollect);
    return (balance.waiting > 0 ? MeInvoiceDue.waiting : MeInvoiceDue.settled, null);
  }

  /// The documents the persona received, on their dates in [from]..[to].
  Iterable<MeCalendarItem> _received(DateTime from, DateTime to) sync* {
    for (final (ws, i, money) in _receivedInvoices()) {
      for (final (kind, at) in _datesOf(i, money)) {
        if (at.isBefore(from) || !at.isBefore(to)) continue;
        final reminder = kind == MeCalendarKind.reminder;
        final id = reminder ? '${i.id}@${at.toIso8601String()}' : i.id;
        final due = kind == MeCalendarKind.invoiceDue ? _dueOf(money, i) : null;
        yield MeCalendarItem(
          kind: kind,
          id: id,
          businessId: ws,
          business: _name(ws),
          member: _memberOf(DemoSpaceKey.of(ws)),
          at: at,
          title: i.title,
          state: due?.$1.wire ?? '',
          invoiceId: i.id,
          billedAs: grants.customerOf(ws, i.memberId)?.displayName,
          amountMinor: due != null ? due.$2 : (reminder ? null : i.totalCents),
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

  /// Whether the persona may read the project book of the house [key]: their own, with the book on.
  bool _readsProjects(DemoSpaceKey key) =>
      _memberOf(key) &&
      fixture.space(key).workspaces.myMember.isOwner &&
      fixture.workspaces.workspaces.any(
        (w) => w.id == key.id && w.featureFlags['standaloneInvoicing'] == true,
      );

  /// The houses of the persona that give classes: another one is not opened for them.
  Iterable<DemoSpaceKey> get _givingClasses =>
      const [DemoSpaceKey.home, DemoSpaceKey.studio].where(_memberOf);

  /// The classes the persona leads in each house where they are an active member, as teacher or organiser.
  Future<List<MeCalendarItem>> _teaching(DateTime from, DateTime to) async => [
    for (final key in _givingClasses)
      if (demoPractitionerOf(key.id, fixture.space(key).workspaces.myMember.id) case final me?)
        for (final (session: c, :role) in await demoClassesLedBy(fixture.space(key).money, me))
          if (c.startsAt.isBefore(to) && c.endsAt.isAfter(from))
            MeCalendarItem(
              kind: MeCalendarKind.teaching, id: c.id, businessId: key.id, business: _name(key.id), member: true,
              at: c.startsAt, until: c.endsAt, title: c.serviceName, state: 'scheduled', role: ClassRole.of(role.wire),
              key: '${MeCalendarKind.teaching.wire}:${c.id}',
            ),
  ];

  /// The classes the persona booked in each house where they are an active member.
  Future<List<MeCalendarItem>> _attending(DateTime from, DateTime to) async => [
    for (final key in _givingClasses)
      for (final c in await demoSessionCalendarNow(
        fixture.space(key).money,
        key == DemoSpaceKey.home ? fixture.actor.memberId : fixture.space(key).workspaces.myMember.id,
      ))
        if (c.at.isBefore(to) && (c.until ?? c.at).isAfter(from))
          MeCalendarItem(
            kind: MeCalendarKind.attendedClass, id: c.id, businessId: key.id,
            business: _name(key.id), member: true, at: c.at, until: c.until,
            title: c.title, state: c.status, key: 'class:${key.id}:${c.id}',
          ),
  ];

  /// The projects of each house whose project book the persona may read.
  Future<List<MeCalendarItem>> _projects(DateTime from, DateTime to) async => [
    if (projects case final read?)
      for (final key in DemoSpaceKey.values)
        if (_readsProjects(key)) ...await read(key.id, _name(key.id), from, to),
    // the rights of the house the persona came from are the only ones the Demo's project book is asked with
    if (ownWork case final read? when _memberOf(DemoSpaceKey.home) && !_readsProjects(DemoSpaceKey.home))
      ...await read(DemoSpaceKey.home.id, _name(DemoSpaceKey.home.id), from, to),
  ];

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async {
    final all = [
      ...await _attending(from, to),
      ..._bookings(from, to), ..._asked(from, to), ..._received(from, to), ..._meetings(from, to),
      ...await _teaching(from, to), ...await _projects(from, to)]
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
