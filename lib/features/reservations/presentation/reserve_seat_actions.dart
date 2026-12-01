// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/booking/my_seat_action.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/settings/booking_windows.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/work_hours.dart';
import '../../../core/trace/act_trace.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';
import '../../events/providers/event_providers.dart';
import '../../plan/domain/floor_plan.dart';
import '../../plan/domain/half_day_windows.dart';
import '../../plan/domain/seat.dart';
import '../../plan/domain/seat_block_policy.dart';
import '../../plan/presentation/widgets/admin_seat_actions.dart';
import '../../plan/presentation/widgets/check_in_sheets.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../../task_recorder/application/booking_observation.dart';
import '../../task_recorder/domain/action_registry.dart'
    show RecorderActions, RecorderOutcomes;
import '../../task_recorder/presentation/recorder_seam.dart';
import '../../workspace/domain/booking_granularity.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/book_seat.dart';
import '../application/booking_outcome_observation.dart';
import '../application/booking_recovery.dart';
import '../domain/booking_gate.dart';
import '../domain/own_booking_removal.dart';
import '../domain/reservation.dart';
import '../domain/seat_state_logic.dart';
import '../domain/series_preview.dart';
import '../domain/upcoming_on_seat.dart';
import '../providers/default_period_controller.dart';
import '../providers/reservation_providers.dart';
import 'booking_error_text.dart';
import 'booking_feedback.dart';
import 'booking_gate_scope.dart';
import 'booking_trace_points.dart';
import 'screens/reserve_window_rules.dart';
import 'widgets/blocked_seat_sheet.dart';
import 'widgets/booking_recovery_sheet.dart';
import 'widgets/booking_sheet.dart';
import 'widgets/message_reserver.dart';
import 'widgets/reference_open.dart';
import 'widgets/reservation_detail_sheet.dart'
    show
        BoundReservation,
        StaleReservationContext,
        captureBoundReservation,
        ownBookingRemovalOf,
        requestBookingDeletion;
import 'widgets/seat_day_sheet.dart';
import 'widgets/series_preview_dialog.dart';
import 'widgets/series_result_dialog.dart';

part 'others_booking_tap.dart';

