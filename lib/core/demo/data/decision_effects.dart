// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3291 — what a decided request changes in its space's other stores, the
// effects respond_to_event applies on a server (0101; the reservation
// rule of 0113). Before, a Demo approval only changed the request's
// status: the booking a deletion was approved for stayed on the plan, an
// approved join left the member waiting, an approved expense was never
// credited. An accepted request for extra half-days records the month's
// extension (#4843), which the statement and what the member holds count.
// A payout of a credit note is paid when it is approved, and can be asked
// for again when it is refused. A payment matched to an invoice counts when it
// is approved, and goes with the credit it kept when it is refused.
// The rest of an invoice is given up when that is approved.
// A decided price deal applies or ends, and one taken back ends (0137).
// Effects the Demo does not hold a store for stay the request's status,
// named in the audit.
import 'dart:math';

import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/fee_band.dart';
import '../../../features/workspace/domain/new_member_defaults.dart';
import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../demo_fixture.dart';
import '../demo_spaces.dart';
import 'demo_booking_refusal.dart';
import 'demo_events_domain.dart';
import 'demo_money.dart';
import 'demo_workspace_domain.dart';
import 'event_repository.dart';
import 'money/demo_charge_bills.dart';
import 'money/demo_credit_note_refund.dart';
import 'money/demo_payment_apply.dart' show demoInvoiceBalance, demoStillDue;
import 'money/demo_waiting_match.dart';
import 'reservation_repository.dart';
import 'workspace_repository.dart';

/// Wires [events] so a decision reaches [reservations], [workspaces] and
/// [money] of the same space, as of [now].
void wireDecisionEffects(
  FakeEventRepository events, {
  required FakeReservationRepository reservations,
  required FakeWorkspaceRepository workspaces,
  required DemoMoney money,
  required DateTime Function() now,
}) {
  var next = 1;
  void cancel(String? id, Set<ReservationStatus> from) {
    final i = reservations.reservations.indexWhere((r) => r.id == id);
    if (i < 0 || !from.contains(reservations.reservations[i].status)) return;
    reservations.reservations[i] = reservations.reservations[i].copyWith(status: ReservationStatus.cancelled);
  }

  Future<void> memberStatus(String? id, MemberStatus to) async {
    final rows = [workspaces.myMember, ...workspaces.otherMembers];
    final m = rows.where((r) => r.id == id).firstOrNull;
    if (m != null && m.status == MemberStatus.pending) await workspaces.applyMemberStatus(m.id, to);
  }
  // A refused request to join ends the wait: the person leaves.
  Future<void> refusedJoin(WorkspaceEvent e) async {
    if (e.type == EventType.memberJoin) await memberStatus(e.subjectMemberId, MemberStatus.exited);
  }


  // #4840 -- approving a join decides its pending request, as the server does.
  workspaces.decideJoinRequest = (memberId, {required approve}) async {
    final request = events.events
        .where((e) =>
            e.type == EventType.memberJoin && e.subjectMemberId == memberId && e.status == EventStatus.pending)
        .firstOrNull;
    if (request == null) return false;
    await events.respond(request.id, accept: approve);
    return true;
  };

  String ledger(WorkspaceEvent e, LedgerKind kind, LedgerCategory category, int cents, String text,
      {DateTime? occurredOn, String? period}) {
    final at = now();
    final id = 'decided-${e.id}-${next++}';
    money.ledger.add(LedgerEntry(
      id: id,
      memberId: e.subjectMemberId,
      kind: kind,
      category: category,
      amountCents: cents,
      description: text,
      period: period ?? e.payload['period'] as String? ?? yearMonth(at.year, at.month),
      createdAt: at,
      occurredOn: occurredOn,
      // #4165 — a declared payment of invoices without a month keeps its mode
      allocationMode: e.payload['allocation_mode'] as String? ?? 'legacy',
    ));
    return id;
  }

  _wireShareRequests(events, workspaces, now);
  _wireStatusRequests(events, workspaces, now);
  _wireNewMemberPlan(workspaces, money);

  // a proposal taken back ends as a refused one does, and a payment frees the invoices it named
  events.onWithdrawn = (e) {
    endDemoDeal(e, money, accepted: false);
    _refundDecided(money, e, accepted: false);
    money.claims.remove(e.id);
  };
  reservations
    ..onCancelled = events.endBookingRequest
    ..refuseUndecided = _refuseUndecided(events);

  int intOf(Object? v) => (v as num?)?.toInt() ?? 0;

  events
    ..beforeRejecting = ((e) => demoRefuseTakenCredit(money, e))
    ..beforeConfirming = ((e) {
      demoRefuseClosedPayment(money, e);
      _refuseWaitingWriteOff(money, e);
      _refuseStaleRole(workspaces, e);
      _refuseForWhoWaits(workspaces, e);
    })
    ..onDecided = (e, {required accepted}) async {
    endDemoDeal(e, money, accepted: accepted);
    _refundDecided(money, e, accepted: accepted);
    demoMatchDecided(money, e, accepted: accepted);
    _writeOffDecided(money, e, accepted: accepted);
    await _plannedPauseDecided(e, workspaces, accepted: accepted);
    if (!accepted) {
      // A refusal frees what the request held, and ends a waiting join.
      cancel(e.reservationId, const {ReservationStatus.reserved, ReservationStatus.checkedIn});
      // a refused declaration frees the invoices it named (0797)
      money.claims.remove(e.id);
      await refusedJoin(e);
      return;
    }
    _roleAgreed(workspaces, e);
    await _applyTerms(e, workspaces);
    switch (e.type) {
      case EventType.memberJoin:
        await _letInAgain(e, workspaces);
        await memberStatus(e.subjectMemberId, MemberStatus.active);
      case EventType.reservationDelete:
        cancel(e.payload['reservation_id'] as String? ?? e.reservationId,
            const {ReservationStatus.reserved, ReservationStatus.checkedIn, ReservationStatus.completed});
      case EventType.payment:
        // A confirmed payment is a credit dated the day the money moved.
        final note = e.payload['note'] as String? ?? '';
        final credit = ledger(e, LedgerKind.credit, LedgerCategory.payment, intOf(e.payload['amount_cents']),
            note, occurredOn: DateTime.tryParse(e.payload['paid_on'] as String? ?? ''));
        await _applyDeclared(money, e, credit, note, intOf(e.payload['amount_cents']));
        await money.onPaymentCredited?.call(e.id, credit);
      case EventType.expense:
        ledger(e, LedgerKind.credit, LedgerCategory.expense, intOf(e.payload['amount_cents']), _expenseNote(e));
      case EventType.quota:
        _grantExtraHalfDays(e, money, now());
      case EventType.serviceCharge:
        final (:cents, :quantity) = _serviceCharge(e);
        // the bill of its month may have gone out while it waited: the acceptance decides, as on the server
        final bill = demoAcceptedServiceMonth(money, e);
        ledger(e, LedgerKind.charge, LedgerCategory.service, cents, '${e.payload['name']} x$quantity',
            occurredOn: bill.day, period: bill.period);
        // #4904 -- a product consumed leaves the stock, as the server's confirmation takes it (1183)
        if (e.payload['service_id'] case final String item when quantity > 0) {
          final goods = (eventId: e.id, itemId: item, quantity: quantity);
          money.consumedGoods.add(goods);
          money.onConsumedGoods?.call(goods);
        }
      default:
        break;
    }
  };
}

