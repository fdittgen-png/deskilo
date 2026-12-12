// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../events/domain/workspace_event.dart';

/// #4825 -- what a decision is about, read from the event's row where the row
/// is read: the amount it asks for and the day it starts, either absent.
extension AttentionEventFacts on WorkspaceEvent {
  int? get askedAmountMinor => (payload['amount_cents'] as num?)?.toInt();

  DateTime? get askedStart =>
      DateTime.tryParse('${payload['starts_at'] ?? ''}');
}
