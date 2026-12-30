// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2313 — four years of a space's life, from January three years back to
// the end of this year: the members' weekly bookings (done in the past,
// reserved ahead), the public holidays the space closes on, a monthly bill
// per member with the payment that settled it, the charges behind it, a
// cleaning contract's monthly expense and the decisions taken along the
// way. Reports, BI, statements and the calendar all have years to show.
//
// Placed relative to the seeded instant, never a literal date. Today and
// tomorrow are left to the hand-written story (demo_booking_seed.dart),
// so the plan a visitor lands on still has a free seat.
import 'dart:math' show max;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/events/domain/event_decision.dart';
import '../../../features/events/domain/workspace_event.dart';
import '../../../features/money/domain/expense_schedule.dart';
import '../../../features/reservations/domain/reservation.dart';
import '../../../features/workspace/domain/closure_day.dart';
import '../../settings/setting_defaults.g.dart';
import '../../time/calendar_days.dart';
import '../data/demo_money.dart';
import '../data/event_repository.dart';
import '../data/floor_plan_repository.dart';
import '../data/reservation_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_clock.dart';
import 'demo_class_bookings.dart';
import 'demo_people_seed.dart';
import 'demo_session_seed.dart' show demoSessionHoldings;
import 'demo_space_seed.dart';

/// The first day the demo's history covers.
DateTime _demoHistoryStart(DateTime now) => DateTime(now.year - 3);

/// The last day it covers: the end of the seeded year.
DateTime _demoHistoryEnd(DateTime now) => DateTime(now.year, 12, 31);

/// One member's place in the history: when they joined, what they book
/// and what they pay.
class _Regular {
  const _Regular(
    this.memberId,
    this.name,
    this.joined,
    this.weekdays,
    this.from,
    this.to,
    this.monthlyCents,
  );
  final String memberId;
  final String name;
  final DateTime joined;
  final Set<int> weekdays;
  final int from;
  final int to;
  final int monthlyCents;
}

List<_Regular> _regulars(DateTime now, String windowSeat) => [
  _Regular(
    'member-1',
    'Ada Lindqvist',
    _demoHistoryStart(now),
    {DateTime.monday, DateTime.wednesday, DateTime.friday},
    9,
    18,
    18000,
  ),
  _Regular(
    'member-2',
    'Bruno Kessler',
    DateTime(now.year - 2),
    {DateTime.tuesday, DateTime.thursday},
    9,
    13,
    9000,
  ),
  _Regular(
    'member-3',
    'Chiara Rossi',
    DateTime(now.year - 1, 7),
    {DateTime.wednesday},
    13,
    18,
    18000,
  ),
];

/// The seat a regular takes. The invoices of the months [longAgo] state the plan alone, so Ada then had the desk that asks
/// no extra price; since last month she has the window, whose extra price no invoice states yet.
String _seatOf(String memberId, String windowSeat, {required bool longAgo}) => switch (memberId) {
  'member-1' => longAgo ? 'demo-seat-1' : windowSeat,
  'member-2' => 'demo-seat-1',
  _ => DemoSpace.studioSeats.last,
};

/// France's fixed public holidays, every year of the history.
void seedDemoHolidays(FakeWorkspaceRepository workspaces, DateTime now) {
  const fixed = [
    (1, 1),
    (5, 1),
    (5, 8),
    (7, 14),
    (8, 15),
    (11, 1),
    (11, 11),
    (12, 25),
  ];
  for (var y = now.year - 3; y <= now.year; y++) {
    for (final (m, d) in fixed) {
      workspaces.closureDays.add(
        ClosureDay(
          id: 'demo-holiday-$y-$m-$d',
          workspaceId: 'ws-1',
          day: DateTime(y, m, d),
          reason: 'Public holiday',
        ),
      );
    }
  }
}

