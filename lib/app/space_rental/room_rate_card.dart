// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rate card of one room, opened from the room itself: the same task the page of the rate cards opens, once the
// prices, the rooms and the practitioners are read.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/l10n/context_l10n.dart';
import '../../core/privacy/recording_providers.dart';
import '../../core/state/settled_value.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/async_read_body.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../features/sessions/domain/session_resources.dart' show SessionRoom;
import '../../features/sessions/providers/session_room_hire_providers.dart' show openRoomRateCardProvider;
import '../../features/workspace/providers/workspace_providers.dart';
import 'rate_card_access.dart';
import 'rate_card_task.dart';
import 'rentable_places.dart';

/// Gives the studio's rooms their rate card, for whoever prices the rooms practitioners hire.
final Override openRoomRateCardFromApp = openRoomRateCardProvider.overrideWith(
  (ref) => pricesHiredRooms(ref.watch(enabledFeaturesSyncProvider).contains, ref.watch(myPermissionsProvider))
      ? RoomRateCard.open
      : null,
);

/// The room's card once everything it shows is read.
@visibleForTesting
class RoomRateCard extends ConsumerWidget {
  const RoomRateCard({required this.workspaceId, required this.roomId, super.key});

  /// Opens the rate card of [room].
  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, SessionRoom room) => showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => RoomRateCard(workspaceId: workspaceId, roomId: room.id),
  );

  final String workspaceId;
  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(currentWorkspaceProvider).value?.currencyCode;
    return AsyncReadBody<HiredRooms>.part(
      value: ref.watch(hiredRoomsProvider(workspaceId)).shownRead(filming: ref.watch(recordingPrivacyProvider)),
      onRetry: () => ref.invalidate(hiredRoomsProvider(workspaceId)),
      data: (hired) => AsyncReadBody<List<PriceRuleLine>>.part(
        value: ref.watch(spaceRentalLinesProvider(workspaceId)),
        onRetry: () => ref.invalidate(spaceRentalLinesProvider(workspaceId)),
        data: (lines) => AsyncReadBody<Set<String>>.part(
          value: ref.watch(spaceRentalFallbacksProvider(workspaceId)),
          onRetry: () => ref.invalidate(spaceRentalFallbacksProvider(workspaceId)),
          data: (fallbacks) {
            final place = hired.rooms.where((r) => r.place.id == roomId).firstOrNull;
            if (place == null || currency == null) return Text(context.l10n.refusalSessionRoomNoHirePrice);
            return rateCardOf(place, lines, fallbacks, hired.practitioners, workspaceId: workspaceId, currency: currency);
          },
        ),
      ),
    );
  }
}