/// ACTING ON A SEAT (#687), lifted out of the Reserve hub.
///
/// This is the Plan tab's job, ported when that tab was deleted: tap a
/// seat and get the right thing — book it, walk up to it, check in or
/// out of your own, act on someone else's as an admin, block it for
/// maintenance, or be told who has it and offered a message.
///
/// A mixin rather than a widget, because none of it RENDERS: every
/// branch opens a sheet or calls a repository and reports what happened.
/// The hub keeps the screen; this keeps the decisions.
///
/// The host supplies the handful of things these decisions need — the
/// live/browsing distinction above all, which changes what a tap MEANS
/// rather than just what it books.
mixin ReserveSeatActions<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  /// LIVE = today with no hand-picked window. A free-seat tap is then a
  /// walk-up ("I am sitting here"), and seats are judged at the INSTANT
  /// rather than across a window — a desk booked for 16:00 must not read
  /// as taken all afternoon.
  bool get isLive;

  /// #772 — the browsed window contains now (workspace wall time).
  bool get windowIsNow;

  BookingGranularity get granularity;

  /// The window a booking would take when not walking up.
  HalfDayWindow get bookingWindow;

  /// Whether the workspace is open at [at] (#186): a closed day refuses
  /// server-side, so the tap must not open a sheet at all.
  bool isWorkspaceOpenAt(DateTime at);

  /// #1301 S4 — whether the opening days and closures have loaded. Until
  /// they have, a day is neither open nor closed: the tap says so and
  /// opens nothing.
  bool get availabilityKnown;

  /// Default end for a start, clamped to the day's last slot.
  DateTime defaultEndFor(DateTime from);

  /// The day's last selectable slot.
  DateTime lastSlotOf(DateTime day);

  /// Opens a reservation's detail sheet.
  Future<void> openReservation(Reservation reservation);

  /// Maps a server refusal to the sentence that says what to do about
  /// it — closed day, seat just taken, beyond quota. A generic
  /// "something went wrong" to someone standing at a desk is useless.
  String _errorText(AppLocalizations l10n, Object error, String fallback) =>
      error is StaleReservationContext // #4157: nothing was sent
          ? l10n.reservationContextChanged
          : bookingErrorText(l10n, error, fallback,
              stepMinutes: granularity.stepMinutes);

  /// Members an admin may book FOR (#106), when the owner left the
  /// feature on. Empty = no "Book for" picker at all.
  List<({String id, String name})> get _bookingCandidates {
    final features = ref.read(enabledFeaturesSyncProvider);
    if (!features.contains(WorkspaceFeature.bookForOthers) ||
        !ref.read(actsForReservationsProvider)) {
      return const [];
    }
    final names = ref.read(memberNamesProvider).value ?? const {};
    return [
      for (final m
          in (ref.read(workspaceMembersProvider).value ?? const <Member>[])
              .where((m) => m.status == MemberStatus.active))
        (id: m.id, name: names[m.id] ?? ''),
    ];
  }

  /// Whether I may check in ANOTHER member's reservation (#408):
  /// admins/owners while bookForOthers is on — the same gate as the
  /// "Book for" picker.
  bool get _canCheckInForOthers =>
      ref
          .read(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.bookForOthers) &&
      ref.read(actsForReservationsProvider);

  /// Whether I may toggle seat maintenance blocks (#161): owner always,
  /// admins with the adminSeatBlocking feature.
  bool get _canManageSeatBlocks => canManageSeatBlocks(
        member: ref.read(myMemberProvider).value,
        features: ref.read(enabledFeaturesSyncProvider), staff: ref.read(actsForReservationsProvider),
      );

  /// THE tap. Everything above is what it dispatches to.
  Future<void> onSeatTap(
    FloorPlan plan,
    Seat seat,
    List<Reservation> reservations,
    HalfDayWindow window,
  ) async {
    final l10n = context.l10n;
    // #1301 S4 — before the opening days load, a closed day would take the
    // tap and only the server's refusal would say otherwise, and "Closed"
    // would be just as untrue. Say what is happening and open nothing.
    if (!availabilityKnown) {
      AppSnack.info(
        context,
        l10n.planAvailabilityLoading,
        replace: true,
      );
      return;
    }
    // Closed day (#186): no sheet at all — the server would reject any
    // booking touching it (`assert_workspace_open`, migration 0013).
    if (!isWorkspaceOpenAt(window.start)) {
      traceClosedDay(seat, window.start);
      AppSnack.info(
        context,
        l10n.planClosedDay,
        replace: true,
      );
      return;
    }
    final myMemberId = ref.read(myMemberProvider).value?.id;
    if (myMemberId == null) traceMemberIdentityMissing(seat);
    // #903 — a seat several people share cannot answer "who has it, and
    // when" with one sheet: the day opens instead, and a free stretch
    // picked there goes on to the ordinary booking sheet.
    if (await _seatDayHandled(plan, seat, reservations, window, myMemberId)) {
      return;
    }
    if (!mounted) return;
    // #687 — LIVE mode judges the seat at THIS INSTANT, browsing judges
    // it across the window.
    //
    // The difference matters and the range answer is wrong for a
    // walk-up: a seat that is empty now but booked by someone at 16:00
    // is "reserved" across a four-hour window, so tapping it would
    // refuse to seat the person standing in front of it. Point-in-time
    // says free, and the booking sheet caps the stay at 16:00 — which is
    // what the Plan tab did, and what "I am sitting here" means.
    final state = isLive
        ? seatStateAt(
            plan: plan,
            seat: seat,
            reservations: reservations,
            myMemberId: myMemberId,
            at: ref.read(clockProvider).now(),
          )
        : seatStateInRange(
            plan: plan,
            seat: seat,
            reservations: reservations,
            myMemberId: myMemberId,
            from: window.start,
            to: window.end,
          );
    traceSeatTap(
      seat: seat,
      state: state,
      live: isLive,
      granularity: granularity,
      member: myMemberId,
    );
    switch (state) {
      case SeatState.blocked:
        // #687 — blocking MANAGEMENT lives here now. It used to say "that
        // stays on the Plan tab", and there is no Plan tab.
        if (_canManageSeatBlocks) {
          await _blockedSeatSheet(seat);
        } else {
          AppSnack.info(
            context,
            l10n.planSeatBlocked,
            replace: true,
          );
        }
      case SeatState.free:
        // #3817 — free now, booked by this person for later today.
        final later = myUpcomingOnSeat(reservations, seatId: seat.id,
            memberId: myMemberId, now: ref.read(clockProvider).now(),
            dateOf: ref.read(readyWorkspaceContextProvider)?.calendar.dateOf ??
                DateUtils.dateOnly);
        if (isLive && later != null) return _mySeatSheet(seat, later);
        // #2016 — a live free-seat tap OFFERS the walk-up; the sheet
        // opens on Reserve with its period editable, and checking in
        // now is the member's explicit choice there.
        await bookingSheet(seat, reservations, window,
            plan: plan, offerWalkUp: isLive);
      case SeatState.mine:
        final mine = _coveringReservation(plan, seat, reservations, window);
        // #687 — MANAGEMENT, not just visibility: check in, check out,
        // cancel. The hub used to defer this to the Plan tab.
        if (mine != null) {
          await _mySeatSheet(seat, mine);
        } else {
          traceCoveringReservationMissing(
              seat: seat, state: state, live: isLive);
        }
      case SeatState.reserved:
      case SeatState.occupied:
        final other = _coveringReservation(plan, seat, reservations, window);
        if (other == null) return;
        await _othersBookingTap(seat, other, state);
    }
  }

  /// Someone else's booking on [seat] — see [_openOthersBooking].
  Future<void> _othersBookingTap(
    Seat seat,
    Reservation other,
    SeatState state,
  ) =>
      _openOthersBooking(
        context,
        ref,
        seat: seat,
        other: other,
        state: state,
        isLive: isLive,
        canCheckInForOthers: _canCheckInForOthers,
        granularity: granularity,
      );

  /// The reservation the tap is ABOUT, resolved the same way the state
  /// was: at the instant while live, across the window while browsing.
  /// Mixing the two hands the sheet a different booking from the one the
  /// colour came from.
  Reservation? _coveringReservation(
    FloorPlan plan,
    Seat seat,
    List<Reservation> reservations,
    HalfDayWindow window,
  ) => reservationCovering(
    plan: plan,
    seat: seat,
    reservations: reservations,
    liveAt: isLive ? ref.read(clockProvider).now() : null,
    from: window.start,
    to: window.end,
  );

  /// Sheet on a blocked seat for owners/delegated admins (#161).
  Future<void> _blockedSeatSheet(Seat seat) async {
    final unblock = await showAppSheet<bool>(
      context: context,
      builder: (_) => BlockedSeatSheet(seatName: seat.name),
    );
    if (unblock != true || !mounted) return;
    await runGuarded(context, domain: 'reservations',
        message: 'set seat block failed', errorText: context.l10n.workspaceGenericError,
        action: () => ref.read(floorPlanRepositoryProvider).setSeatBlock(seat.id));
    if (mounted) ref.invalidate(floorPlanProvider);
  }

  /// #4157 — the commands of the context on screen, taken as a confirmation opens.
  BoundReservation? _bindConfirmation() {
    final bound = captureBoundReservation(ref);
    if (bound == null) _contextChanged();
    return bound;
  }

  /// #4157 — whether [bound] is still the context on screen (else says so).
  Future<bool> _stillBound(BoundReservation bound) async {
    if (await bound.isCurrent() && mounted) return true;
    if (mounted) _contextChanged();
    return false;
  }

  void _contextChanged() => AppSnack.info(context, context.l10n.reservationContextChanged, replace: true);

  /// My own seat: check in, check out, cancel (#408).
  ///
  /// Presence rule: check-in means "I am standing here NOW", so the REAL
  /// clock decides, never the browsed instant.
  Future<void> _mySeatSheet(Seat seat, Reservation mine) async {
    final l10n = context.l10n;
    final bound = _bindConfirmation(); // #4157: acts here, or acts nowhere
    if (bound == null) return;
    final now = ref.read(clockProvider).now();
    final leeway = ref.read(bookingWindowsProvider).checkInLeeway;
    final windowOpen = mine.checkInWindowOpen(now, granularity: granularity, leeway: leeway);
    traceMySeatSheet(
      seat: seat,
      mine: mine,
      windowOpen: windowOpen,
      now: now,
      granularity: granularity,
      leeway: leeway,
    );
    final removal = ownBookingRemovalOf(ref, mine); // #2328
    final action = await showMySeatSheet(
      context,
      seat: seat,
      mine: mine,
      now: now,
      cancellable: removal == OwnBookingRemoval.cancel,
      deletionRequestable: removal == OwnBookingRemoval.requestDeletion,
      granularity: granularity,
    );
    traceMySeatAction(mine: mine, action: action?.wireName, windowOpen: windowOpen);
    if (action == null && mounted) {
      recordTaskStep(ref, RecorderActions.closeMyReservation); // #1881
    }
    if (action == null || !mounted) return;
    if (action == MySeatAction.requestDeletion) {
      await requestBookingDeletion(context, ref, mine, bound: bound);
      return;
    }
    // #1881 — the attempt before the command, its real answer after.
    final command = myReservationCommand(action.wireName);
    final recorded =
        command == null ? null : recordTaskAttempt(ref, command.action);
    try {
      await bound.perform(action, mine.id);
      if (command != null) recorded?.resolve(command.done);
    } on Object catch (e, st) {
      recorded?.resolveWith(errorObservation(e,
          refused: RecorderOutcomes.reservationRefused,
          unknown: RecorderOutcomes.reservationUnknown));
      // #1030 — the server's own code/message/details/hint, so an
      // action that renders a generic sentence still names its cause.
      ActTrace.booking.failed('reservation-action', e, st, {
        'action': action.wireName,
        'reservation': mine.id,
        'server': ActTrace.serverAnswer(e),
      });
      if (!mounted) return;
      // MAPPED, not generic. #186 — the check-in RPC also asserts the
      // workspace is open (migration 0013), and a closed day, a seat
      // taken a second ago and a quota refusal each have their own
      // sentence. A static "something went wrong" here tells someone
      // standing at a desk nothing about what to do next.
      AppSnack.error(
        context,
        _errorText(l10n, e, l10n.workspaceGenericError),
        replace: true,
      );
      return;
    }
    // #4157 — a later switch does not make its answer the new context's.
    if (mounted && await bound.isCurrent()) invalidateBookingData(ref);
  }

  /// Punctual reservation over the browsed window via the shared
  /// [BookingSheet] (#206) — never a walk-up, never a series, never a
  /// maintenance block (those stay on the Plan tab).
  /// The plan containing [seatId] — the Day/Week hub surfaces span all
  /// levels, so a tapped seat's plan is resolved from the loaded plans
  /// (#452: the next-reservation cap needs it for whole-space rows).
  FloorPlan? _planContaining(String seatId) {
    final levels = ref.read(levelsProvider).value ?? const [];
    for (final level in levels) {
      final plan = ref.read(floorPlanProvider(level.id)).value;
      if (plan != null && plan.seats.any((s) => s.id == seatId)) return plan;
    }
    return null;
  }

  /// The booking sheet, also reached from the Day and Week views where a
  /// free slot is tapped directly.
  /// [walkUp] is whether the sheet STARTS as "I am sitting here now";
  /// [offerWalkUp] lets the member choose it there (#2016).
  ///
  /// A Day-row or Week-cell tap books the slot it names — deriving it
  /// from `isLive` alone turned "reserve tomorrow morning" into a
  /// check-in the moment the hub happened to be showing today. The
  /// plan's live free-seat tap offers the walk-up instead of forcing it:
  /// forced, the sheet hid the period and only a header chip got it back.
  Future<void> bookingSheet(
    Seat seat,
    List<Reservation> reservations,
    HalfDayWindow window, {
    FloorPlan? plan,
    bool walkUp = false,
    bool offerWalkUp = false,
  }) async {
    final liveWindow = !walkUp && windowIsNow;
    // #2631 — a resource with its own slot is booked under that slot.
    final rules = ReserveWindowRules(granularity);
    final effective = BookingGranularity.forSlot(seat.slotMinutes, granularity);
    final ownSlot = effective != granularity;
    final booked = rules.resourceWindow(seat.slotMinutes,
        asked: window,
        now: ref.read(clockProvider).now(),
        day: workDayWindow(window.start, hours: bookingGateOf(ref)?.hours));
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final bound = _bindConfirmation(); // #4157: booked here, or nowhere
    if (bound == null) return;
    // Defense in depth (#161): the tap handler never routes blocked seats
    // here, but a stale plan could — the RPCs reject them anyway.
    if (seat.isBlockedAt(booked.start)) {
      AppSnack.info(context, l10n.planSeatBlocked, replace: true);
      return;
    }
    final myMemberId = ref.read(myMemberProvider).value?.id;
    final dayBased = effective.isDayBased;
    final gate = bookingGateOf(ref);
    if (gate != null &&
        _gateRefuses(gate, seat, booked,
            walkUp: walkUp, offerWalkUp: offerWalkUp, effective: effective)) {
      return;
    }
    // Cap by the next reservation on the seat (plan parity): a
    // range-filtered free seat cannot be capped below the window, but a
    // stale plan could.
    // Whole-space rows need the seat's plan; without one the cap is
    // skipped — the server re-checks every booking anyway.
    final seatPlan = plan ?? _planContaining(seat.id);
    final next = seatPlan == null
        ? null
        : nextReservationOnSeat(
            plan: seatPlan,
            seat: seat,
            reservations: reservations,
            at: booked.start,
          );
    // #687 — a WALK-UP ends where the current stint ends, not where the
    // browsed window does ([ReserveWindowRules.walkUpEnd]).
    final walkUpEnd = rules.walkUpEnd(booked,
        period: ref.read(defaultPeriodProvider).value,
        ownSlot: ownSlot);
    final opening = ReserveWindowRules.sheetEnd(booked,
        walkUpEnd: walkUpEnd, nextStart: next?.startsAt,
        walkUp: walkUp, offerWalkUp: offerWalkUp);

    final choice = await showAppSheet<BookingChoice>(
      context: context,
      isScrollControlled: true,
      builder: (context) => BookingSheet(
        seatId: seat.id,
        seatName: seat.name,
        timezone: workspace.timezone,
        resourceContext: [workspace.name,
          ?ref.read(levelsProvider).value?.where((l) => l.id == seatPlan?.levelId).firstOrNull?.name,
          ?seatPlan?.desks.where((d) => d.id == seat.deskId).firstOrNull?.name],
        start: booked.start,
        initialEnd: opening.end,
        cap: next?.startsAt,
        capped: opening.capped,
        granularity: effective,
        walkUp: walkUp,
        walkUpOption: opening.walkUpOption,
        liveWindow: liveWindow,
        // #2016 — the check-in-right-away switch follows the window the
        // member edits, not the one the hub browsed.
        now: ref.read(clockProvider).now(),
        overlaps: seatPlan == null
            ? null
            : (start, end) =>
                seatStateInRange(
                  plan: seatPlan,
                  seat: seat,
                  reservations: reservations,
                  myMemberId: myMemberId,
                  from: start,
                  to: end,
                ) !=
                SeatState.free,
        fixedEnd: dayBased,
        members: _bookingCandidates,
        myMemberId: myMemberId,
        allowSeries: ref
            .read(enabledFeaturesSyncProvider)
            .contains(WorkspaceFeature.seriesBooking),
        maxSeriesDays: ref.read(bookingPoliciesProvider).value?.maxSeriesDays,
        // #687 — blocking a free seat for maintenance (#161) came with
        // the Plan tab's job. The sheet has always offered it; the hub
        // passed false because the Plan tab owned the power.
        allowBlocking: _canManageSeatBlocks,
        // #814 — the sheet re-asks the gate for every window the member
        // picks, so the Reserve button never offers a refused window.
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
            : (refusal) => bookingRefusalText(
                  l10n,
                  refusal,
                  policies: gate.policies,
                  stepMinutes: effective.stepMinutes,
                ),
        // #1865 — which field was committed, for the task recorder.
        onFieldCommitted: (field) => recordTaskStep(
            ref, RecorderActions.changeBookingField, target: field),
      ),
    );
    if (choice == null && mounted) {
      recordTaskStep(ref, RecorderActions.cancelReview); // #1865
    }
    if (choice == null || !mounted) return;
    // #2016 T08, #4157 — the choice belongs to the context the sheet opened
    // for (installation, workspace, account, epochs — not the local workspace
    // id alone): after a switch it is dropped, never booked in either.
    if (!await _stillBound(bound)) return;
    await _book(choice, seat, workspace.id, myMemberId,
        liveWindow: liveWindow, bound: bound);
  }

  /// What the member chose in the booking sheet for [seat]: a block, or a
  /// booking (a series names the dates that would fail first), and what to
  /// say once the server answered.
  Future<void> _book(BookingChoice choice, Seat seat, String workspaceId,
      String? myMemberId,
      {required bool liveWindow, required BoundReservation bound}) async {
    final l10n = context.l10n;
    // Blocking is not a booking: it takes the seat OUT of service from
    // now, open-ended, and returns before any reservation is created.
    if (choice.block) {
      await runGuarded(
        context,
        domain: 'reservations',
        message: 'set seat block failed',
        errorText: l10n.workspaceGenericError,
        action: () => ref.read(floorPlanRepositoryProvider).setSeatBlock(
              seat.id,
              from: ref.read(clockProvider).now().toUtc(),
            ),
      );
      if (mounted) ref.invalidate(floorPlanProvider);
      return;
    }

    // #2575 — a series names the dates that would fail before it books.
    final ask = ownSeriesAsk(choice, workspaceId, seat.id, myMemberId);
    SeriesPreviewer previewer() => ref.read(seriesPreviewerProvider);
    if (!await confirmSeriesPreview(context, previewer, ask) || !mounted) {
      return;
    }
    if (!await _stillBound(bound)) return; // #4157: the preview was an await

    // #1865 — the task recorder notes the attempt BEFORE the command and
    // what the command actually answered; it never changes either.
    final recorded = recordTaskAttempt(ref, RecorderActions.confirmBooking,
        payload: bookingAttemptPayload(
          forSomeoneElse:
              choice.forMemberId != null && choice.forMemberId != myMemberId,
          series: choice.pattern != null,
          checkIn: choice.walkUp || choice.checkInNow,
        ),
        values: bookingAttemptValues(
          start: choice.start,
          end: choice.end,
          resource: seat.name,
          until: choice.until,
        ));
    try {
      // #1234 — the decision of WHICH write a booking is now lives in
      // `application/book_seat.dart`, where a test can reach it without
      // pumping a screen. This method's job is what the member asked
      // for, and what to say once it happened.
      traceIfReservedWithoutCheckIn(choice, seat, myMemberId,
          liveWindow: liveWindow);

      final outcome = await bound.book(
        (
          workspaceId: workspaceId,
          seatId: seat.id,
          start: choice.start,
          end: choice.end,
          // #687 — a LIVE free-seat tap is a walk-up: "I am sitting
          // here", so it checks in atomically. Booking without the
          // check-in left someone at a desk the plan showed as merely
          // reserved.
          // #2016 — what the member CONFIRMED in the sheet: a walk-up
          // checks in atomically ("I am sitting here"); a reservation
          // checks in only with its own explicit switch.
          checkIn: choice.walkUp || choice.checkInNow,
          forMemberId: choice.forMemberId,
          pattern: choice.pattern,
          until: choice.until,
        ),
        // #1855 — the plain booking keeps its intent until the answer is in
        // (the origin's own recovery).
        myMemberId: myMemberId,
      );
      recorded?.resolveWith(bookingOutcomeObservation(outcome));
      // #4157 — its answer stays with its origin, not the new context.
      if (!await bound.isCurrent() || !mounted) return;

      await _announce(outcome, seat);
    } on BookingIntentNotSaved catch (e, st) {
      // Nothing was sent: an unprotected mutation is worse than none.
      recorded?.resolveWith(bookingErrorObservation(e));
      traceBookingFailed(error: e, stackTrace: st, seat: seat,
          start: choice.start, end: choice.end, checkIn: choice.checkInNow,
          series: false, member: myMemberId);
      if (!mounted) return;
      AppSnack.error(context, bookingRecoveryNotSavedText(l10n), replace: true);
      return;
    } on BookingOutcomeUnknown catch (e, st) {
      // #1855 — sent, answer lost: neither a success nor a failure. The
      // intent is kept; the member checks or resumes it, never re-books.
      TraceLogger.instance.warn('reservations', 'booking answer lost; intent kept',
          error: e, stackTrace: st);
      recorded?.resolveWith(bookingErrorObservation(e.cause)); // still "no answer"
      // #4157 — the intent is kept for ITS context; resumed only there.
      if (!await bound.isCurrent() || !mounted) return;
      await showBookingRecoverySheet(context, ref, e.intent, spaceName: seat.name);
      return;
    } on Object catch (e, st) {
      recorded?.resolveWith(bookingErrorObservation(e));
      debugPrint('reserve hub booking failed: $e\n$st');
      // #1030 — the seat, the window and the SERVER'S OWN answer, so a
      // refusal the app renders generically is still diagnosable.
      traceBookingFailed(
        error: e,
        stackTrace: st,
        seat: seat,
        start: choice.start,
        end: choice.end,
        checkIn: choice.walkUp || choice.checkInNow,
        series: choice.pattern != null,
        member: ref.read(myMemberProvider).value?.id,
      );
      if (!mounted) return;
      AppSnack.error(
        context,
        _errorText(
          l10n,
          e,
          // #687 — say what was ATTEMPTED. A live tap is a walk-up
          // check-in; "could not reserve" sends someone standing at the
          // desk looking for a reservation they never tried to make.
          choice.walkUp
              ? (l10n.planCheckInFailed)
              : (l10n.reserveBookingFailed),
        ),
        replace: true,
      );
      return;
    }
    if (!mounted) return;
    invalidateBookingData(ref);}
  /// Says what the server did with a booking of [seat].
  Future<void> _announce(BookingOutcome outcome, Seat seat) async {
    final l10n = context.l10n;
  switch (outcome) {
    case SentForConfirmation(:final subjectMemberId):
      final who = (ref.read(memberNamesProvider).value ??
              const <String, String>{})[subjectMemberId] ??
          '';
      AppSnack.success(
        context,
        l10n.planBookedForPending(who),
        replace: true,
      );
    case Booked(:final reservationId, :final checkedIn, :final start, :final end):
      // #663: the Reserve hub reported every refusal and no success
      // at all — a booking simply happened, or appeared to. Say
      // which, and say it about what the SERVER did: reporting
      // `false` while it checked them in is the confirmation lying.
      announceBooking(context, l10n,
          checkedIn: checkedIn, start: start, end: end, spaceName: seat.name,
          now: ref.read(clockProvider).now(), onOpen: () => openReservationById(context, ref, reservationId));
    case SeriesBooked(:final result):
      await showSeriesResultDialog(context, result);
  }
  }

  /// #814 — the gate BEFORE the sheet: a Day-row or Week-cell tap on a
  /// closed day, a window in the past, beyond the horizon or outside the
  /// hours under 'off' used to open a full sheet and fail at the server.
  /// Now it says why and returns true; false opens the sheet. With the
  /// walk-up offered (#2016) the sheet opens when EITHER action is allowed.
  bool _gateRefuses(BookingGate gate, Seat seat, HalfDayWindow booked,
      {required bool walkUp, required bool offerWalkUp,
      required BookingGranularity effective}) {
    final refusal = gate.refusalFor(
      start: booked.start,
      end: booked.end,
      walkUp: walkUp,
      seat: seat,
    );
    final walkUpAllowed = offerWalkUp &&
        gate.refusalFor(
              start: booked.start,
              end: booked.end,
              walkUp: true,
              seat: seat,
            ) ==
            null;
    if (refusal == null || walkUpAllowed) return false;
    traceGateRefusal(seat: seat, refusal: refusal, walkUp: walkUp);
    AppSnack.info(
      context,
      bookingRefusalText(
        context.l10n,
        refusal,
        policies: gate.policies,
        stepMinutes: effective.stepMinutes,
      ),
      replace: true,
    );
    return true;
  }

  /// #903 — the day on this seat, when more than one booking shares it.
  /// Returns true when the tap was handled here.
  Future<bool> _seatDayHandled(
    FloorPlan plan,
    Seat seat,
    List<Reservation> reservations,
    HalfDayWindow window,
    String? myMemberId,
  ) async {
    if (!ref
        .read(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.seatDayTimeline)) {
      return false;
    }
    // #908 — the same workspace-anchored day the plan draws.
    final day = workDayWindow(window.start, hours: bookingGateOf(ref)?.hours);
    final dayStart = day.start;
    final dayEnd = day.end;
    final segments = seatDaySegments(
      plan: plan,
      seat: seat,
      reservations: reservations,
      myMemberId: myMemberId,
      dayStart: dayStart,
      dayEnd: dayEnd,
    );
    // One booking behaves exactly as it always did.
    if (segments.length < 2) return false;
    final pick = await showSeatDaySheet(
      context,
      seat: seat,
      segments: segments,
      names: ref.read(memberNamesProvider).value ?? const {},
      dayStart: dayStart,
      dayEnd: dayEnd,
      now: ref.read(clockProvider).now(),
    );
    if (pick == null || !mounted) return true;
    switch (pick) {
      case SeatDayGap(:final start, :final end):
        await bookingSheet(
          seat,
          reservations,
          (start: start, end: end),
          plan: plan,
        );
      // #1813 — the booking that was TAPPED, by id: the same sheet one
      // booking on its own seat opens. Resolving it from the seat again
      // would hand every row the first booking of the day.
      case SeatDayBooking(:final segment):
        final booking = reservations
            .where((r) => r.id == segment.reservationId)
            .firstOrNull;
        if (booking == null) return true;
        if (segment.isMine) {
          await _mySeatSheet(seat, booking);
        } else {
          await _othersBookingTap(seat, booking, segment.state);
        }
    }
    return true;
  }

}
