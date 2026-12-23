// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rooms held, on the day page and in the planner on a phone: of one day for everyone who may see the rooms, of the
// week for the practitioner who holds them. Whoever may only see that a room is taken reads so and when, and opens
// nothing. Beside them the button that reserves one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../workspace/providers/business_date_provider.dart';
import '../../domain/session_room_reservations.dart';
import '../../providers/session_room_reservation_providers.dart';
import '../session_room_hold_sheet.dart';
import '../session_room_hold_words.dart';
import '../session_room_reserve_sheet.dart';

/// The days of the week from [weekStart] (a business date), as the holds of a page are read: one read serves the day, the
/// week and the marks above it.
RoomHoldDays roomHoldWeek(String workspaceId, DateTime weekStart) => (
  workspaceId: workspaceId,
  from: weekStart,
  to: DateTime(weekStart.year, weekStart.month, weekStart.day + DateTime.daysPerWeek),
);

/// Reserves a room on [day]: shown to whoever may.
class RoomReserveButton extends ConsumerWidget {
  const RoomReserveButton({required this.workspaceId, required this.day, super.key});

  final String workspaceId;
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(mayReserveRoomsProvider)
      ? Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          heightFactor: 1,
          child: TextButton.icon(
            key: const ValueKey('room-reserve-open'),
            icon: const Icon(Icons.meeting_room_outlined),
            onPressed: () => RoomReserveSheet.open(context, ref, workspaceId: workspaceId, day: day),
            label: Text(context.l10n.sessionRoomReserveAction),
          ),
        )
      : const SizedBox.shrink();
}

/// The rooms held on [day], or with [mine] the caller's own reservations of the week from [weekStart]; nothing while
/// there is none.
class SessionRoomHolds extends ConsumerWidget {
  const SessionRoomHolds({
    required this.workspaceId,
    required this.day,
    required this.weekStart,
    this.mine = false,
    super.key,
  });

  final String workspaceId;
  final DateTime day;
  final DateTime weekStart;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = roomHoldWeek(workspaceId, weekStart);
    final dateOf = ref.watch(businessDateOfProvider);
    return AsyncReadBody<List<RoomHold>>.part(
      value: ref.watch(sessionRoomHoldsProvider(week)).shownRead(filming: ref.watch(recordingPrivacyProvider)),
      onRetry: () => ref.invalidate(sessionRoomHoldsProvider(week)),
      retryKey: const ValueKey('room-holds-retry'),
      data: (holds) {
        final shown = [for (final h in holds) if (mine ? h.mine : roomHeldOn(h, day, dateOf)) h];
        if (shown.isEmpty) return const SizedBox.shrink();
        final l10n = context.l10n;
        return Card.outlined(
          key: const ValueKey('room-holds'),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        mine ? l10n.sessionRoomHoldsMine : l10n.sessionRoomHoldsTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    HelpDot(l10n.sessionRoomHoldsTitle, anchor: HelpAnchor.sessionRoomReserve),
                  ],
                ),
                for (final h in shown) _HoldTile(workspaceId: workspaceId, hold: h, namesDay: mine),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Whether [hold] takes its room at any moment of [day], days being read by [dateOf].
bool roomHeldOn(RoomHold hold, DateTime day, DateTime Function(DateTime instant) dateOf) =>
    !dateOf(hold.heldFrom).isAfter(day) &&
    !dateOf(hold.heldUntil.subtract(const Duration(microseconds: 1))).isBefore(day);

/// One room held.
class _HoldTile extends ConsumerWidget {
  const _HoldTile({required this.workspaceId, required this.hold, required this.namesDay});

  final String workspaceId;
  final RoomHold hold;

  /// The list holds several days: each line names its own.
  final bool namesDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final hours = roomHoursWords(
      businessClockFormatOf(context),
      // its reader is told the time reserved; anyone else how long the room is taken, buffers included
      hold.details?.startsAt ?? hold.heldFrom,
      hold.details?.endsAt ?? hold.heldUntil,
      dateOf: ref.watch(businessDateOfProvider),
      day: namesDay,
    );
    return ListTile(
      key: ValueKey('room-hold-${hold.key}'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.meeting_room_outlined),
      title: Text('${hold.room} · ${roomHoldTitle(l10n, hold)}'),
      subtitle: Text([hours, ...roomHoldLines(l10n, hold)].join('\n')),
      trailing: hold.details == null ? null : const Icon(Icons.chevron_right),
      onTap: hold.details == null ? null : () => RoomHoldSheet.open(context, ref, workspaceId: workspaceId, hold: hold),
    );
  }
}