/// A yes to a change of a role is refused once the change can no longer be made.
void _refuseStaleRole(FakeWorkspaceRepository workspaces, WorkspaceEvent e) => workspaces.roleChanges?.beforeAgreed(e);

/// A role changes once somebody agreed to it.
void _roleAgreed(FakeWorkspaceRepository workspaces, WorkspaceEvent e) => workspaces.roleChanges?.agreed(e);

/// A payout of a credit note is paid once it is approved; a part that waited counts then, and goes when it is refused or
/// taken back. A collective invoice that is refused lets its invoices go.
void _refundDecided(DemoMoney money, WorkspaceEvent e, {required bool accepted}) {
  if (e.type == EventType.refund && accepted) demoRefundApproved(money, e.payload);
  if (e.type == EventType.invoicePayment && e.payload['kind'] == 'settlement' && !accepted) {
    demoSettlementRefused(money, e.payload);
  }
  if (e.type == EventType.invoicePayment && e.payload['resolution'] == MatchResolution.refunded.wire) {
    demoRefundPartDecided(money, e.payload['invoice_id'], accepted: accepted);
  }
}

/// The invoice whose rest [request] asks to give up; null for a request of another kind.
Invoice? _writtenOff(DemoMoney m, WorkspaceEvent request) => request.type != EventType.invoiceWriteoff
    ? null
    : m.invoices.where((i) => i.id == request.payload['invoice_id']).firstOrNull;

