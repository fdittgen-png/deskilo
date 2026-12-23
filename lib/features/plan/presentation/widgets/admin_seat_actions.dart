// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../reservations/domain/reservation.dart';
import '../../../reservations/presentation/booking_error_text.dart';
import '../../../reservations/presentation/widgets/invoiced_rental_cancel.dart';
import '../../../reservations/presentation/widgets/message_reserver.dart';
import '../../../reservations/providers/reservation_providers.dart';
import '../../domain/seat.dart';
import 'check_in_sheets.dart';

/// The admin actions on ANOTHER member's seat, extracted from PlanScreen
/// (length budget): the sheet (check in while present, #408; overrule —
/// remove with notification, #412) plus the repository calls and error
/// mapping. The server re-checks authorization, window and state. Removing a
/// rental that is on an invoice is asked about first.
///
/// [afterWrite] runs once a check-in, check-out or removal succeeded: the
/// caller refreshes what shows bookings (#2495: so the plan does not
/// import the events feature for it).
Future<void> runAdminSeatActions(
  BuildContext context,
  WidgetRef ref, {
  required Seat seat,
  required Reservation other,
  required String name,
  required bool offerCheckIn,
  required int? stepMinutes,
  bool offerMessage = false,
  bool offerCheckOut = false,
  required void Function() afterWrite,
}) async {
  final action = await showCheckInOtherSheet(
    context,
    seat: seat,
    other: other,
    name: name,
    offerCheckIn: offerCheckIn,
    offerMessage: offerMessage,
    offerCheckOut: offerCheckOut,
  );
  if (action == null || !context.mounted) return;
  // #622 — the message tile opens the conversation with the holder,
  // seeded with the reservation reference; no repository act follows.
  if (action == OtherSeatAction.message) {
    await messageReserver(
      context,
      ref,
      blocking: other,
      name: name,
      spaceName: seat.name,
    );
    return;
  }
  final goAhead = await askBeforeCancelling(context, other, cancelling: action == OtherSeatAction.remove);
  if (goAhead == null || !context.mounted) return;
  if (!await _wroteOnOther(context, ref, action, other.id, name: name, stepMinutes: stepMinutes)) return;
  afterWrite();
  goAhead.cancelled();
}

/// Runs [action] on the reservation [id] of [name]: whether it was done. A removal is confirmed here, and a refusal said in
/// the server's own reason ([stepMinutes] is the grid it may name).
Future<bool> _wroteOnOther(
  BuildContext context,
  WidgetRef ref,
  OtherSeatAction action,
  String id, {
  required String name,
  required int? stepMinutes,
}) async {
  try {
    await _writeOnOther(ref, action, id);
    if (action == OtherSeatAction.remove && context.mounted) {
      AppSnack.success(
        context,
        context.l10n.planOverruleDone(name),
        replace: true,
      );
    }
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

/// The repository call [action] makes on the reservation [id]; the
/// message choice makes none (it opened the conversation instead).
Future<void> _writeOnOther(
  WidgetRef ref,
  OtherSeatAction action,
  String id,
) {
  final repo = ref.read(reservationRepositoryProvider);
  return switch (action) {
    OtherSeatAction.checkIn => repo.checkIn(id),
    // #814 — the policy-gated admin check-out (0116 v2 re-checks).
    OtherSeatAction.checkOut => repo.checkOut(id),
    // Overrule (#412): the cancel event notifies the displaced member and
    // every admin (0007 trigger).
    OtherSeatAction.remove => repo.cancel(id),
    OtherSeatAction.message => Future<void>.value(),
  };
}
