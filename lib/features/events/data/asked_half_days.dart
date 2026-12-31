// SPDX-License-Identifier: AGPL-3.0-or-later
import '../domain/workspace_event.dart';

/// The half days, all requests together, that [memberId] asked for in [period] ('YYYY-MM') among [events] and nobody
/// decided yet.
int askedHalfDaysOf(
  Iterable<WorkspaceEvent> events, {
  required String? memberId,
  required String period,
}) => [
  for (final e in events)
    if (e.type == EventType.quota &&
        e.isPending &&
        e.actorMemberId == memberId &&
        e.payload['period'] == period)
      if (e.payload['half_days'] case final int halfDays) halfDays,
].fold(0, (sum, halfDays) => sum + halfDays);
