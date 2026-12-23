// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the plan adds to the sheet of somebody else's booking for whoever runs the desk: checking the person in or out and
// writing to them. Changing and cancelling the booking are the sheet's own acts, the same wherever it is opened.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../reservations/domain/reservation.dart';
import '../../../reservations/presentation/booking_error_text.dart';
import '../../../reservations/presentation/other_booking_actions.dart';
import '../../../reservations/providers/reservation_providers.dart';
import '../../domain/seat.dart';

/// The acts the plan offers on somebody else's booking [of] a seat, each only when [offers] asks for it: a check-in while its
/// window is open, a check-out where the business lets the desk end one, a message. The server judges each again.
///
/// [afterWrite] runs once a check-in or check-out succeeded: the caller refreshes what shows bookings (#2495: so the plan
/// does not import the events feature for it). [stepMinutes] is the grid a refusal may name.
List<BookingDeskAct> adminSeatActs(
  BuildContext context,
  WidgetRef ref, {
  required ({Seat seat, Reservation other, String name}) of,
  required ({bool checkIn, bool checkOut, bool message}) offers,
  required int? stepMinutes,
  required void Function() afterWrite,
}) {
  final l10n = context.l10n;
  final (:seat, :other, :name) = of;
  Future<void> write(_OtherSeatAction action) async {
    if (!context.mounted) return;
    if (await _wroteOnOther(context, ref, action, other.id, stepMinutes: stepMinutes)) afterWrite();
  }

  return [
    if (offers.checkIn)
      (
        key: const ValueKey('check-in-sheets-check-in-for'),
        icon: Icons.login,
        label: l10n.planCheckInFor(name),
        run: () => unawaited(write(_OtherSeatAction.checkIn)),
      ),
    if (offers.checkOut)
      (
        key: const ValueKey('admin-check-out'),
        icon: Icons.logout,
        label: l10n.planCheckOutFor(name),
        run: () => unawaited(write(_OtherSeatAction.checkOut)),
      ),
    // #622 — opens the conversation with the holder, seeded with the reservation reference
    if (offers.message)
      (
        key: const ValueKey('admin-message-reserver'),
        icon: Icons.chat_outlined,
        label: l10n.spaceMessageReserver(name),
        run: () => unawaited(messageReserver(context, ref, blocking: other, name: name, spaceName: seat.name)),
      ),
  ];
}

/// What the desk writes on somebody else's visit from the plan.
enum _OtherSeatAction {
  checkIn('checkin'),
  checkOut('checkout');

  const _OtherSeatAction(this.wire);

  /// The act as the plan's trace names it.
  final String wire;
}

/// Runs [action] on the reservation [id]: whether it was done. A refusal is said in the server's own reason.
Future<bool> _wroteOnOther(
  BuildContext context,
  WidgetRef ref,
  _OtherSeatAction action,
  String id, {
  required int? stepMinutes,
}) async {
  final repo = ref.read(reservationRepositoryProvider);
  try {
    await switch (action) {
      _OtherSeatAction.checkIn => repo.checkIn(id),
      // #814 — the policy-gated admin check-out (0116 v2 re-checks).
      _OtherSeatAction.checkOut => repo.checkOut(id),
    };
    return true;
  } on Object catch (e, st) {
    debugPrint('admin ${action.wire} on other failed: $e\n$st');
    TraceLogger.instance.error('plan', 'admin ${action.wire} on other failed',
        error: e, stackTrace: st);
    if (!context.mounted) return false;
    final l10n = context.l10n;
    AppSnack.error(
      context,
      bookingErrorText(
        l10n,
        e,
        l10n.workspaceGenericError,
        stepMinutes: stepMinutes,
      ),
      replace: true,
    );
    return false;
  }
}
