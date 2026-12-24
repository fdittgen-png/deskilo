// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The kind of a room in its sheet: one of the business's kinds, none, or a new one, which joins the list when the room is
// saved. A list that could not be read is said with Try again, and the room keeps the kind it has.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/listed_name_field.dart';
import '../../domain/session_resources.dart';
import '../../providers/session_providers.dart' show sessionRoomKindsProvider;

/// The choice of a room's kind, kept in [kind]; empty for none.
class SessionRoomKindField extends ConsumerWidget {
  const SessionRoomKindField({super.key, required this.workspaceId, required this.kind});

  final String workspaceId;
  final TextEditingController kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<List<String>>.part(
    value: ref.watch(sessionRoomKindsProvider(workspaceId)),
    onRetry: () => ref.invalidate(sessionRoomKindsProvider(workspaceId)),
    retryKey: const ValueKey('session-room-kinds-retry'),
    data: (kinds) {
      final l10n = context.l10n;
      return ListedNameField(
        dropdownKey: const ValueKey('session-room-kind'),
        newKey: const ValueKey('session-room-kind-new'),
        fieldKey: 'roomKind',
        label: l10n.sessionRoomKind,
        helper: l10n.sessionRoomKindHint,
        controller: kind,
        names: kinds,
        noneLabel: l10n.roomKindNone,
        newLabel: l10n.roomKindNew,
        maxLength: SessionResourceLimits.kindMaxLength,
      );
    },
  );
}
