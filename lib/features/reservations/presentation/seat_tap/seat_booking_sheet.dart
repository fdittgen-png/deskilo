// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #206 — the booking sheet a free seat opens, from the plan's tap or a Day-row
// or Week-cell slot: the window the seat is booked under (#2631 its own slot),
// the gate asked before the sheet opens (#814), the stay capped by the next
// booking on the seat, and the walk-up offered or started (#687, #2016). What
// the member chose goes to [submitSeatBooking].
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/work_hours.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/booking_gate.dart';
import '../../domain/seat_state_logic.dart';
import '../../domain/series_preview.dart';
import '../../providers/default_period_controller.dart';
import '../../providers/reservation_providers.dart';
import '../booking_error_text.dart';
import '../booking_gate_scope.dart';
import '../booking_trace_points.dart';
import '../screens/reserve_window_rules.dart';
import '../widgets/booking_sheet.dart';
import '../widgets/reservation_detail_sheet.dart';
import 'seat_action_scope.dart';
import 'seat_booking_submit.dart';
import 'seat_tap_features.dart';
import 'seat_tap_rules.dart';

/// The booking sheet for [at]: [walkUp] is whether it STARTS as "I am sitting
/// here now"; [offerWalkUp] lets the member choose it there (#2016). A Day-row
/// or Week-cell tap books the slot it names, never a check-in because the hub
/// happened to show today.
Future<void> openSeatBookingSheet(
  SeatActionScope scope,
  SeatTapAt at, {
  bool walkUp = false,
  bool offerWalkUp = false,
}) async {
  final SeatActionScope(:context, :ref, :granularity) = scope;
  final seat = at.seat;
  final liveWindow = !walkUp && scope.windowIsNow;
  // #2631 — a resource with its own slot is booked under that slot.
  final rules = ReserveWindowRules(granularity);
  final effective = BookingGranularity.forSlot(seat.slotMinutes, granularity);
  final booked = rules.resourceWindow(
    seat.slotMinutes,
    asked: at.window,
    now: ref.read(clockProvider).now(),
    day: workDayWindow(at.window.start, hours: bookingGateOf(ref)?.hours),
  );
  final l10n = context.l10n;
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return;
  final bound = scope.bind(); // #4157: booked here, or nowhere
  if (bound == null) return;
  // Defense in depth (#161): the tap never routes blocked seats here, but a
  // stale plan could — the RPCs reject them anyway.
  if (seat.isBlockedAt(booked.start)) {
    AppSnack.info(context, l10n.planSeatBlocked, replace: true);
    return;
  }
  final myMemberId = ref.read(myMemberProvider).value?.id;
  final gate = bookingGateOf(ref);
  if (gate != null &&
      _gateRefuses(
        scope,
        gate,
        (seat: seat, booked: booked, effective: effective),
        walkUp: walkUp,
        offerWalkUp: offerWalkUp,
      )) {
    return;
  }
  // Cap by the next reservation on the seat (plan parity). Whole-space rows
  // need the seat's plan; without one the cap is skipped — the server
  // re-checks every booking anyway.
  final seatPlan = at.plan ?? _planContaining(scope, seat.id);
  final next = seatPlan == null
      ? null
      : nextReservationOnSeat(
          plan: seatPlan,
          seat: seat,
          reservations: at.reservations,
          at: booked.start,
        );
  // #687 — a WALK-UP ends where the current stint ends, not where the browsed
  // window does ([ReserveWindowRules.walkUpEnd]).
  final walkUpEnd = rules.walkUpEnd(
    booked,
    period: ref.read(defaultPeriodProvider).value,
    ownSlot: effective != granularity,
  );
  final opening = ReserveWindowRules.sheetEnd(
    booked,
    walkUpEnd: walkUpEnd,
    nextStart: next?.startsAt,
    walkUp: walkUp,
    offerWalkUp: offerWalkUp,
  );

  // Read before it opens: the hub may be built again under the open sheet.
  final place = _resourceContext(scope, workspace.name, seatPlan, seat);
  final candidates = scope.bookingCandidates;
  final blocksSeats = scope.managesSeatBlocks;
  var opensNext = false;
  final choice = await showAppSheet<BookingChoice>(
    context: context,
    isScrollControlled: true,
    builder: (context) => Consumer(
      builder: (context, ref, _) => BookingSheet(
        seatId: seat.id,
        seatName: seat.name,
        timezone: workspace.timezone,
        resourceContext: place,
        start: booked.start,
        initialEnd: opening.end,
        cap: next?.startsAt,
        capped: opening.capped,
        nextBooking: next,
        onOpenNext: () => opensNext = true,
        granularity: effective,
        walkUp: walkUp,
        walkUpOption: opening.walkUpOption,
        liveWindow: liveWindow,
        // #2016 — the check-in-right-away switch follows the window the member
        // edits, not the one the hub browsed.
        now: ref.read(clockProvider).now(),
        overlaps: _overlapsOf(seatPlan, at, myMemberId, ref.read(clockProvider).now()),
        fixedEnd: effective.isDayBased,
        members: candidates,
        myMemberId: myMemberId,
        allowSeries: ref
            .read(enabledFeaturesSyncProvider)
            .contains(WorkspaceFeature.seriesBooking),
        maxSeriesDays: ref.read(bookingPoliciesProvider).value?.maxSeriesDays,
        previewSeries: _seriesPreviewOf(ref, workspace.id, seat.id),
        // #687 — blocking a free seat for maintenance (#161) came with the Plan
        // tab's job.
        allowBlocking: blocksSeats,
        // #814 — the sheet re-asks the gate for every window the member picks,
        // so the Reserve button never offers a refused window.
        refusalOf: gate == null
            ? null
            : (start, end, {required walkUp}) => gate.refusalFor(
                start: start,
                end: end,
                walkUp: walkUp,
                seat: seat,
              ),
        refusalTextOf: gate == null
            ? null
            : (refusal) => _refusalText(l10n, refusal, gate, effective),
        // #1865 — which field was committed, for the task recorder.
        onFieldCommitted: (field) => taskObserver.step(BookingActions.changeBookingField,
          target: field,
        ),
      ),
    ),
  );
  if (choice == null && context.mounted) {
    taskObserver.step(BookingActions.cancelReview); // #1865
  }
  if (opensNext && context.mounted) return showReservationDetail(context, ref, next!);
  if (choice == null || !context.mounted) return;
  // #2016 T08, #4157 — the choice belongs to the context the sheet opened for
  // (installation, workspace, account, epochs): after a switch it is dropped,
  // never booked in either.
  if (!await scope.stillBound(bound)) return;
  await submitSeatBooking(scope, choice, seat, (
    workspaceId: workspace.id,
    myMemberId: myMemberId,
    liveWindow: liveWindow,
    bound: bound,
  ));
}

