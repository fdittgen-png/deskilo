// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/booking_windows.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/act_trace.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/providers/event_providers.dart';
import '../../../plan/domain/floor_plan.dart';
import '../../../plan/domain/seat.dart';
import '../../../plan/presentation/seat_occupancy.dart';
import '../../../workspace/domain/booking_granularity.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/act_on_space.dart';
import '../../domain/booking_gate.dart';
import '../../domain/reservation.dart';
import '../../domain/space_act.dart';
import '../../providers/reservation_providers.dart';
import '../booking_error_text.dart';
import '../booking_gate_scope.dart';
import 'message_reserver.dart';
import 'space_act_form.dart';

/// #622 — the authenticated act sheet: scanning a seat's QR card (or
/// tapping its chair's NFC tag, or picking it in a desk/office space
/// sheet) opens the SAME action + derived-period flow as the kiosk
/// one-sheet ([SpaceActForm]) — no badge step, the signed-in member
/// confirms and the normal repository calls act:
///
/// - own reservation the check-in rules accept → check THAT in;
/// - free → the walk-up `create(checkIn: true)` books implicitly;
/// - held by another member → the blocking booking is named and, with
///   messaging on, "Message …" opens the conversation seeded with the
///   reservation reference.
Future<void> showSpaceActSheet(
  BuildContext context, {
  required Seat seat,
  FloorPlan? plan,
  required String title,
}) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (context) => _SpaceActSheet(seat: seat, plan: plan, title: title),
);

class _SpaceActSheet extends ConsumerStatefulWidget {
  const _SpaceActSheet({
    required this.seat,
    this.plan,
    required this.title,
  });

  final Seat seat;

  /// The seat's floor plan when the opener has it — lets the blocking
  /// resolution see whole-desk/office/level bookings covering the seat.
  final FloorPlan? plan;
  final String title;

  @override
  ConsumerState<_SpaceActSheet> createState() => _SpaceActSheetState();
}

class _SpaceActSheetState extends ConsumerState<_SpaceActSheet> {
  bool _busy = false;

  BookingGranularity get _granularity =>
      ref.watch(bookingGranularityProvider).value ??
      BookingGranularity.flexible;

  /// Today's reservations — client-side outcome resolution (#622): my
  /// own booking to check in, or the blocking one to message about.
  List<Reservation> _dayReservations(DateTime now) =>
      ref.watch(reservationsForDayProvider(dayKeyOf(ref.watch(businessDateOfProvider)(now)))).value ?? const [];

  /// ANOTHER member's reservation holding this seat over the chosen
  /// window — the seat's own booking or a whole desk/office/level one
  /// covering it (space overlays' semantics via [occupantOnSeat]).
  Reservation? _blocking(
    List<Reservation> reservations,
    SpaceActChoice choice,
    String? myMemberId,
  ) {
    if (choice.action == SpaceAction.checkOut) return null;
    final plan = widget.plan;
    final covering = plan == null
        ? reservations
              .where(
                (r) =>
                    r.seatId == widget.seat.id &&
                    r.coversRange(choice.start, choice.end),
              )
              .firstOrNull
        : occupantOnSeat(
            plan: plan,
            seat: widget.seat,
            reservations: reservations,
            from: choice.start,
            to: choice.end,
          );
    if (covering == null || covering.memberId == myMemberId) return null;
    return covering;
  }

