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
/// for the same state.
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
          if (cancellable)
            ListTile(
              key: ValueKey('check-in-sheets-plan-cancel-reservation-button-${granularity?.name}'),
              leading: const Icon(Icons.cancel_outlined),
              title: Text(
                l10n.planCancelReservationButton,
              ),
              onTap: () => Navigator.of(context).pop(MySeatAction.cancel),
            )
          else if (deletionRequestable)
            ListTile(
              key: ValueKey('check-in-sheets-request-deletion-button-${granularity?.name}'),
              leading: const Icon(Icons.delete_outline),
              title: Text(
                _requestLabel(l10n, mine),
              ),
              onTap: () => Navigator.of(context).pop(MySeatAction.requestDeletion),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    ),
  );
}

/// #4418 -- what an admin chose on another member's seat.
enum OtherSeatAction {
  checkIn('checkin'),
  checkOut('checkout'),
  message('message'),
  remove('remove');

  const OtherSeatAction(this.wire);

  /// The choice as the plan's trace names it.
  final String wire;
}

/// Sheet on another member's seat for admins: check them in when they
/// are present (#408, window open) and/or OVERRULE — remove the
/// reservation entirely (#412): "the other will be removed and the user
/// and all admins/owners will be notified" (the 0007 event trigger is
/// the notification channel). Since #622 [offerMessage] adds the
/// message-the-reserver tile on top. Returns the chosen [OtherSeatAction]
/// or null; the caller performs the calls — everything is re-checked
/// server-side.
Future<OtherSeatAction?> showCheckInOtherSheet(
  BuildContext context, {
  required Seat seat,
  required Reservation other,
  required String name,
  required bool offerCheckIn,
  bool offerMessage = false,
  bool offerCheckOut = false,
}) {
  final l10n = context.l10n;
  final reservedBy = l10n.planReservedBy(name);
  return showAppSheet<OtherSeatAction>(
    context: context,
    builder: (context) => SafeArea(
      // Scrolls, never clips: the #622 message tile can push the sheet
      // past a small screen's default sheet height.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(seat.name.isEmpty ? reservedBy : seat.name),
              subtitle: Text(
                '$reservedBy · '
                '${appFormatOf(context).time(other.startsAt)}'
                ' – '
                '${appFormatOf(context).time(other.endsAt)}',
              ),
            ),
            if (offerCheckIn)
              ListTile(
                key: const ValueKey('check-in-sheets-check-in-for'),
                leading: const Icon(Icons.login),
                title: Text(l10n.planCheckInFor(name)),
                onTap: () => Navigator.of(context).pop(OtherSeatAction.checkIn),
              ),
            // #814 — the `admin_check_out` policy (0116) was enforced
            // server-side and never offered: the tile shows only where
            // the owner switched it on.
            if (offerCheckOut)
              ListTile(
                key: const ValueKey('admin-check-out'),
                leading: const Icon(Icons.logout),
                title: Text(l10n.planCheckOutFor(name)),
                onTap: () => Navigator.of(context).pop(OtherSeatAction.checkOut),
              ),
            if (offerMessage)
              ListTile(
                key: const ValueKey('admin-message-reserver'),
                leading: const Icon(Icons.chat_outlined),
                title: Text(
                  l10n.spaceMessageReserver(name),
                ),
                onTap: () => Navigator.of(context).pop(OtherSeatAction.message),
              ),
            ListTile(
              key: const ValueKey('check-in-sheets-overrule-remove'),
              leading: const Icon(Icons.person_remove_outlined),
              title: Text(
                l10n.planOverruleRemove,
              ),
              subtitle: Text(
                l10n.planOverruleHint(name),
              ),
              onTap: () => Navigator.of(context).pop(OtherSeatAction.remove),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    ),
  );
}

/// #4815 -- as removalRequestLabel: a completed visit is asked off the bill, never "cancelled".
String _requestLabel(AppLocalizations l10n, Reservation mine) => mine.status == ReservationStatus.completed
    ? l10n.reservationNotUsedRequestButton
    : l10n.reservationDeleteRequestButton;
