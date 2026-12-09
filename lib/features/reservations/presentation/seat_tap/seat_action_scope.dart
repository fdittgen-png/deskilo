// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #687 — what every action on a seat shares: the screen it acts from, the hub's
// live/browsing distinction and its granularity, the context a confirmation is
// bound to (#4157), the sentence a refusal maps to, and the staff powers the
// workspace grants. One value, handed to each action of the seat.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../plan/domain/seat_block_policy.dart';
import '../../../workspace/domain/booking_granularity.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/seat_tap_rules.dart';
import '../booking_error_text.dart';
import '../widgets/reservation_detail_sheet.dart'
    show BoundReservation, StaleReservationContext, captureBoundReservation;

/// The hub a seat is acted on from.
class SeatActionScope {
  const SeatActionScope({
    required this.context,
    required this.ref,
    required this.granularity,
    required this.isLive,
    required this.windowIsNow,
  });

  final BuildContext context;
  final WidgetRef ref;
  final BookingGranularity granularity;

  /// LIVE = today with no hand-picked window: a free-seat tap is a walk-up and
  /// seats are judged at the instant.
  final bool isLive;

  /// #772 — the browsed window contains now (workspace wall time).
  final bool windowIsNow;

  /// The sentence a server refusal maps to: closed day, seat just taken, beyond
  /// quota; #4157 a context that changed sent nothing.
  String errorText(AppLocalizations l10n, Object error, String fallback) =>
      error is StaleReservationContext
      ? l10n.reservationContextChanged
      : bookingErrorText(
          l10n,
          error,
          fallback,
          stepMinutes: granularity.stepMinutes,
        );

  /// #4157 — the commands of the context on screen, taken as a confirmation
  /// opens; null (and said) when there is none.
  BoundReservation? bind() {
    final bound = captureBoundReservation(ref);
    if (bound == null) contextChanged();
    return bound;
  }

  /// #4157 — whether [bound] is still the context on screen (else says so).
  Future<bool> stillBound(BoundReservation bound) async {
    if (await bound.isCurrent() && context.mounted) return true;
    if (context.mounted) contextChanged();
    return false;
  }

  void contextChanged() => AppSnack.info(
    context,
    context.l10n.reservationContextChanged,
    replace: true,
  );

  /// #106/#408 — staff may book for and check in other members.
  bool get actsForOthers => mayActForOthers(
    ref.read(enabledFeaturesSyncProvider),
    staff: ref.read(actsForReservationsProvider),
  );

  /// #161 — the owner always, admins with the adminSeatBlocking feature.
  bool get managesSeatBlocks => canManageSeatBlocks(
    member: ref.read(myMemberProvider).value,
    features: ref.read(enabledFeaturesSyncProvider),
    staff: ref.read(actsForReservationsProvider),
  );

  /// #106 — the members an admin may book FOR; empty = no "Book for" picker.
  List<({String id, String name})> get bookingCandidates => bookingCandidatesOf(
    ref.read(workspaceMembersProvider).value ?? const <Member>[],
    ref.read(memberNamesProvider).value ?? const {},
    mayActForOthers: actsForOthers,
  );
}

/// Opens the booking sheet for a tap; [offerWalkUp] lets the member choose
/// "I am sitting here now" there (#2016).
typedef SeatSheetOpener = Future<void> Function(
  SeatTapAt at, {
  bool offerWalkUp,
});
