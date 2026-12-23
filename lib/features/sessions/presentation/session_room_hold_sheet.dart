// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One reservation of a room, opened by whoever may read it: when, for whom, what for, its note and whether it still waits.
// A reservation for the business's sessions offers to plan a class inside it; one still to end is moved or cancelled, the
// cancelling asked first. What the server refuses (people are booked inside, and how many) is said in its own words.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show myPermissionsProvider;
import '../application/session_room_reservation_commands.dart';
import '../domain/session_room_hire.dart' show RoomHireRecord;
import '../domain/session_room_reservations.dart';
import '../providers/session_room_hire_providers.dart' show roomHireRecordProvider, sessionRoomHirePortProvider;
import '../providers/session_room_reservation_providers.dart';
import 'session_room_hire_words.dart' show roomSetByWords;
import 'session_room_hold_words.dart';
import 'session_room_reserve_sheet.dart';
import 'widgets/room_cancel_dialog.dart';
import 'widgets/session_room_hire_customer_card.dart';
import 'widgets/session_room_hire_lines.dart';

/// What was chosen in the sheet, done once it is closed.
enum _HoldAct { plan, move, cancel }

/// One reservation opened, and what its reader chose done.
abstract final class RoomHoldSheet {
  /// Opens [hold]; nothing opens for one its reader knows no more of than that the room is taken.
  static Future<void> open(BuildContext context, WidgetRef ref, {required String workspaceId, required RoomHold hold}) async {
    final details = hold.details;
    if (details == null) return;
    final act = await showTask<_HoldAct>(
      context,
      size: TaskSize.standard,
      builder: (_) => _RoomHoldBody(workspaceId: workspaceId, hold: hold, details: details),
    );
    if (act == null || !context.mounted) return;
    switch (act) {
      case _HoldAct.plan:
        await ref.read(planClassInRoomProvider)?.call(context, ref, workspaceId, hold);
      case _HoldAct.move:
        final day = ref.read(businessDateOfProvider)(details.startsAt);
        await RoomReserveSheet.open(context, ref, workspaceId: workspaceId, day: day, moving: hold);
      case _HoldAct.cancel:
        await cancel(context, ref, workspaceId, hold, details);
    }
  }

  /// Asks, then cancels [hold]; says what became of it.
  static Future<void> cancel(BuildContext context, WidgetRef ref, String workspaceId, RoomHold hold, RoomHoldDetails details) async {
    final l10n = context.l10n;
    final hours = roomHoursWords(businessClockFormatOf(context), details.startsAt, details.endsAt,
        dateOf: ref.read(businessDateOfProvider), day: true);
    final go = await showAppDialog<bool>(
      context: context,
      builder: (_) => RoomCancelDialog(workspaceId: workspaceId, hold: hold, details: details, hours: hours),
    );
    if (go != true || !context.mounted) return;
    final outcome = await ref
        .read(sessionRoomReservationCommandsProvider)
        .cancel(workspaceId, reservationId: details.reservationId);
    if (!context.mounted) return;
    ref
      ..invalidate(sessionRoomHoldsProvider)
      ..invalidate(roomAvailabilityProvider)
      ..invalidate(roomHireRecordProvider);
    switch (outcome) {
      case RoomCommandDone(:final answer) || RoomCommandEarlierMade(:final answer):
        final said = answer.lateCharge
            ? await _chargedWords(
                l10n,
                businessClockFormatOf(context),
                ref.read(sessionRoomHirePortProvider).record(workspaceId, details.reservationId),
              )
            : answer.sessionsLeft > 0
            ? l10n.sessionRoomCancelledLeft(answer.sessionsLeft)
            : l10n.sessionRoomCancelled;
        if (context.mounted) AppSnack.success(context, said);
      case RoomCommandRefused(:final error):
        AppSnack.error(context, knownRefusalText(l10n, error) ?? l10n.sessionRoomReserveFailed);
      case RoomCommandLost():
        AppSnack.error(context, l10n.sessionRoomCancelLost);
    }
  }
}

/// That cancelling late is charged, with the amount the server kept. The cancelling is done whatever this read answers, so
/// one that fails leaves the amount out rather than say that something went wrong.
Future<String> _chargedWords(AppLocalizations l10n, AppFormat format, Future<RoomHireRecord> read) async {
  final charge = await read.then((record) => record.charge, onError: (Object _) => null);
  return charge == null
      ? l10n.sessionRoomCancelledLate
      : l10n.sessionRoomCancelledLateAmount(format.money(charge.amountMinor, currency: charge.currency));
}

/// What the reservation says, and what its reader may do with it.
class _RoomHoldBody extends ConsumerWidget {
  const _RoomHoldBody({required this.workspaceId, required this.hold, required this.details});

  final String workspaceId;
  final RoomHold hold;
  final RoomHoldDetails details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final hours = roomHoursWords(businessClockFormatOf(context), details.startsAt, details.endsAt,
        dateOf: ref.watch(businessDateOfProvider), day: true);
    final live = details.state != RoomReservationState.cancelled && details.endsAt.isAfter(ref.watch(clockProvider).now());
    final manages = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageServices);
    // a class goes into a reservation held for the business's sessions, once it is approved
    final plans = live && manages && details.purpose == RoomPurpose.business &&
        details.state == RoomReservationState.reserved && ref.watch(planClassInRoomProvider) != null;
    void close(_HoldAct act) => Navigator.of(context).pop(act);
    return SafeArea(
      child: SingleChildScrollView(
        key: const ValueKey('room-hold-sheet'),
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(hold.room, style: theme.textTheme.titleLarge)),
                HelpDot(l10n.sessionRoomHoldsTitle, anchor: HelpAnchor.sessionRoomReserve),
              ],
            ),
            Text(hours, key: const ValueKey('room-hold-when')),
            const FormGap(),
            Text(roomHoldTitle(l10n, hold), style: theme.textTheme.titleMedium),
            for (final line in [...roomHoldLines(l10n, hold), ...roomSetByWords(l10n, details)]) Text(line),
            RoomHoldPrice(workspaceId: workspaceId, hold: hold, details: details),
            if ((details.purpose, details.practitionerId) case (RoomPurpose.ownWork, final practitionerId?)) ...[
              const FormGap(),
              // says nothing to whoever does not issue invoices
              SessionRoomHireCustomerCard(
                workspaceId: workspaceId,
                practitionerId: practitionerId,
                name: details.practitioner,
              ),
            ],
            if (plans) ...[
              const FormGap(),
              FilledButton.icon(
                key: const ValueKey('room-hold-plan'),
                icon: const Icon(Icons.add),
                onPressed: () => close(_HoldAct.plan),
                label: Text(l10n.sessionRoomPlanClass),
              ),
              Text(l10n.sessionRoomPlanClassHint, style: theme.textTheme.bodySmall),
            ],
            if (live) ...[
              const FormGap(),
              if (ref.watch(mayReserveRoomsProvider))
                OutlinedButton.icon(
                  key: const ValueKey('room-hold-move'),
                  icon: const Icon(Icons.schedule_outlined),
                  onPressed: () => close(_HoldAct.move),
                  label: Text(l10n.sessionRoomMoveAction),
                ),
              TextButton.icon(
                key: const ValueKey('room-hold-cancel'),
                icon: const Icon(Icons.event_busy_outlined),
                onPressed: () => close(_HoldAct.cancel),
                label: Text(l10n.sessionRoomCancelAction),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
