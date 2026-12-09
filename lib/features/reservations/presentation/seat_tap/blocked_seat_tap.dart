// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #161 — a tap on a blocked seat by the owner or a delegated admin: the sheet
// that lifts the block. #687 — blocking management came here with the Plan
// tab's job.
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../plan/domain/seat.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../widgets/blocked_seat_sheet.dart';
import 'seat_action_scope.dart';

/// Offers to unblock [seat]; the plan reloads after the answer.
Future<void> openBlockedSeat(SeatActionScope scope, Seat seat) async {
  final SeatActionScope(:context, :ref) = scope;
  final unblock = await showAppSheet<bool>(
    context: context,
    builder: (_) => BlockedSeatSheet(seatName: seat.name),
  );
  if (unblock != true || !context.mounted) return;
  await setSeatBlock(scope, seat.id);
}

/// #161 — puts [seatId] out of service [from] then, open-ended, or back in
/// service without [from]; the plan reloads after the answer.
Future<void> setSeatBlock(
  SeatActionScope scope,
  String seatId, {
  DateTime? from,
}) async {
  final SeatActionScope(:context, :ref) = scope;
  await runGuarded(
    context,
    domain: 'reservations',
    message: 'set seat block failed',
    errorText: context.l10n.workspaceGenericError,
    action: () =>
        ref.read(floorPlanRepositoryProvider).setSeatBlock(seatId, from: from),
  );
  if (context.mounted) ref.invalidate(floorPlanProvider);
}