/// Refuses (DKI17) to approve the write-off [request] while a payment of its invoice waits, which may have come after the
/// request: it goes on waiting until that payment is decided.
void _refuseWaitingWriteOff(DemoMoney m, WorkspaceEvent request) {
  final invoice = _writtenOff(m, request);
  if (invoice == null) return;
  final waiting = demoInvoiceBalance(m, invoice).waiting;
  if (waiting <= 0) return;
  throw PostgrestException(
    message: 'a payment of this invoice waits for its approval',
    code: DkCode.dki17,
    details: '{"waiting_cents": $waiting}',
  );
}

/// Gives up the rest of the invoice of [request] when it is approved: its match says since when. A match that was paid
/// whole meanwhile, or whose rest was given up already, stays as it is, and so does every match when it is refused.
void _writeOffDecided(DemoMoney m, WorkspaceEvent request, {required bool accepted}) {
  final invoice = accepted ? _writtenOff(m, request) : null;
  final match = invoice == null ? null : m.invoiceMatchesStore[invoice.id];
  if (match == null || match.settles != MatchResolution.underAccepted || match.writeoffAt != null) return;
  m.invoiceMatchesStore[match.invoiceId] = match.copyWith(writeoffAt: m.clock());
}

/// A change of plan waits in [events] where the business has a rule for it, as
/// request_subscription_change has it.
void _wireShareRequests(FakeEventRepository events, FakeWorkspaceRepository workspaces, DateTime Function() now) {
  workspaces.askShareChange = (memberId, {required before, required after}) {
    if (!events.policies.any((p) => p.eventType == EventType.subscriptionChange.dbName)) return false;
    events.events.add(WorkspaceEvent(
      id: 'share-${events.events.length + 1}',
      workspaceId: events.workspaceId,
      type: EventType.subscriptionChange,
      action: EventAction.submitted,
      actorMemberId: events.respondingMemberId,
      subjectMemberId: memberId,
      payload: {'member_id': memberId, 'before': before, 'after': after},
      status: EventStatus.pending,
      createdAt: now(),
    ));
    return true;
  };
}

/// Who joins [workspaces] with a code reads the plan of a new member and its price in [money], as invitation_preview has it.
void _wireNewMemberPlan(FakeWorkspaceRepository workspaces, DemoMoney money) => workspaces.newMemberPlan = () {
  final business = workspaces.workspaces.firstOrNull;
  final pct = (workspaces.newMemberDefaults[business?.id] ?? const NewMemberDefaults()).subscriptionPct;
  final fee = feeBandFor(money.feeBands, pct)?.feeCents ?? 0;
  return business == null || fee == 0 ? null : (pct: pct, minor: fee, currency: business.currencyCode);
};

/// A pause, or a membership taken up again, waits in [events] where the business has a rule for it, as
/// request_member_status_change has it: asked for twice it stays one request. A planned pause waits as
/// schedule_member_pause has it, its request naming the change.
void _wireStatusRequests(FakeEventRepository events, FakeWorkspaceRepository workspaces, DateTime Function() now) {
  bool confirmed() => events.policies.any((p) => p.eventType == EventType.memberStatusChange.dbName);
  String file(
    String memberId,
    MemberStatus before,
    MemberStatus after, {
    Map<String, Object?> planned = const {},
    bool applied = false,
  }) {
    final id = 'status-${events.events.length + 1}';
    events.events.add(WorkspaceEvent(
      id: id,
      workspaceId: events.workspaceId,
      type: EventType.memberStatusChange,
      action: applied ? EventAction.created : EventAction.submitted,
      actorMemberId: events.respondingMemberId,
      subjectMemberId: memberId,
      payload: {'member_id': memberId, 'before': before.name, 'after': after.name, ...planned},
      status: applied ? EventStatus.applied : EventStatus.pending,
      createdAt: now(),
    ));
    return id;
  }

  String? waiting(String memberId, MemberStatus after) => events.events
      .where(
        (e) =>
            e.isPending &&
            e.type == EventType.memberStatusChange &&
            e.subjectMemberId == memberId &&
            e.payload['after'] == after.name &&
            !e.payload.containsKey('change_id'),
      )
      .firstOrNull
      ?.id;

  workspaces
    ..askReturn = (memberId, {confirmedFor}) async {
      final joinDecides = events.policies.any((p) => p.eventType == EventType.memberJoin.dbName);
      if (confirmedFor == null) {
        final waits = waiting(memberId, MemberStatus.active);
        if (waits != null) return waits;
        if (!joinDecides && confirmed()) return file(memberId, MemberStatus.exited, MemberStatus.active);
      }
      if (joinDecides) {
        return _askJoinAgain(events, workspaces, memberId, confirmedFor ?? events.respondingMemberId, now());
      }
      await workspaces.letInAsNew(memberId);
      return null;
    }
    ..askStatusChange = ((memberId, {required before, required after}) {
      if (!confirmed()) return null;
      return waiting(memberId, after) ?? file(memberId, before, after);
    })
    ..askPlannedPause = (memberId, {required before, required changeId, required from, until}) {
      final waits = confirmed();
      // without a rule it applies, and its entry tells the member
      file(memberId, before, MemberStatus.paused, applied: !waits, planned: {
        'change_id': changeId,
        'effective_on': isoDay(from),
        'until': until == null ? null : isoDay(until),
      });
      return waits;
    };
}

