// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and practitioners of a business, read and written in their tables (1065) under the table
// guards: whoever manages the services writes, the server keeps every rule.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, clockFromMinutes, isoDay;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/paged_fetch.dart' show fetchAllPages;
import '../../../core/data/server_error.dart' show serverErrorCode;
import '../../../core/text/collation.dart' show compareNames;
import '../../../core/trace/trace_logger.dart';
import '../domain/session_resources.dart';

const _rooms = 'session_rooms';
const _roomKinds = 'session_room_kinds';
const _practitioners = 'session_practitioners';
const _services = 'session_practitioner_services';
const _hours = 'session_practitioner_hours';
const _travel = 'session_practitioner_travel';

class SupabaseSessionResources implements SessionResourceRepository {
  SupabaseSessionResources(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SessionRoom>> rooms(String workspaceId) async {
    final rows = await fetchAllPages(
        table: _rooms,
        build: () => _client.from(_rooms).select().eq('workspace_id', workspaceId).order('name', ascending: true));
    return [for (final row in rows) SessionRoom.fromRow(row)];
  }

  /// The list the server keeps. A server from before it answers the kinds its rooms are written with.
  @override
  Future<List<String>> roomKinds(String workspaceId) async {
    try {
      final rows = await fetchAllPages(
          table: _roomKinds,
          build: () => _client.from(_roomKinds).select('name').eq('workspace_id', workspaceId).order('name', ascending: true));
      return [for (final row in rows) JsonReader.of(row, context: _roomKinds).string('name')]..sort(compareNames);
    } on Object catch (e, st) {
      if (serverErrorCode(e) case PgCode.pgrstTableNotFound || PgCode.undefinedTable) {
        TraceLogger.instance.log(TraceLevel.debug, 'sessions', 'the server keeps no list of the kinds of rooms', error: e, stackTrace: st);
        return ({for (final r in await rooms(workspaceId)) if (r.kind.isNotEmpty) r.kind}.toList())..sort(compareNames);
      }
      rethrow;
    }
  }

  @override
  Future<SessionRoom> saveRoom(String workspaceId, RoomDraft draft, {String? id, int? expectedRevision}) async {
    final (:name, :kind, :capacity, :place) = draft;
    final values = {
      'name': name.trim(),
      'kind': kind.trim().isEmpty ? null : kind.trim(),
      'capacity': capacity,
      // #4690 -- the room's place; the deprecated seat link is no longer written
      'place_kind': place?.kind,
      'place_id': place?.id,
    };
    if (id == null) return SessionRoom.fromRow(await _client.from(_rooms).insert({'workspace_id': workspaceId, ...values}).select().single());
    // #4801 -- written over the revision read only (the table's trigger moves it on, 1157); none written: it changed since
    var update = _client.from(_rooms).update(values).eq('id', id).eq('workspace_id', workspaceId);
    if (expectedRevision != null) update = update.eq('revision', expectedRevision);
    final row = await update.select().maybeSingle();
    if (row == null) {
      throw const PostgrestException(message: 'the room changed since it was read', code: DkCode.dko05, details: 'room_changed');
    }
    return SessionRoom.fromRow(row);
  }

  @override
  Future<List<RoomPlaceClash>> roomPlaceClashes(String workspaceId, String roomId) async {
    final rows = await _client.rpc<Object?>('session_room_place_clashes_v1',
        params: {'p_workspace_id': workspaceId, 'p_room_id': roomId});
    return [for (final row in (rows as List<Object?>?) ?? const []) RoomPlaceClash.fromJson(row)];
  }

  @override
  Future<void> setRoomRetired(String workspaceId, String id, {required DateTime? retiredAt}) => _client
      .from(_rooms)
      .update({'retired_at': retiredAt?.toUtc().toIso8601String()})
      .eq('id', id)
      .eq('workspace_id', workspaceId);

  @override
  Future<List<SessionPractitioner>> practitioners(String workspaceId) async {
    final rows = await fetchAllPages(
        table: _practitioners,
        build: () => _client.from(_practitioners).select().eq('workspace_id', workspaceId).order('display_name', ascending: true));
    final services = await fetchAllPages(
        table: _services,
        build: () => _client
            .from(_services)
            .select('practitioner_id, service_id')
            .eq('workspace_id', workspaceId)
            .order('practitioner_id', ascending: true)
            .order('service_id', ascending: true));
    final timesOf = {for (final times in await practitionerTimes(workspaceId)) times.id: times};
    final travelOf = await _travelMinutes(workspaceId);
    final servicesOf = <String, Set<String>>{};
    for (final s in services) {
      final r = JsonReader.of(s, context: _services);
      (servicesOf[r.string('practitioner_id')] ??= {}).add(r.string('service_id'));
    }
    return [
      for (final row in rows)
        _practitionerOf(row, servicesOf, timesOf, travelOf),
    ];
  }

  @override
  Future<List<PractitionerTimes>> practitionerTimes(String workspaceId) async {
    final hours = await fetchAllPages(
        table: _hours,
        build: () => _client
            .from(_hours)
            .select('practitioner_id, weekday, on_date, starts, ends, available')
            .eq('workspace_id', workspaceId)
            .order('practitioner_id', ascending: true)
            .order('starts', ascending: true));
    final hoursOf = <String, List<WeeklyHours>>{};
    final exceptionsOf = <String, List<HoursException>>{};
    for (final h in hours) {
      final r = JsonReader.of(h, context: _hours);
      final practitioner = r.string('practitioner_id');
      final (start, end) = (_minuteOf(r.string('starts')), _minuteOf(r.string('ends')));
      // a row is a weekly span or a dated exception, never both (1065)
      if (r.intOrNull('weekday') case final weekday?) {
        (hoursOf[practitioner] ??= []).add((weekday: weekday, startMinute: start, endMinute: end));
      } else {
        final day = DateTime.parse(r.string('on_date'));
        (exceptionsOf[practitioner] ??= []).add(
            (day: DateTime(day.year, day.month, day.day), startMinute: start, endMinute: end, available: r.isTrue('available')));
      }
    }
    return [
      for (final id in {...hoursOf.keys, ...exceptionsOf.keys})
        (
          id: id,
          hours: PractitionerHours.sortedWeekly(hoursOf[id] ?? const []),
          exceptions: PractitionerHours.sortedExceptions(exceptionsOf[id] ?? const []),
        ),
    ];
  }

  /// The minutes each practitioner of [workspaceId] needs between two places. Whoever does not manage the services is
  /// answered no row, so nobody has any; a server from before the table answers the same.
  Future<Map<String, int>> _travelMinutes(String workspaceId) async {
    try {
      final rows = await fetchAllPages(
          table: _travel,
          build: () => _client
              .from(_travel)
              .select('practitioner_id, minutes')
              .eq('workspace_id', workspaceId)
              .order('practitioner_id', ascending: true));
      return {
        for (final r in rows.map((row) => JsonReader.of(row, context: _travel))) r.string('practitioner_id'): r.integer('minutes'),
      };
    } on Object catch (e, st) {
      if (serverErrorCode(e) case PgCode.pgrstTableNotFound || PgCode.undefinedTable) {
        TraceLogger.instance.log(TraceLevel.debug, 'sessions', 'the server knows no minutes between two places', error: e, stackTrace: st);
        return const {};
      }
      rethrow;
    }
  }

  SessionPractitioner _practitionerOf(Map<String, Object?> row, Map<String, Set<String>> servicesOf,
      Map<String, PractitionerTimes> timesOf, Map<String, int> travelOf) {
    final r = JsonReader.of(row, context: _practitioners);
    final id = r.string('id');
    return SessionPractitioner(
      id: id,
      displayName: r.string('display_name'),
      publicLines: r.stringOr('public_lines'),
      publicConsent: r.isTrue('public_consent'),
      linkedToMember: r.stringOrNull('member_id') != null,
      memberId: r.stringOrNull('member_id'),
      serviceIds: servicesOf[id] ?? const {},
      hours: timesOf[id]?.hours ?? const [],
      exceptions: timesOf[id]?.exceptions ?? const [],
      travelMinutes: travelOf[id] ?? 0,
      retired: r.stringOrNull('retired_at') != null,
      revision: r.intOrNull('revision') ?? 1,
    );
  }

  /// #4798 -- the practitioner, its services and its week and exceptions in one call (1148): all of it is kept, or none
  /// of it, so a connection lost halfway never leaves the practitioner without its hours.
  @override
  Future<String> savePractitioner(String workspaceId, PractitionerDraft draft, {String? id, int? expectedRevision}) async {
    // nothing is read after it: a read that failed would make a save that went through look like one that did not
    return _client.rpc<String>('session_practitioner_save_v1', params: {
      'p_workspace_id': workspaceId,
      'p_id': id,
      'p_expected_revision': expectedRevision,
      'p_travel_minutes': ?draft.travelMinutes,
      'p_display_name': draft.displayName.trim(),
      'p_public_lines': draft.publicLines.trim(),
      'p_service_ids': [...draft.serviceIds],
      'p_hours': [
        for (final h in draft.hours)
          {'weekday': h.weekday, 'starts': clockFromMinutes(h.startMinute), 'ends': clockFromMinutes(h.endMinute)},
        for (final e in draft.exceptions)
          {
            'on_date': isoDay(e.day),
            'starts': clockFromMinutes(e.startMinute),
            'ends': clockFromMinutes(e.endMinute),
            'available': e.available,
          },
      ],
      // #4352 -- the engagements ended and added, in the same transaction (1184); none sent changes none
      if (!draft.engagements.isEmpty) 'p_engagements': draft.engagements.toJson(),
    });
  }

  /// Written on the practitioner's own row: the table's rule lets nobody but the linked person agree.
  @override
  Future<void> agreeToBeNamed(String workspaceId, String id) => _client
      .from(_practitioners)
      .update({'public_consent': true})
      .eq('id', id)
      .eq('workspace_id', workspaceId);

  @override
  Future<PractitionerAccount> setPractitionerAccount(String workspaceId, String id,
      {required String? memberId, required int expectedRevision}) async {
    final answer = JsonReader.of(
      await _client.rpc<Object?>('session_practitioner_account_v1', params: {
        'p_workspace_id': workspaceId,
        'p_practitioner_id': id,
        'p_member_id': memberId,
        'p_expected_revision': expectedRevision,
      }),
      context: 'session_practitioner_account_v1',
    );
    return (memberId: answer.stringOrNull('member_id'), revision: answer.integer('revision'));
  }

  @override
  Future<void> setPractitionerRetired(String workspaceId, String id, {required DateTime? retiredAt}) => _client
      .from(_practitioners)
      .update({'retired_at': retiredAt?.toUtc().toIso8601String()})
      .eq('id', id)
      .eq('workspace_id', workspaceId);
}

int _minuteOf(String time) {
  final parts = time.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}
