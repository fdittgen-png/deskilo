// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — what the reservation detail sheet's buttons do, and how far a
// booking may still be extended or shortened; the sheet decides which show.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/needed_function.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/time/calendar_days.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/act_trace.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../plan/providers/plan_focus_controller.dart';
import '../../application/change_reservation.dart';
import '../../application/rental_invoiced_move.dart';
import '../../domain/reservation.dart';
import '../../domain/reservation_repository.dart';
import '../booking_error_text.dart';
// The plan's and the workspace's providers and types, through the seat actions' one door to the other features.
import '../seat_tap/seat_tap_features.dart'
    show
        BookingActions,
        BookingGranularity,
        HalfDayWindow,
        HalfDayWindows,
        ReservationOutcomes,
        errorObservation,
        myMemberProvider,
        taskObserver;
import 'cancel_question.dart';
import 'rental_invoiced_dialog.dart';
import 'reservation_detail_sheet.dart';
import 'reservation_edit_pickers.dart';
import 'reservation_end_edges.dart';
import 'reservation_longer_time.dart';
import 'reservation_place_picker.dart';
import 'reservation_time_picker.dart';
import 'series_result_dialog.dart';

/// The actions of one booking's detail sheet ([ReservationDetailSheet]).
class ReservationDetailActions {
  const ReservationDetailActions(
    this.reservation, {
    required this.readGranularity,
    required this.seriesAllowed,
    required this.refresh,
    required this.bound,
    this.inPane = false,
    this.onRefused,
  });

  final Reservation reservation;

  /// The workspace's booking granularity, read when an action runs.
  final BookingGranularity? Function() readGranularity;

  /// Whether series booking is on, read when the times are edited.
  final bool Function() seriesAllowed;

  /// The plan and lists behind the sheet are stale after a change.
  final void Function() refresh;

  /// #4157 — the commands of the context the sheet was OPENED in, taken when
  /// it opened (never rebuilt with it). Null when no context was ready: every
  /// action then refuses, and nothing is sent.
  final BoundReservation? bound;

  /// Runs a booking command on the opened context's repository, after proving
  /// the context on screen is still that one.
  Future<T> _run<T>(Future<T> Function(ReservationRepository r) command) {
    final b = bound;
    if (b == null) return Future.error(const StaleReservationContext());
    return b.withReservations(command);
  }

  /// Whether an answer may be shown and the screens refreshed: it ran on the
  /// context that is still on screen.
  Future<bool> _stillHere() async => await bound?.isCurrent() ?? false;

  /// #3843 — the actions stand in a pane beside the calendar, not in a
  /// sheet: nothing closes after them, and cancel asks as a short task.
  final bool inPane;

  /// #3843 — where a refusal is said (the pane); else a snack.
  final void Function(String refusal)? onRefused;

  /// #182 — the plan, focused on this booking on [levelId]: every sheet
  /// still open over it is closed first, so the plan is seen.
  void showOnPlan(BuildContext context, WidgetRef ref, String levelId) {
    ref.read(planFocusControllerProvider.notifier).setFocus(
          PlanFocus(
            levelId: levelId,
            seatId: reservation.seatId,
            // #576 — a whole-desk/office/level booking highlights the
            // SPACE it covers, not nothing.
            deskId: reservation.deskId,
            officeId: reservation.officeId,
            wholeLevel: reservation.levelId != null,
            at: reservation.startsAt,
          ),
        );
    // The jump must land on a VISIBLE plan: when the detail sheet was
    // stacked over other sheets (a conversation's message link, the
    // booking sheet), those would keep covering the plan tab — close
    // every remaining sheet/dialog first (field report).
    Navigator.of(context).popUntil((route) =>
        route is! ModalBottomSheetRoute && route is! RawDialogRoute);
    context.go(Routes.plan);
  }

  /// Closes the sheet after an action; a pane stays.
  void _close(BuildContext context) {
    if (!inPane) Navigator.of(context).pop();
  }

  void _refused(BuildContext context, String refusal) {
    final say = onRefused;
    say == null ? AppSnack.error(context, refusal) : say(refusal);
  }

  /// Says why a change was refused with [error]: a rental that is on an invoice names it and leads there; any other
  /// refusal is said in the server's own reason ([stepMinutes] is the grid it may name).
  Future<void> _changeRefused(BuildContext context, Object error, {int? stepMinutes}) async {
    if (rentalInvoicedMoveOf(error) case final billed?) return showRentalInvoicedDialog(context, billed);
    final l10n = context.l10n;
    _refused(
      context,
      error is StaleReservationContext
          ? l10n.reservationContextChanged
          : bookingErrorText(l10n, error, l10n.reserveBookingFailed, stepMinutes: stepMinutes),
    );
  }