/// Files the join request of [memberId], who left and is taken back by [actor] at [on], with the yes of whoever acts now
/// where it is theirs to give; the id of the request while it waits, null once the person is in.
Future<String?> _askJoinAgain(
  FakeEventRepository events,
  FakeWorkspaceRepository workspaces,
  String memberId,
  String actor,
  DateTime on,
) async {
  final id = 'return-${events.events.length + 1}';
  events.events.add(WorkspaceEvent(
    id: id,
    workspaceId: events.workspaceId,
    type: EventType.memberJoin,
    action: EventAction.submitted,
    actorMemberId: actor,
    subjectMemberId: memberId,
    payload: const {'as_admin': false, 'claimed': false, 'returning': true},
    status: EventStatus.pending,
    createdAt: on,
  ));
  await workspaces.applyMemberStatus(memberId, MemberStatus.pending);
  try {
    await events.respond(id, accept: true);
  } on Object catch (e, st) {
    // this yes is not the asking person's to give: somebody else decides
    if (e case PostgrestException(code: DkCode.dkn01 || PgCode.insufficientPrivilege)) return id;
    Error.throwWithStackTrace(e, st);
  }
  return workspaces.memberRow(memberId)?.status == MemberStatus.pending ? id : null;
}

/// Refuses to confirm the change of status [e] for somebody who waits to be let in, or waited when it was asked: the join
/// decision lets them in. The request stays open, to be declined.
void _refuseForWhoWaits(FakeWorkspaceRepository workspaces, WorkspaceEvent e) {
  if (e.type != EventType.memberStatusChange || e.payload.containsKey('change_id')) return;
  if (workspaces.memberRow(e.subjectMemberId)?.status != MemberStatus.pending &&
      e.payload['before'] != MemberStatus.pending.name) {
    return;
  }
  throw const PostgrestException(
    message: 'whoever waits to be let in is let in by the join decision',
    code: DkCode.dkm02,
  );
}

/// Carries out or drops the planned pause the request [e] names; any other request names none.
Future<void> _plannedPauseDecided(
  WorkspaceEvent e,
  FakeWorkspaceRepository workspaces, {
  required bool accepted,
}) async {
  if (e.type != EventType.memberStatusChange) return;
  if (e.payload['change_id'] case final String change) {
    await workspaces.decidePlannedPause(change, accepted: accepted);
  }
}

/// Lets the person of the accepted request [e] in as a new member when they left before and wait to be let in again.
Future<void> _letInAgain(WorkspaceEvent e, FakeWorkspaceRepository workspaces) async {
  if (e.payload['returning'] != true) return;
  if (workspaces.memberRow(e.subjectMemberId)?.status != MemberStatus.pending) return;
  await workspaces.letInAsNew(e.subjectMemberId);
}

/// Gives the person of the accepted request [e] the share or the status it asked for; any other request changes neither.
Future<void> _applyTerms(WorkspaceEvent e, FakeWorkspaceRepository workspaces) async {
  if (e.type == EventType.subscriptionChange) await _applyShare(e, workspaces);
  if (e.type != EventType.memberStatusChange || e.payload.containsKey('change_id')) return;
  final after = MemberStatus.values.where((s) => s.name == e.payload['after']).firstOrNull;
  final now = workspaces.memberRow(e.subjectMemberId)?.status;
  if (after == null) return;
  if (now == MemberStatus.exited && after == MemberStatus.active) {
    await workspaces.askReturn?.call(e.subjectMemberId, confirmedFor: e.actorMemberId);
  } else {
    await workspaces.applyMemberStatus(e.subjectMemberId, after);
  }
}

/// Gives the person of the accepted request [e] the share it asked for.
Future<void> _applyShare(WorkspaceEvent e, FakeWorkspaceRepository workspaces) async {
  if (e.payload['after'] case final num share) await workspaces.applyMemberShare(e.subjectMemberId, share.toInt());
}