/// The weekly bookings over the whole history.
void seedDemoHistoryBookings(
  FakeReservationRepository reservations,
  FakeFloorPlanRepository plan,
  FakeWorkspaceRepository workspaces,
  DateTime now,
) {
  final window = plan.seats.first.id;
  final today = demoDateOf(now); // #2327 — the space's calendar
  final lastMonth = DateTime(today.year, today.month - 1);
  final closed = {
    for (final c in workspaces.closureDays)
      DateTime(c.day.year, c.day.month, c.day.day),
  };
  // A member books one place at a time: a day they already hold a booking
  // on (the hand-written story) keeps that one.
  final taken = {
    for (final r in reservations.reservations)
      (r.memberId, demoDateOf(r.startsAt)),
  };
  final end = _demoHistoryEnd(now);
  final added = <Reservation>[];
  for (final regular in _regulars(now, window)) {
    for (
      var day = regular.joined;
      !day.isAfter(end);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      if (!regular.weekdays.contains(day.weekday)) continue;
      if (closed.contains(day)) continue;
      // Today and tomorrow belong to the story; the plan stays bookable.
      final offset = day.difference(today).inDays;
      if (offset == 0 || offset == 1) continue;
      if (taken.contains((regular.memberId, day))) continue;
      final starts = demoAt(day.year, day.month, day.day, regular.from);
      final ends = demoAt(day.year, day.month, day.day, regular.to);
      final past = day.isBefore(today);
      added.add(
        Reservation(
          id: 'demo-h-${regular.memberId}-${day.year}-${day.month}-${day.day}',
          workspaceId: 'ws-1',
          seatId: _seatOf(regular.memberId, window, longAgo: day.isBefore(lastMonth)),
          memberId: regular.memberId,
          startsAt: starts,
          endsAt: ends,
          status: past
              ? ReservationStatus.completed
              : ReservationStatus.reserved,
          checkedInAt: past ? starts : null,
          checkedOutAt: past ? ends : null,
        ),
      );
    }
  }
  reservations.reservations.addAll(added);
}

/// [base] after the 4 % the price rises every January of the history.
int demoMonthlyCents(int base, int year, DateTime now) =>
    (base * (1 + 0.04 * (year - _demoHistoryStart(now).year))).round();

String _period(DateTime d) => yearMonth(d.year, d.month);

/// The invoice number of [member]'s bill for the month of [issued]:
/// year, month and the member's place, so the archive reads in order.
String demoInvoiceNumber(DateTime issued, int memberIndex) =>
    'F-${yearMonth(issued.year, issued.month)}${twoDigits(memberIndex)}';

/// #4861 -- a member's monthly membership as the server bills it: the `subscription` line at its full rate (100 %), which
/// every document words in its own language with the month of the invoice's period. A business whose people pay for a
/// part of the month names their [percent], and one that charges VAT its rate [vatPercent].
InvoiceLine demoMembershipLine(int cents, {int percent = 100, double vatPercent = 0}) =>
    InvoiceLine(kind: 'subscription', label: '$percent', amountCents: cents, vatPercent: vatPercent);

/// A monthly bill per member for every month of the history before last
/// month (which the story issues), one still awaiting its second instalment.
void seedDemoHistoryMoney(DemoMoney money, DateTime now) {
  final lastMonth = DateTime(now.year, now.month - 1);
  for (final (index, regular) in _regulars(now, '').indexed) {
    for (
      var month = DateTime(regular.joined.year, regular.joined.month);
      month.isBefore(lastMonth);
      month = DateTime(month.year, month.month + 1)
    ) {
      final cents = demoMonthlyCents(regular.monthlyCents, month.year, now);
      final issued = DateTime(month.year, month.month, 28);
      final period = _period(month);
      final id = 'demo-h-inv-${regular.memberId}-$period';
      money.invoices.add(
        Invoice(
          id: id,
          workspaceId: 'ws-1',
          memberId: regular.memberId,
          number: demoInvoiceNumber(issued, index + 1),
          issuedAt: issued,
          period: period,
          title: period,
          lines: [demoMembershipLine(cents)],
          totalCents: cents,
          currency: 'EUR',
          memberName: regular.name,
          memberAddress: '',
          workspaceName: demoSpaceName,
          workspaceAddress: demoSpaceAddress,
          issuerName: 'Ada Lindqvist',
          signature: 'demo',
          dueOn: addCalendarDays(issued, 10),
        ),
      );
      money.ledger.add(
        LedgerEntry(
          id: 'demo-h-sub-${regular.memberId}-$period',
          memberId: regular.memberId,
          kind: LedgerKind.charge,
          category: LedgerCategory.subscription,
          amountCents: cents,
          description: 'Subscription',
          period: period,
          createdAt: issued,
        ),
      );
      // Keep last month's unmatched transfer separate. The previous bill
      // already has a confirmed instalment and is overdue on any demo date.
      final partial = regular.memberId == 'member-2' && month == DateTime(now.year, now.month - 2);
      final received = partial ? cents ~/ 2 : cents;
      final late = !partial && regular.memberId == 'member-2' && month.month.isEven;
      final paidOn = issued.add(Duration(days: late ? 19 : 4));
      final ledgerId = 'demo-h-pay-${regular.memberId}-$period';
      money.ledger.add(
        LedgerEntry(
          id: ledgerId,
          memberId: regular.memberId,
          kind: LedgerKind.credit,
          category: LedgerCategory.payment,
          amountCents: received,
          description: 'Bank transfer',
          period: period,
          createdAt: paidOn,
          occurredOn: paidOn,
        ),
      );
      money.usePayment(ledgerId, received);
      money.invoiceMatchesStore[id] = InvoiceMatch(
        invoiceId: id,
        paidCents: received,
        resolution: (partial ? MatchResolution.underAccepted : MatchResolution.exact).wire,
        paymentLedgerId: ledgerId,
        matchedAt: paidOn,
        byName: 'Ada Lindqvist',
      );
      final reminded = addCalendarDays(issued, 12);
      // #3292 — never a reminder dated after the Demo's now.
      if (late && !reminded.isAfter(now)) {
        money.invoiceReminders[id] = [reminded];
      }
    }
  }

  // The cleaning contract has run since the start of last year: every
  // past month's occurrence was added.
  for (
    var month = DateTime(now.year - 1);
    month.isBefore(DateTime(now.year, now.month));
    month = DateTime(month.year, month.month + 1)
  ) {
    money.expenseOccurrences.add(
      ExpenseOccurrence(
        id: 'demo-h-cleaning-${_period(month)}',
        scheduleId: 'demo-schedule-cleaning',
        workspaceId: 'ws-1',
        memberId: 'member-3',
        dueOn: month,
        amountCents: 12000,
        scheduleTitle: 'Cleaning service',
        scheduledAmountCents: 12000,
        status: OccurrenceStatus.added,
      ),
    );
  }
}