  /// Whether the server refused with [error] because the booking of places was switched off since the page read it. A rental
  /// on an invoice and a business left meanwhile say another reason themselves.
  Future<bool> _placesWentOff(WidgetRef ref, Object error) async =>
      error is! StaleReservationContext &&
      rentalInvoicedMoveOf(error) == null &&
      await neededFunctionWentOff(ref, NeededFunction.placeBooking);

  /// The question before an action: a phone sheet, or a short task.
  Future<T?> _ask<T>(BuildContext context, WidgetBuilder builder) => inPane
      ? showTask<T>(context, size: TaskSize.short, builder: builder)
      : showAppSheet<T>(context: context, builder: builder);

  BookingGranularity get _granularity =>
      readGranularity() ?? BookingGranularity.flexible;

  /// #492 — the request dialog, then the sheet closes (#2328: the plan's
  /// seat sheet files the same request through [requestBookingDeletion]).
  Future<void> requestDeletion(BuildContext context, WidgetRef ref) async {
    final b = bound;
    if (b == null) {
      _refused(context, context.l10n.reservationContextChanged);
      return;
    }
    if (!await requestBookingDeletion(context, ref, reservation, bound: b)) {
      return;
    }
    if (context.mounted) _close(context);
  }

  // ── cancel ──

  /// Same choice flow as the calendar's menu (#118): a single booking
  /// offers one cancel action; a series adds "this and following". A rental on
  /// an invoice is asked about once, with the invoice named. The dates after
  /// it are offered to the booking's own member alone: the server cancels a
  /// series for nobody else.
  Future<void> cancel(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final r = reservation;
    final goAhead = await askBeforeCancelling(context, r);
    if (goAhead == null || !context.mounted) return;
    final question = cancelQuestion(context, ref, r);
    final repeats = r.seriesId != null && r.memberId == ref.read(myMemberProvider).value?.id;
    final choice = goAhead.asked && !repeats
        ? CancelScope.thisOne
        : await _ask<CancelScope>(context, (_) => CancelScopeQuestion(question: question, repeats: repeats));
    if (choice == null || !context.mounted) return;
    // the task recorder: the attempt before, its answer after, wherever this sheet was opened from
    final recorded = taskObserver.attempt(BookingActions.cancelReservation);
    try {
      // #1234 — which occurrences a cancellation touches is a decision,
      // and it lives in application/ where a test can reach it.
      await _run((repo) => cancelReservation(repo, r, scope: choice));
      recorded?.resolve(ReservationOutcomes.cancelled);
    } on Object catch (e, st) {
      recorded?.resolveWith(
        errorObservation(
          e,
          refused: ReservationOutcomes.refused,
          unknown: ReservationOutcomes.unknown,
        ),
      );
      debugPrint('cancel failed: $e\n$st');
      TraceLogger.instance.error(
        'reservations',
        'reservation cancel failed server=${ActTrace.serverAnswer(e)}',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      _refused(
        context,
        e is StaleReservationContext
            ? l10n.reservationContextChanged
            : l10n.workspaceGenericError,
      );
      return;
    }
    // #4157 — a late answer is not the new context's to refresh or announce.
    if (!await _stillHere()) return;
    refresh();
    if (context.mounted) {
      _close(context);
      AppSnack.success(context, l10n.reservationCancelledSnack);
    }
    goAhead.cancelled();
  }

  // ── edit ──

  /// Granularity-aware window edit on the booking's own (workspace) day:
  /// half-day offers the three canonical windows, minute grids and
  /// legacy flexible offer snapped from/to pickers, full-day re-books
  /// the full day (nothing else exists to pick). The pickers open under
  /// [anchor] (the edit button) at the desk (#4795 slice 7).
  Future<void> editTimes(
    BuildContext context,
    WidgetRef ref, {
    BuildContext? anchor,
  }) async {
    final l10n = context.l10n;
    final r = reservation;
    final granularity = _granularity;
    final day = bookingDayOf(r);

    HalfDayWindow? window;
    if (granularity == BookingGranularity.halfDay) {
      window = await pickHalfDayWindow(
        context,
        l10n,
        morning: HalfDayWindows.morning(day),
        afternoon: HalfDayWindows.afternoon(day),
        fullDay: HalfDayWindows.fullDay(day),
        anchor: anchor,
      );
    } else if (granularity == BookingGranularity.fullDay) {
      window = HalfDayWindows.fullDay(day);
    } else {
      window = await pickReservationTimes(
        context,
        l10n,
        reservation,
        snap: granularity.stepMinutes ?? 15,
        snapMinutesOfDay: granularity.snapMinutesOfDay,
      );
    }
    if (window == null || !context.mounted) return;

    // Repetition on modification too: a single booking may become a
    // series here. Only offered when the workspace enables series and
    // this isn't already a series instance (changing a series' pattern
    // is out of scope — cancel + rebook for that).
    // The desk changes the one booking: only its own member makes a series of it.
    final canRepeat =
        r.seriesId == null && seriesAllowed() && r.memberId == ref.read(myMemberProvider).value?.id;
    SeriesPattern? pattern;
    if (canRepeat) {
      pattern = await pickSeriesPattern(context, l10n, anchor: anchor);
      if (!context.mounted) return;
    }

    return _saveTimes(context, ref, window, pattern);
  }

  /// Gives the booking the time [picked], as a repeat with a [pattern]. A longer time asks for the booking of places first,
  /// and again when that was switched off while the page was open.
  Future<void> _saveTimes(BuildContext context, WidgetRef ref, HalfDayWindow picked, SeriesPattern? pattern) async {
    final l10n = context.l10n;
    final granularity = _granularity;
    final longer = takesMoreOfThePlace(reservation, picked);
    if (longer && !placesAreBooked(ref)) {
      final go = await _ask<bool>(context, (_) => ReservationLongerTime(window: picked));
      if (go != true || !context.mounted) return;
    }

    final RescheduleOutcome outcome;
    try {
      // #1394 — with a pattern this is `convert_to_series` (0224): ONE
      // transaction that refuses rather than leaving the member with the
      // original cancelled and nothing in its place. It used to be a
      // client-side `cancel` followed by `createSeries`, and when no date
      // could be booked the second returned NORMALLY with an empty
      // `booked`, so nothing here ever caught it.
      outcome = await _run(
        (repo) => rescheduleReservation(
          repo,
          reservation,
          start: picked.start,
          end: picked.end,
          pattern: pattern,
          // The horizon the booking sheet starts from. The member cannot
          // change it HERE yet — the detail sheet has no repeat-end
          // affordance, and adding one is its own slice (#1394).
          until: pattern == null
              ? null
              : addCalendarDays(picked.start, 28),
        ),
      );
    } on Object catch (e, st) {
      debugPrint('reservation edit failed: $e\n$st');
      TraceLogger.instance.error(
        'reservations',
        'reservation edit failed server=${ActTrace.serverAnswer(e)}',
        error: e,
        stackTrace: st,
      );
      if (longer && await _placesWentOff(ref, e)) {
        return context.mounted ? _saveTimes(context, ref, picked, pattern) : null;
      }
      if (!context.mounted) return;
      // #574 — the server's own reason (granularity, one-place, quota),
      // not a generic "taken": the edit flow used to swallow it.
      return _changeRefused(context, e, stepMinutes: granularity.stepMinutes);
    }
    // #4157 — a late answer is not the new context's to refresh or announce.
    if (!await _stillHere()) return;
    refresh();
    if (!context.mounted) return;
    _close(context);
    // A repeat may book some dates and skip others, and the skips are
    // what the member needs to see — a generic "updated" would hide
    // them. The plain move has nothing to report beyond success.
    switch (outcome) {
      case BecameSeries(:final result):
        await showSeriesResultDialog(context, result);
      case Moved():
        AppSnack.success(context, l10n.reservationUpdatedSnack);
    }
  }

  /// The next canonical LATER end for a running booking (#574), or null
  /// when nothing later exists ([laterEndOf]).
  DateTime? laterEndFor(Reservation r) => laterEndOf(r, _granularity);

  /// The canonical EARLIER end a running booking may shrink to (#638), or
  /// null when nothing earlier is reachable ([earlierEndOf]).
  DateTime? earlierEndFor(Reservation r, DateTime now) =>
      earlierEndOf(r, now, _granularity);
  /// #574 — extend a RUNNING booking's end within the workspace's
  /// granularity. Day-based: one confirm to the day's end (that IS the
  /// only later canonical edge). Grids/hours: a snapped time picker.
  Future<void> extendEnd(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final r = reservation;
    final granularity = _granularity;
    final day = bookingDayOf(r);

    DateTime? newEnd;
    if (granularity.isDayBased) {
      newEnd = HalfDayWindows.fullDay(day).end;
    } else {
      final picked = await showAppTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(appFormatOf(context).wall(r.endsAt)),
      );
      if (picked == null || !context.mounted) return;
      newEnd = snappedOnDay(day, picked, granularity);
    }
    if (!newEnd.isAfter(r.endsAt)) {
      if (!context.mounted) return;
      AppSnack.info(context, l10n.reservationExtendLaterOnly);
      return;
    }
    await _writeEnd(context, newEnd, granularity, needsPlaces: ref);
  }