/// An expense's ledger note: its own, else the supply it names.
String _expenseNote(WorkspaceEvent e) {
  final supply = e.payload['supply'];
  return e.payload['note'] as String? ?? (supply is Map ? '${supply['name']}' : '');
}

/// #2860 — 0016 writes a unit price; an older row carries the amount.
({int cents, int quantity}) _serviceCharge(WorkspaceEvent e) {
  int intOf(Object? v) => (v as num?)?.toInt() ?? 0;
  final quantity = intOf(e.payload['quantity']);
  final cents = e.payload['amount_cents'] != null
      ? intOf(e.payload['amount_cents'])
      : intOf(e.payload['price_cents']) * quantity;
  return (cents: cents, quantity: quantity);
}

/// #4224 — as 0797 on a server: an approved declared payment that names
/// invoices is applied to them, what each still owes, and its claim ends.
Future<void> _applyDeclared(
  DemoMoney money,
  WorkspaceEvent e,
  String ledgerId,
  String note,
  int amountCents,
) async {
  final claim = money.claims.remove(e.id);
  if (claim == null) return;
  // Each invoice takes what is due on it, as far as the payment goes: a part leaves the last one open.
  var left = amountCents;
  var isPart = false;
  final parts = <({String invoiceId, int amountCents})>[];
  for (final inv in money.invoices) {
    if (!claim.contains(inv.id)) continue;
    final due = demoStillDue(money, inv);
    final part = min(due, left);
    if (part <= 0) continue;
    parts.add((invoiceId: inv.id, amountCents: part));
    left -= part;
    isPart = isPart || part < due;
  }
  if (parts.isEmpty) return;
  await money.invoiceCommands.applyPaymentToInvoices(
    workspaceId: e.workspaceId,
    paymentLedgerId: ledgerId,
    allocations: parts,
    note: isPart && note.isEmpty ? 'part of a claimed payment' : note,
  );
}

/// #4843 — an accepted request for extra half-days, as 0101 inserts into
/// quota_extensions for the month asked (this month when it names none).
void _grantExtraHalfDays(WorkspaceEvent e, DemoMoney money, DateTime at) {
  final halfDays = (e.payload['half_days'] as num?)?.toInt() ?? 0;
  if (halfDays <= 0) return;
  money.useCatalogue.extensions.add((
    memberId: e.subjectMemberId,
    period: e.payload['period'] as String? ?? yearMonth(at.year, at.month),
    halfDays: halfDays,
    lineId: null,
    paid: false,
  ));
}

/// What update_reservation and move_reservation refuse for a decision's sake: a booking that waits for one keeps its place
/// and times, and a whole space whose bookings need an approval gets shorter but does not grow.
void Function(Reservation, {DateTime? startsAt, DateTime? endsAt}) _refuseUndecided(FakeEventRepository events) =>
    (booking, {startsAt, endsAt}) {
      if (events.events.any((e) => e.reservationId == booking.id && e.isPending)) {
        throw demoBookingRefusal(
          message: 'a booking awaiting a decision keeps its place and times',
          code: DkCode.dkk44,
        );
      }
      final grows = (startsAt?.isBefore(booking.startsAt) ?? false) || (endsAt?.isAfter(booking.endsAt) ?? false);
      if (booking.seatId == null &&
          grows &&
          events.policies.any(
            (p) => p.workspaceId == booking.workspaceId && p.eventType == EventType.spaceReservation.dbName,
          )) {
        throw demoBookingRefusal(
          message: 'a whole space that needs an approval does not grow',
          code: DkCode.dkk45,
        );
      }
    };

/// What the Demo knows of the booking [id] of the [workspace] in [visit]: whose and when it is, how far it is in the server's
/// word, whether it was given up, and whether the request it was made with still waits for a decision. Null for a booking the
/// workspace does not have.
({String id, String memberId, DateTime startsAt, DateTime endsAt, String state, bool givenUp, bool undecided})?
demoBookingFacts(DemoFixture? visit, String workspace, Object? id) {
  final space = visit?.space(DemoSpaceKey.of(workspace));
  final r = space?.reservations.reservations.where((r) => r.workspaceId == workspace && r.id == id).firstOrNull;
  if (space == null || r == null) return null;
  return (
    id: r.id,
    memberId: r.memberId,
    startsAt: r.startsAt,
    endsAt: r.endsAt,
    state: reservationStatusToDb(r.status),
    givenUp: r.status == ReservationStatus.cancelled || r.status == ReservationStatus.released,
    undecided: space.events.events.any(
      (e) => e.reservationId == r.id && e.action == EventAction.created && e.status == EventStatus.pending,
    ),
  );
}