/// The decisions of the years: extra half-days asked each quarter, and
/// settled.
void seedDemoHistoryDecisions(FakeEventRepository events, DateTime now) {
  for (
    var month = DateTime(now.year - 2, 1, 15);
    month.isBefore(DateTime(now.year, now.month - 1));
    month = DateTime(month.year, month.month + 3, 15)
  ) {
    final id = 'demo-h-quota-${_period(month)}';
    final refused = month.month == 7;
    events.events.add(
      WorkspaceEvent(
        id: id,
        workspaceId: 'ws-1',
        type: EventType.quota,
        action: EventAction.submitted,
        actorMemberId: 'member-2',
        subjectMemberId: 'member-2',
        payload: {'half_days': 2, 'period': _period(month)},
        status: refused ? EventStatus.rejected : EventStatus.confirmed,
        createdAt: month,
        decidedAt: addCalendarDays(month, 1),
      ),
    );
    events.decisions.add(
      EventDecision(
        id: 'demo-h-decision-${_period(month)}',
        eventId: id,
        memberId: 'member-1',
        accept: !refused,
        decidedBySystem: false,
        decidedAt: addCalendarDays(month, 1),
      ),
    );
  }
}

// #3639 -- what the Demo's person was told about the classes they hold, as the server tells it once each: their place in
// Yoga flow is booked; a place in Pilates was held for them from the waiting list, then booked once they took it; the
// Barre class they had booked was called off, and the class its place had taken from their ten-class card went back to
// it (which is why the card still has seven). Each entry names the session and its times (the Demo's own classes, on the
// business's clock) and opens Classes on it.
/// The account entry of [type] about [session] starting at [start], told to [member] [daysAgo] days before [now].
WorkspaceEvent _sessionTold(
  EventType type,
  DemoClassDate session,
  int daysAgo,
  DateTime now, {
  String member = 'member-1',
}) => WorkspaceEvent(
  // one entry per notice: a session may be told of more than once, each time as another kind
  id: 'demo-session-notice-${type.dbName}-${session.sessionId}',
  workspaceId: 'ws-1',
  type: type,
  action: EventAction.created,
  actorMemberId: member,
  subjectMemberId: member,
  payload: {
    'notice_id': 'demo-notice-${session.sessionId}',
    'session_id': session.sessionId,
    'starts_at': session.startsAt.toIso8601String(),
    'ends_at': session.endsAt.toIso8601String(),
  },
  status: EventStatus.applied,
  createdAt: addCalendarDays(now, -daysAgo),
);

/// A called-off session's entry that says what paid for it comes back, as the server writes it when a pass or a
/// purchase paid for the place.
extension on WorkspaceEvent {
  WorkspaceEvent paidBack() => copyWith(payload: {...payload, 'paid_back': true});
}

