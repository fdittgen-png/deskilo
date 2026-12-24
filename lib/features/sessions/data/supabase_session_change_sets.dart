// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's drafts on the server (1092): the business's open draft read from
// `session_change_sets` (whoever manages the services reads them), saved whole through session_change_set_save and
// published through session_change_set_publish with the request id the command keeps. A read is retried on a dropped
// connection; a save or a publication never is here -- the command resends a publication with the same request id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/session_change_set.dart';
import '../domain/session_leaders.dart';
import '../domain/session_timetable.dart';
import '../domain/timetable_course.dart';

class SupabaseSessionChangeSets implements SessionChangeSetPort {
  SupabaseSessionChangeSets(this._client);

  final SupabaseClient _client;

  @override
  Future<SessionChangeSet?> draft(String workspaceId) async {
    final rows = await retryTransient(
      'session_change_sets',
      () => _client
          .from('session_change_sets')
          .select('id, revision, items')
          .eq('workspace_id', workspaceId)
          .eq('state', 'draft')
          .order('modified_datetime', ascending: false)
          .limit(1),
    );
    return rows.isEmpty ? null : changeSetOf(rows.first);
  }

  @override
  Future<SessionChangeSet> save(String workspaceId, List<PlanChange> changes, {String? id, int? revision}) async {
    final answer = JsonReader.of(
      await _client.rpc<Object?>(
        'session_change_set_save',
        params: {
          'p_workspace_id': workspaceId,
          'p_set_id': id,
          'p_expected_revision': revision,
          'p_title': null,
          'p_items': [for (final c in changes) c.toItem()],
        },
      ),
      context: 'session_change_set_save',
    );
    return SessionChangeSet(id: answer.string('set_id'), revision: answer.integer('revision'), changes: changes);
  }

  @override
  Future<PlanPublished> publish(String workspaceId, {required String id, required int revision, required String requestId}) async {
    return PlanPublished.fromJson(
      await _client.rpc<Object?>(
        'session_change_set_publish',
        params: {
          'p_workspace_id': workspaceId,
          'p_set_id': id,
          'p_expected_revision': revision,
          'p_request_id': requestId,
        },
      ),
    );
  }
}

/// A row of `session_change_sets` (1092): its id, its revision and its changes in order.
@visibleForTesting
SessionChangeSet changeSetOf(Map<String, Object?> row) {
  final r = JsonReader.of(row, context: 'session_change_sets');
  return SessionChangeSet(
    id: r.string('id'),
    revision: r.integer('revision'),
    changes: [for (final item in r.list('items')) _changeOf(JsonReader.of(item, context: 'session_change_sets.items'))],
  );
}

PlanChange _changeOf(JsonReader item) {
  if (item.string('kind') == 'entry') {
    final e = item.objectOrAbsent('entry');
    return EntryPlanned(
      TimetableEntryDraft(
        serviceId: e.string('service_id'),
        practitionerId: e.string('practitioner_id'),
        roomId: e.stringOrNull('room_id'),
        courseSeriesId: e.stringOrNull('course_series_id'),
        course: switch (e.raw('course')) {
          null => null,
          final course => TimetableCourse.fromRow(course),
        },
        weekday: e.integer('weekday'),
        startMinute: _minuteOf(e.string('starts_local')),
        durationMinutes: e.integer('duration_minutes'),
        bufferBeforeMinutes: e.intOrNull('buffer_before_minutes') ?? 0,
        bufferAfterMinutes: e.intOrNull('buffer_after_minutes') ?? 0,
        capacity: e.integer('capacity'),
        validFrom: DateTime.parse(e.string('valid_from')),
        validUntil: switch (e.stringOrNull('valid_until')) {
          final d? => DateTime.parse(d),
          null => null,
        },
        dstPolicy: DstPolicy.of(e.stringOrNull('dst_policy')),
        retired: e.isTrue('retired'),
        copiedFrom: copiedFromOf(e),
        leaders: e.raw('leaders') == null ? null : sessionLeadersOf(e),
      ),
      entryId: item.stringOrNull('entry_id'),
      expectedRevision: item.intOrNull('expected_revision'),
      from: switch (item.stringOrNull('from')) {
        final d? => DateTime.parse(d),
        null => null,
      },
      booked: BookedAnswer.of(item.stringOrNull('booked')),
    );
  }
  final c = item.objectOrNull('change');
  return DatePlanned(
    entryId: item.string('entry_id'),
    expectedRevision: item.integer('expected_revision'),
    recurrenceDate: DateTime.parse(item.string('recurrence_date')),
    travelReason: c?.stringOrNull('travel_reason'),
    booked: BookedAnswer.of(item.stringOrNull('booked')),
    change: switch (c?.stringOrNull('kind')) {
      null => null,
      'cancelled' => const DateCancelled(),
      'moved' => DateMoved(
        date: DateTime.parse(c!.string('moved_to_date')),
        startMinute: _minuteOf(c.string('moved_to_time')),
        practitionerId: c.stringOrNull('practitioner_id'),
        roomId: c.stringOrNull('room_id'),
        own: DateOwn.of(c),
      ),
      'places' => DatePlacesSet(c!.integer('capacity')),
      _ => DateRestaffed(
        practitionerId: c!.stringOrNull('practitioner_id'),
        roomId: c.stringOrNull('room_id'),
        own: DateOwn.of(c),
      ),
    },
  );
}

/// The minutes past midnight of a wall clock `HH:MM[:SS]`.
int _minuteOf(String clock) {
  final parts = clock.split(':');
  return int.parse(parts[0]) * Duration.minutesPerHour + int.parse(parts[1]);
}
