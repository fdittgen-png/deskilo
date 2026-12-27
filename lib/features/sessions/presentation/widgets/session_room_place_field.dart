// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the place of the floor plan (an office, a table, a level) a session room may be. #5150 -- read inside
// the room's sheet: a read that failed is said there with Try again, and the room keeps its place.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/place_choice/place_choice_field.dart';
import '../../../../core/ui/place_choice/place_tree.dart';
import '../../domain/session_resources.dart';

/// #4690 -- the floor-plan place a room may be; a business without a plan is not asked. #5150 -- a read that failed is said
/// with Try again, and the room keeps its place.
class SessionRoomPlaceField extends StatelessWidget {
  const SessionRoomPlaceField({super.key, required this.place, required this.onChanged});

  final RoomPlace? Function() place;
  final ValueChanged<RoomPlace?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chosen = place();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlaceChoiceField(
          look: const PlaceLineLook(keyPrefix: 'session-room-place'),
          label: l10n.sessionRoomPlace,
          kinds: roomPlaceKinds,
          offers: mayHoldClasses,
          chosen: chosen,
          noneLabel: l10n.sessionRoomPlaceNone,
          retryKey: const ValueKey('session-room-places-retry'),
          hiddenWhenEmpty: true,
          onChanged: (p) => onChanged(p?.ref),
        ),
        if (chosen != null)
          Text(
            l10n.sessionRoomPlaceNotice,
            key: const ValueKey('session-room-place-notice'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}