/// Adds the session notices of the Demo's person to the Demo's [events].
void seedDemoSessionNotices(FakeEventRepository events, DateTime now) {
  final day = demoDateOf(now);
  events.events
    ..add(
      _sessionTold(
        EventType.sessionBooked,
        demoClassBooked(day),
        1,
        now,
      ),
    )
    ..add(
      _sessionTold(
        EventType.sessionPlaceOffered,
        demoClassGiven(day),
        1,
        now,
      ),
    )
    ..add(
      _sessionTold(
        EventType.sessionBooked,
        demoClassGiven(day),
        0,
        now,
      ),
    )
    ..add(
      _sessionTold(
        EventType.sessionCalledOff,
        demoClassCalledOff(day),
        1,
        now,
      ).paidBack(),
    )
    ..addAll(_passEndingNotices(now));
}

/// #3639 -- what the Demo's person is told of the passes they hold, by the server's rule: each holding that ends within
/// the default lead time and is not renewed, told on the day that window opened (today at the latest), naming the
/// holding, its name and its last day. The entry opens what they hold.
List<WorkspaceEvent> _passEndingNotices(DateTime now) {
  final today = demoDateOf(now);
  const lead = SettingDefaults.sessionsPassEndingLeadDays;
  return [
    for (final e in demoSessionHoldings(today).endingSoonOn(today, lead))
      WorkspaceEvent(
        id: 'demo-pass-notice-${e.id}',
        workspaceId: 'ws-1',
        type: EventType.sessionPassEnding,
        action: EventAction.created,
        actorMemberId: 'member-1',
        subjectMemberId: 'member-1',
        payload: {
          'notice_id': 'demo-notice-${e.id}',
          'entitlement_id': e.id,
          'pass': e.name,
          'valid_until': isoDay(e.validUntil!),
        },
        status: EventStatus.applied,
        createdAt: addCalendarDays(
          now,
          -max(0, lead - calendarDaysBetween(today, e.validUntil!)),
        ),
      ),
  ];
}

// What the Demo's teacher of Yoga flow (Chiara, who also asks for a substitute below) was told: Ada cancelled her place
// in tomorrow's class after its cancellation deadline -- the late cancellation among Ada's own bookings of the Demo.
// The entry opens that session's people.
/// Adds the teacher's notice of a late cancellation to the Demo's [events].
void seedDemoPractitionerNotices(FakeEventRepository events, DateTime now) {
  final day = demoDateOf(now);
  events.events.add(
    _sessionTold(
      EventType.sessionCancelledLate,
      demoClassCancelledLate(day),
      0,
      now,
      member: 'member-3',
    ),
  );
}

// #5255 -- a practitioner's request for a substitute waits for those who plan sessions: Chiara asks for one for her
// Yoga flow in three days, as the server files it (the session, its class and its times). The class keeps her until a
// planner changes it.
/// Adds the pending substitute request to the Demo's [events].
void seedDemoSubstituteRequest(FakeEventRepository events, DateTime now) {
  final day = demoDateOf(now);
  final asked = demoClassToReplace(day);
  events.events.add(
    WorkspaceEvent(
      id: 'demo-substitute',
      workspaceId: 'ws-1',
      type: EventType.sessionSubstitute,
      action: EventAction.submitted,
      actorMemberId: 'member-3',
      subjectMemberId: 'member-3',
      payload: {
        'session_id': asked.sessionId,
        'service': 'Yoga flow',
        'starts_at': asked.startsAt.toIso8601String(),
        'ends_at': asked.endsAt.toIso8601String(),
        'note': '',
      },
      status: EventStatus.pending,
      createdAt: now.subtract(const Duration(hours: 2)),
    ),
  );
}

/// Adds Chiara's request for a morning off, in a week from [now], to the Demo's [events]. It waits for whoever decides, and
/// says when she will be away and not why.
void seedDemoAbsenceRequest(FakeEventRepository events, DateTime now) {
  final day = demoDateOf(now);
  final from = demoAt(day.year, day.month, day.day + 7), to = demoAt(day.year, day.month, day.day + 7, 13);
  events.events.add(
    WorkspaceEvent(
      id: 'demo-absence',
      workspaceId: 'ws-1',
      type: EventType.memberAbsence,
      action: EventAction.submitted,
      actorMemberId: 'member-3',
      subjectMemberId: 'member-3',
      payload: {
        'absence_id': 'demo-absence-chiara',
        'starts_at': from.toUtc().toIso8601String(),
        'ends_at': to.toUtc().toIso8601String(),
        'extends': false,
      },
      status: EventStatus.pending,
      createdAt: now.subtract(const Duration(hours: 3)),
    ),
  );
}