/// #5232 — a repeat's dates on [seatId], from the same run the submission
/// makes, rolled back; read through [ref], the open sheet's.
SeriesPreviewOf _seriesPreviewOf(
  WidgetRef ref,
  String workspaceId,
  String seatId,
) => (draft) => ref.read(seriesPreviewerProvider).preview(
  SeriesAsk(
    workspaceId: workspaceId,
    seatId: seatId,
    firstStart: draft.start,
    firstEnd: draft.end,
    pattern: draft.pattern,
    until: draft.until,
  ),
);

/// Where the seat is: the workspace, its level and its desk, those known.
List<String> _resourceContext(
  SeatActionScope scope,
  String workspaceName,
  FloorPlan? seatPlan,
  Seat seat,
) => [
  workspaceName,
  ?scope.ref
      .read(levelsProvider)
      .value
      ?.where((l) => l.id == seatPlan?.levelId)
      .firstOrNull
      ?.name,
  ?seatPlan?.desks.where((d) => d.id == seat.deskId).firstOrNull?.name,
];

/// Whether a window the member picks overlaps another booking on the seat;
/// null without the seat's plan (the server re-checks every booking).
bool Function(DateTime start, DateTime end)? _overlapsOf(
  FloorPlan? seatPlan,
  SeatTapAt at,
  String? myMemberId,
  DateTime now,
) => seatPlan == null
    ? null
    : (start, end) =>
          seatStateInRange(
            plan: seatPlan,
            seat: at.seat,
            reservations: withoutStaysLeft(at.reservations, from: start, to: end, now: now),
            myMemberId: myMemberId,
            from: start,
            to: end,
          ) !=
          SeatState.free;

/// The plan containing [seatId] — the Day/Week hub surfaces span all levels,
/// so a tapped seat's plan is resolved from the loaded plans (#452).
FloorPlan? _planContaining(SeatActionScope scope, String seatId) {
  final ref = scope.ref;
  final levels = ref.read(levelsProvider).value ?? const [];
  for (final level in levels) {
    final plan = ref.read(floorPlanProvider(level.id)).value;
    if (plan != null && plan.seats.any((s) => s.id == seatId)) return plan;
  }
  return null;
}

/// #814 — the gate BEFORE the sheet: a closed day, a window in the past,
/// beyond the horizon or outside the hours says why and returns true; false
/// opens the sheet.
bool _gateRefuses(
  SeatActionScope scope,
  BookingGate gate,
  ({Seat seat, HalfDayWindow booked, BookingGranularity effective}) ask, {
  required bool walkUp,
  required bool offerWalkUp,
}) {
  final refusal = refusalBeforeSheet(
    gate,
    ask.seat,
    ask.booked,
    walkUp: walkUp,
    offerWalkUp: offerWalkUp,
  );
  if (refusal == null) return false;
  traceGateRefusal(seat: ask.seat, refusal: refusal, walkUp: walkUp);
  final context = scope.context;
  AppSnack.info(
    context,
    _refusalText(context.l10n, refusal, gate, ask.effective),
    replace: true,
  );
  return true;
}

/// Why [gate] refuses a window of [granularity], in words.
String _refusalText(
  AppLocalizations l10n,
  BookingRefusal refusal,
  BookingGate gate,
  BookingGranularity granularity,
) => bookingRefusalText(
  l10n,
  refusal,
  policies: gate.policies,
  stepMinutes: granularity.stepMinutes,
);