  /// #638 — free the rest of the booking: shrink a RUNNING booking's end
  /// to an earlier canonical edge, the start untouched (the server keeps
  /// it immovable anyway). Day-based granularity offers the half-day
  /// boundary — "cancel the rest of the day", the affordance the guide
  /// already described; grids/hours offer a snapped picker that refuses
  /// anything not still ahead of now.
  Future<void> endEarly(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final r = reservation;
    final granularity = _granularity;
    final now = ref.read(clockProvider).now();
    final day = bookingDayOf(r);

    DateTime newEnd;
    if (granularity.isDayBased) {
      final boundary = earlierEndFor(r, now);
      if (boundary == null) return; // the button is not offered then
      newEnd = boundary;
    } else {
      final picked = await showAppTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(appFormatOf(context).wall(r.endsAt)),
      );
      if (picked == null || !context.mounted) return;
      newEnd = snappedOnDay(day, picked, granularity);
    }
    // Ahead of now AND before the current end — the two halves of the
    // server's own rule, refused here with the reason instead of a
    // round-trip that says "invalid".
    if (!newEnd.isBefore(r.endsAt) || !newEnd.isAfter(now)) {
      if (!context.mounted) return;
      AppSnack.info(context, l10n.reservationEndEarlyAheadOnly);
      return;
    }
    await _writeEnd(context, newEnd, granularity);
  }

  /// The one write both end changes share (#638). #1234 — "I am leaving at
  /// a different time", never "I arrived at a different time": the command
  /// keeps the start out of the caller's hands, which is the rule
  /// update_reservation enforces.
  Future<void> _writeEnd(
    BuildContext context,
    DateTime newEnd,
    BookingGranularity granularity, {
    WidgetRef? needsPlaces,
  }) => _write(
    context,
    (repo) => changeReservationEnd(repo, reservation, end: newEnd),
    what: 'end change',
    needsPlaces: needsPlaces,
    stepMinutes: granularity.stepMinutes,
    done: context.l10n.reservationUpdatedSnack,
  );

  /// "Change place": the member picks a free seat on the plan
  /// ([pickSeatToMoveTo]) and the booking moves there in one step on the
  /// server, its times kept; nothing is cancelled and booked again.
  Future<void> changePlace(BuildContext context, WidgetRef ref) async {
    final seatId = await pickSeatToMoveTo(context, reservation);
    if (seatId == null || !context.mounted) return;
    await _write(
      context,
      (repo) => moveReservationToSeat(repo, reservation, seatId: seatId),
      what: 'move',
      needsPlaces: ref,
      done: context.l10n.reservationMovedSnack,
    );
  }

  /// Runs one change [command] ([what] names it in the trace) on the opened
  /// context. A refusal goes through [_changeRefused] like every
  /// neighbouring action ([stepMinutes] the grid it may name); success
  /// refreshes the screens, pops the sheet and says [done]. A change that
  /// [needsPlaces] says nothing when these were switched off meanwhile: its
  /// button has read that again and says so.
  Future<void> _write(
    BuildContext context,
    Future<Object?> Function(ReservationRepository r) command, {
    required String what,
    int? stepMinutes,
    WidgetRef? needsPlaces,
    required String done,
  }) async {
    try {
      await _run(command);
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'reservations',
        'reservation $what failed server=${ActTrace.serverAnswer(e)}',
        error: e,
        stackTrace: st,
      );
      if (needsPlaces != null && await _placesWentOff(needsPlaces, e)) return;
      if (!context.mounted) return;
      return _changeRefused(context, e, stepMinutes: stepMinutes);
    }
    // #4157 — a late answer is not the new context's to refresh or announce.
    if (!await _stillHere()) return;
    refresh();
    if (!context.mounted) return;
    _close(context);
    AppSnack.success(context, done);
  }
}
