// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/booking/my_seat_action.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/lexicon.dart';
import '../../../../core/settings/booking_windows.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../reservations/domain/reservation.dart';
import '../../../workspace/domain/booking_granularity.dart';
import '../../domain/seat.dart';

/// The check-in bottom sheets of the live plan, extracted from
/// PlanScreen (#408 grew it past its length budget). Pure UI — the
/// caller reads the clock, performs the repository calls and maps
/// errors; presence gating lives in [Reservation.checkInWindowOpen].

/// Sheet on MY reservation: check out / check in / cancel / request
/// deletion, returned as a [MySeatAction] (null = dismissed; #4157: a closed
/// type, so an unknown choice cannot reach a command). Outside the check-in window
/// (#408) the check-in tile is disabled and explains itself — [now] must
/// be the REAL clock, never the browsed instant. [cancellable] and
/// [deletionRequestable] come from the #2328 rule (`ownBookingRemoval`)
/// the booking's detail sheet reads too, so both offer the same action
/// for the same state. A rental that is not the person's
/// to cancel says instead that the business changes or ends it.
Future<MySeatAction?> showMySeatSheet(
  BuildContext context, {
  required Seat seat,
  required Reservation mine,
  required DateTime now,
  required bool cancellable,
  required bool deletionRequestable,
  BookingGranularity? granularity,
}) {
  final l10n = context.l10n;
  final leeway = ProviderScope.containerOf(context).read(bookingWindowsProvider).checkInLeeway;
  // #490 — the window opens on the WORKSPACE clock. #636: the instant
  // comes from the reservation's OWN rule, so the tile never announces
  // a time the gate does not use (it hard-coded 15 minutes while the
  // gate had widened to the grid step, or opened for the whole day).
  final opensWall = WorkspaceTime.wall(mine.checkInOpensAt(granularity: granularity, leeway: leeway));
  final nowWall = WorkspaceTime.wall(now);
  final opensOnAnotherDay = opensWall.year != nowWall.year ||
      opensWall.month != nowWall.month ||
      opensWall.day != nowWall.day;
  final opensAt = appFormatOf(context).time(mine.checkInOpensAt(granularity: granularity, leeway: leeway));
  final opensOn = appFormatOf(context).dates(DateShape.monthDay).format(opensWall);
  return showAppSheet<MySeatAction>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              seat.name.isEmpty
                  ? (l10n.planYourSeat)
                  : seat.name,
            ),
            subtitle: Text(
              // #908 — the space's clock (or the member's own, when they
              // asked for it) — never the device's behind its back: the
              // opening time two lines up already reads that way.
              '${appFormatOf(context).shortDate(mine.startsAt)}, '
              '${appFormatOf(context).time(mine.startsAt)}'
              ' – '
              '${appFormatOf(context).time(mine.endsAt)}',
            ),
          ),
          if (mine.status == ReservationStatus.checkedIn)
            ListTile(
              key: ValueKey('check-in-sheets-plan-check-out-button-${granularity?.name}'),
              leading: const Icon(Icons.logout),
              title: Text(l10n.planCheckOutButton),
              onTap: () => Navigator.of(context).pop(MySeatAction.checkOut),
            )
          else if (mine.checkInWindowOpen(now, granularity: granularity, leeway: leeway))
            ListTile(
              key: ValueKey('check-in-sheets-plan-check-in-button-${granularity?.name}'),
              leading: const Icon(Icons.login),
              title: Text(lexiconText(context, key: 'planCheckInButton', fallback: l10n.planCheckInButton)),
              onTap: () => Navigator.of(context).pop(MySeatAction.checkIn),
            )
          else
            // Outside the window (#408): the tile explains itself
            // instead of offering a check-in the server would refuse.
            ListTile(
              enabled: false,
              leading: const Icon(Icons.login),
              title: Text(lexiconText(context, key: 'planCheckInButton', fallback: l10n.planCheckInButton)),
              subtitle: Text(
                now.isBefore(mine.startsAt)
                    ? (opensOnAnotherDay
                        ? (l10n.planCheckInOpensOn(opensOn))
                        : (l10n.planCheckInOpensAt(opensAt)))
                    : (l10n.planCheckInOverError),
              ),
            ),
          ..._removalTiles(
            context,
            mine,
            cancellable: cancellable,
            deletionRequestable: deletionRequestable,
            granularity: granularity,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    ),
  );
}

/// #4815 -- as removalRequestLabel: a completed visit is asked off the bill, never "cancelled".
String _requestLabel(AppLocalizations l10n, Reservation mine) => mine.status == ReservationStatus.completed
    ? l10n.reservationNotUsedRequestButton
    : l10n.reservationDeleteRequestButton;

/// How [mine] can be given up: the cancellation, or the request for its deletion; on a rental that is not the person's to
/// cancel also the sentence that the business changes or ends it.
List<Widget> _removalTiles(
  BuildContext context,
  Reservation mine, {
  required bool cancellable,
  required bool deletionRequestable,
  required BookingGranularity? granularity,
}) {
  final l10n = context.l10n;
  return [
    if (mine.rented && !cancellable)
      ListTile(
        key: const ValueKey('check-in-sheets-note'),
        leading: const Icon(Icons.info_outline),
        title: Text(l10n.bookingRentedByBusiness),
      ),
    if (cancellable)
      ListTile(
        key: ValueKey('check-in-sheets-plan-cancel-reservation-button-${granularity?.name}'),
        leading: const Icon(Icons.cancel_outlined),
        title: Text(l10n.planCancelReservationButton),
        onTap: () => Navigator.of(context).pop(MySeatAction.cancel),
      )
    else if (deletionRequestable)
      ListTile(
        key: ValueKey('check-in-sheets-request-deletion-button-${granularity?.name}'),
        leading: const Icon(Icons.delete_outline),
        title: Text(_requestLabel(l10n, mine)),
        onTap: () => Navigator.of(context).pop(MySeatAction.requestDeletion),
      ),
  ];
}
