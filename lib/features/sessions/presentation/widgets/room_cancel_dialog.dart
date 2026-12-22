// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question whether to cancel a reservation of a room, with what it costs whoever asks: nothing, a share of its price
// with the amount, or nothing because the business set its time. The business reads that its practitioner pays nothing.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/session_room_hire.dart';
import '../../domain/session_room_reservations.dart';
import '../../providers/session_room_hire_providers.dart';
import '../session_room_hire_words.dart';

/// Asks before a reservation is cancelled; answers true to go on. It is only confirmed once its practitioner knows what
/// it costs them: a cost that cannot be read is asked for again.
class RoomCancelDialog extends ConsumerWidget {
  const RoomCancelDialog({required this.workspaceId, required this.hold, required this.details, required this.hours, super.key});

  final String workspaceId;
  final RoomHold hold;
  final RoomHoldDetails details;

  /// When it is, in words.
  final String hours;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final ownWork = details.purpose == RoomPurpose.ownWork;
    final of = (workspaceId: workspaceId, reservationId: details.reservationId);
    final cost = hold.mine && ownWork ? ref.watch(roomHireRecordProvider(of)) : null;
    return AlertDialog(
      key: const ValueKey('room-hold-cancel-ask'),
      scrollable: true,
      title: Text(l10n.sessionRoomCancelTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.sessionRoomCancelBody(hold.room, hours)),
          if (cost != null)
            AsyncReadBody<RoomHireRecord>.part(
              value: cost,
              onRetry: () => ref.invalidate(roomHireRecordProvider(of)),
              retryKey: const ValueKey('room-cancel-cost-retry'),
              refusal: (error) => knownRefusalText(l10n, error),
              data: (record) => switch (roomCancelCostWords(l10n, businessClockFormatOf(context), record, details)) {
                final words? => _cost(words),
                null => const SizedBox.shrink(),
              },
            )
          else if (ownWork && ref.watch(roomsHiredOutProvider))
            _cost(l10n.sessionRoomCancelForThem),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('room-hold-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.sessionRoomCancelKeep),
        ),
        FilledButton(
          key: const ValueKey('room-hold-cancel-confirm'),
          onPressed: cost == null || cost.hasValue ? () => Navigator.of(context).pop(true) : null,
          child: Text(l10n.sessionRoomCancelAction),
        ),
      ],
    );
  }

  static Widget _cost(String words) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [const FormGap.small(), Text(words, key: const ValueKey('room-cancel-cost'))],
  );
}
