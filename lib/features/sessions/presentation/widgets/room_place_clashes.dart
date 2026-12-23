// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4719 -- under a class room on the rooms page: the bookings of its place that meet its planned classes or its reservations. Giving the room
// its place saved; these are what the owner still settles, each booking opening where it is moved or cancelled.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart' show DateShape;
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/session_resources.dart';
import '../../providers/session_providers.dart';

/// The clashes of [roomId], or nothing while there are none (or while they cannot be read: the room itself is saved).
class RoomPlaceClashes extends ConsumerWidget {
  const RoomPlaceClashes({super.key, required this.workspaceId, required this.roomId});

  final String workspaceId;
  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clashes = ref.watch(sessionRoomClashesProvider((workspaceId: workspaceId, roomId: roomId))).shownRead(filming: ref.watch(recordingPrivacyProvider)).value;
    if (clashes == null || clashes.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = businessClockFormatOf(context);
    String when(RoomPlaceClash c) =>
        '${format.datesAndTime(DateShape.weekdayMonthDay, c.startsAt)}–${format.time(c.endsAt)}';
    return Padding(
      key: ValueKey('session-room-clashes-$roomId'),
      padding: const EdgeInsetsDirectional.only(start: AppSpacing.md, end: AppSpacing.md, bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
              const SizedBox(width: AppSpacing.xs),
              Expanded(child: Text(l10n.sessionRoomClashesTitle(clashes.length), style: theme.textTheme.titleSmall)),
            ],
          ),
          Text(l10n.sessionRoomClashesHint, style: theme.textTheme.bodySmall),
          for (final c in clashes)
            ListTile(
              key: c.className.isEmpty
                  ? ValueKey('session-room-clash-reserved-$roomId-${c.reservationId}-${c.classStartsAt.millisecondsSinceEpoch}')
                  : ValueKey('session-room-clash-$roomId-${c.reservationId}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.sessionRoomClashBooking(c.person.isEmpty ? '—' : c.person, c.place)),
              // a clash that names no class is with a reservation of the room
              subtitle: Text(c.className.isEmpty
                  ? l10n.sessionRoomClashReserved(when(c))
                  : l10n.sessionRoomClashWhen(when(c), c.className)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.reservation(c.reservationId)),
            ),
        ],
      ),
    );
  }
}
