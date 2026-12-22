// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When an event took place, as the events face and the pending decisions write it under its line.
import '../../../core/i18n/app_format.dart';
import '../domain/workspace_event.dart';

/// When: the booked range when the event carries one, and when it was
/// raised.
String eventWhen(WorkspaceEvent event, AppFormat format, {required DateTime now}) {
  final start = event.payloadStart;
  final end = event.payloadEnd;
  final created = format.stamp(event.createdAt, now: now);
  if (start == null || end == null) return created;
  final range = '${format.dates(DateShape.weekdayMonthDay).format(format.wall(start))} '
      '${format.time(start)}–'
      '${format.time(end)}';
  return '$range · $created';
}