  Future<void> _confirm(SpaceActChoice choice) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    final me = ref.read(myMemberProvider).value;
    if (workspace == null || _busy) return;
    final now = ref.read(clockProvider).now();
    final reservations = _dayReservations(now);
    setState(() => _busy = true);
    // #791 — the scan path resolves its target on the DEVICE too, from
    // the same day slice and the same window rule as the map. Recording
    // which branch it took is what makes "the QR worked and the map did
    // not" a comparison instead of a mystery.
    //
    // It is traced HERE, before the command, because the trace belongs to
    // this surface: the same decision reached from the kiosk is a
    // different act with different fields. `application/` decides which
    // write it is; the sheet says who asked and how.
    if (choice.action == SpaceAction.checkIn) {
      final target = myCheckInTarget(
        reservations,
        now,
        me?.id,
        seatId: widget.seat.id,
        granularity: _granularity,
        leeway: ref.read(bookingWindowsProvider).checkInLeeway,
      );
      ActTrace.booking.step('scan-check-in', {
        'seat': widget.seat.id,
        'target': target?.id,
        'route': target != null ? 'existing-reservation' : 'walk-up',
        'member': me?.id,
        'dayReservations': reservations.length,
        'granularity': _granularity.name,
      });
    }
    final SpaceActOutcome outcome;
    try {
      outcome = await actOnSpace(
        ref.read(reservationRepositoryProvider),
        (
          workspaceId: workspace.id,
          seatId: widget.seat.id,
          choice: choice,
          dayReservations: reservations,
          myMemberId: me?.id,
          now: now,
          granularity: _granularity,
          checkInLeeway: ref.read(bookingWindowsProvider).checkInLeeway,
        ),
      );
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'reservations',
        'space act failed',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      // Shared mapper — the blocked-by-other refusal keeps the sheet
      // open, where the message affordance already names the holder.
      AppSnack.error(
        context,
        bookingErrorText(
          l10n,
          e,
          l10n.workspaceGenericError,
          stepMinutes: _granularity.stepMinutes,
        ),
        replace: true,
      );
      // refused: somebody may have been faster, so what the page shows is read again
      invalidateBookingData(ref);
      return;
    }
    if (!mounted) return;
    // The two refusals are OUTCOMES, not exceptions: nothing went wrong,
    // the member asked for something they already have or no longer
    // have. They keep the sheet open, because the move left is on it.
    switch (outcome) {
      case AlreadyCheckedInHere():
        // #1135 — the sheet normally prevents this by opening on Check
        // out; this is the half that does not depend on the sheet being
        // right. The request never reached the server.
        setState(() => _busy = false);
        AppSnack.info(
          context,
          l10n.spaceAlreadyCheckedInHere,
          replace: true,
        );
        return;
      case NoActiveCheckIn():
        setState(() => _busy = false);
        AppSnack.error(
          context,
          l10n.kioskNotCheckedIn,
          replace: true,
        );
        return;
      case CheckedIntoExisting():
      case WalkedUp():
      case Reserved():
      case CheckedOut():
        break;
    }
    Navigator.of(context).pop();
    AppSnack.success(
      context,
      l10n.kioskDone,
      replace: true,
    );
    invalidateBookingData(ref);
  }

  Widget _footer(BuildContext context, SpaceActChoice choice) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final now = ref.read(clockProvider).now();
    final me = ref.watch(myMemberProvider).value;
    final reservations = _dayReservations(now);
    final names = ref.watch(memberNamesProvider).value ?? const {};
    final mine = choice.action == SpaceAction.checkIn
        ? myCheckInTarget(reservations, now, me?.id,
            seatId: widget.seat.id,
            granularity: _granularity,
            leeway: ref.watch(bookingWindowsProvider).checkInLeeway)
        : null;
    final blocking = _blocking(reservations, choice, me?.id);
    final name = blocking == null ? '' : (names[blocking.memberId] ?? '');
    // #814 — the confirm button obeys the gate the form already shows.
    // #1135 — and the member's own standing, which the gate cannot see.
    final ownRefusal = _ownStandingRefusal(choice, l10n);
    final refused = _refusalOf(choice) != null || ownRefusal != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // #3884 — this sheet's conflict check cannot see a booking this
        // version cannot read: it says so, and the server decides.
        const UnreadableRowsNotice(areas: [reservationsArea]),
        if (mine != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.spaceYoursNow,
            key: const ValueKey('space-act-yours'),
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (ownRefusal != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            ownRefusal,
            key: const ValueKey('space-act-own-standing'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        if (blocking != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${blocking.status == ReservationStatus.checkedIn ? (l10n.planOccupiedBy(name)) : (l10n.planReservedBy(name))}'
            ' · ${l10n.planUntil(ref.watch(appFormatProvider).time(blocking.endsAt))}',
            key: const ValueKey('space-act-blocked'),
            style: theme.textTheme.bodySmall,
          ),
          if (canMessageReserver(ref, blocking)) ...[
            const SizedBox(height: AppSpacing.sm),
            MessageReserverButton(
              widgetKey: const ValueKey('space-act-message'),
              blocking: blocking,
              name: name,
              spaceName: widget.title,
            ),
          ],
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          key: const ValueKey('space-act-confirm'),
          onPressed: _busy || refused ? null : () => _confirm(choice),
          icon: const Icon(Icons.check),
          label: Text(l10n.kioskBadgeConfirm),
        ),
      ],
    );
  }

  /// #1135 — why THIS member cannot do THIS to THIS seat, before they
  /// tap. The booking gate answers about the window and the space; this
  /// answers about the member's own standing, which the gate never sees.
  ///
  /// Returning a sentence rather than a bool: "Confirm is greyed out" is
  /// not an answer, and the sequence this fixes had somebody tapping an
  /// enabled button five times.
  String? _ownStandingRefusal(SpaceActChoice choice, AppLocalizations l10n) {
    if (choice.action == SpaceAction.checkOut) return null;
    final now = ref.read(clockProvider).now();
    final me = ref.read(myMemberProvider).value;
    final live = myActiveCheckIn(_dayReservations(now), now, me?.id,
        seatId: widget.seat.id);
    // Only a choice that OVERLAPS the live check-in is impossible. A
    // member sitting here this morning may reserve this seat for the
    // afternoon; enforce_one_place counts overlaps and nothing else, and
    // so must this.
    if (live == null || !live.coversRange(choice.start, choice.end)) {
      return null;
    }
    return l10n.spaceAlreadyCheckedInHere;
  }

  /// The gate's answer for [choice] (null while the feature is off).
  BookingRefusal? _refusalOf(SpaceActChoice choice) {
    if (choice.action == SpaceAction.checkOut) return null;
    final gate = bookingGateOf(ref);
    return gate?.refusalFor(
      start: choice.start,
      end: choice.end,
      walkUp: choice.action == SpaceAction.checkIn || choice.checkInNow,
      seat: widget.seat,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = ref.read(clockProvider).now();
    final gate = bookingGateOf(ref, watch: true);
    return SingleChildScrollView(
      child: SheetShell(
        title: widget.title,
        children: [
          SpaceActForm(
            granularity: _granularity,
            windows: ref.watch(bookingWindowsProvider),
            clock: ref.watch(clockProvider),
            // #1135 — already sitting here? Then the move is to leave.
            // Opening on "Check in" put the member one tap from a
            // request that could not succeed.
            initialAction:
                myActiveCheckIn(
                      _dayReservations(now),
                      now,
                      ref.read(myMemberProvider).value?.id,
                      seatId: widget.seat.id,
                    ) !=
                    null
                ? SpaceAction.checkOut
                : null,
            footer: _footer,
            refusalOf: gate == null ? null : _refusalOf,
            refusalTextOf: gate == null
                ? null
                : (refusal) => bookingRefusalText(
                      l10n,
                      refusal,
                      policies: gate.policies,
                      stepMinutes: _granularity.stepMinutes,
                    ),
          ),
        ],
      ),
    );
  }
}
