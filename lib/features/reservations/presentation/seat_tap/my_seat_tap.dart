// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #408 — a tap on my own seat: check in, check out, cancel, or ask for the
// booking's deletion. Presence rule: check-in means "I am standing here NOW",
// so the REAL clock decides, never the browsed instant.
import '../../../../core/booking/my_seat_action.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/booking_windows.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/act_trace.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../events/providers/event_providers.dart';
import '../../../plan/domain/seat.dart';
import '../../../plan/presentation/widgets/check_in_sheets.dart';
import '../../../task_recorder/application/booking_observation.dart';
import '../../../task_recorder/domain/action_registry.dart'
    show RecorderActions, RecorderOutcomes;
import '../../../task_recorder/presentation/recorder_seam.dart';
import '../../domain/own_booking_removal.dart';
import '../../domain/reservation.dart';
import '../booking_trace_points.dart';
import '../widgets/reservation_detail_sheet.dart'
    show ownBookingRemovalOf, requestBookingDeletion;
import 'seat_action_scope.dart';

/// My own booking [mine] on [seat], acted on through the context it was opened
/// in (#4157).
Future<void> openMySeat(
  SeatActionScope scope,
  Seat seat,
  Reservation mine,
) async {
  final SeatActionScope(:context, :ref, :granularity) = scope;
  final l10n = context.l10n;
  final bound = scope.bind(); // #4157: acts here, or acts nowhere
  if (bound == null) return;
  final now = ref.read(clockProvider).now();
  final leeway = ref.read(bookingWindowsProvider).checkInLeeway;
  final windowOpen = mine.checkInWindowOpen(
    now,
    granularity: granularity,
    leeway: leeway,
  );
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
  traceMySeatAction(
    mine: mine,
    action: action?.wireName,
    windowOpen: windowOpen,
  );
  if (action == null && context.mounted) {
    recordTaskStep(ref, RecorderActions.closeMyReservation); // #1881
  }
  if (action == null || !context.mounted) return;
  if (action == MySeatAction.requestDeletion) {
    await requestBookingDeletion(context, ref, mine, bound: bound);
    return;
  }
  // #1881 — the attempt before the command, its real answer after.
  final command = myReservationCommand(action);
  final recorded = command == null
      ? null
      : recordTaskAttempt(ref, command.action);
  try {
    await bound.perform(action, mine.id);
    if (command != null) recorded?.resolve(command.done);
  } on Object catch (e, st) {
    recorded?.resolveWith(
      errorObservation(
        e,
        refused: RecorderOutcomes.reservationRefused,
        unknown: RecorderOutcomes.reservationUnknown,
      ),
    );
    // #1030 — the server's own code/message/details/hint, so an action that
    // renders a generic sentence still names its cause.
    ActTrace.booking.failed('reservation-action', e, st, {
      'action': action.wireName,
      'reservation': mine.id,
      'server': ActTrace.serverAnswer(e),
    });
    if (!context.mounted) return;
    // MAPPED, not generic. #186 — the check-in RPC also asserts the workspace
    // is open (migration 0013), and a closed day, a seat taken a second ago and
    // a quota refusal each have their own sentence.
    AppSnack.error(
      context,
      scope.errorText(l10n, e, l10n.workspaceGenericError),
      replace: true,
    );
    return;
  }
  // #4157 — a later switch does not make its answer the new context's.
  if (context.mounted && await bound.isCurrent()) invalidateBookingData(ref);
}
