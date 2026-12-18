// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the place of the floor plan (an office, a table, a level) a session room may be. #5150 -- read inside
// the room's sheet: a read that failed is said there with Try again, and the room keeps its place.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/device_board.dart' show TillBoardPlace;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/session_resources.dart';
import '../../providers/session_providers.dart';

/// #4690 -- the floor-plan place a room may be; none wired hides the choice. #5150 -- a read that failed is said
/// with Try again, and the room keeps its place.
class SessionRoomPlaceField extends ConsumerWidget {
  const SessionRoomPlaceField({super.key, required this.place, required this.onChanged});

  final RoomPlace? Function() place;
  final ValueChanged<RoomPlace?> onChanged;

  static String _wire(RoomPlace? p) => p == null ? '' : '${p.kind}:${p.id}';

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<List<TillBoardPlace>>.part(
        value: ref.watch(sessionRoomPlacesProvider),
        onRetry: () => ref.invalidate(sessionRoomPlacesProvider),
        retryKey: const ValueKey('session-room-places-retry'),
        data: (plan) {
          final l10n = context.l10n;
          final places = [for (final p in plan) if (roomPlaceKinds.contains(p.kind)) p];
          if (places.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppDropdownField<String>(
              key: const ValueKey('session-room-place'),
              label: l10n.sessionRoomPlace,
              value: _wire(place()),
              items: [
                ('', l10n.sessionRoomPlaceNone),
                for (final p in places) ('${p.kind}:${p.id}', p.label),
              ],
              onChanged: (v) {
                final chosen = places.where((p) => '${p.kind}:${p.id}' == v).firstOrNull;
                onChanged(chosen == null ? null : (kind: chosen.kind, id: chosen.id));
              },
            ),
            if (place() != null)
              Text(l10n.sessionRoomPlaceNotice, key: const ValueKey('session-room-place-notice'),
                  style: Theme.of(context).textTheme.bodySmall),
          ]);
        },
      );
}
