// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and practitioners of a business, read and written in their tables (1065) under the table
// guards: whoever manages the services writes, the server keeps every rule.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart' show fetchAllPages;
import '../domain/session_resources.dart';

const _rooms = 'session_rooms';
const _practitioners = 'session_practitioners';
const _services = 'session_practitioner_services';
const _hours = 'session_practitioner_hours';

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

  @override
  Future<SessionRoom> saveRoom(String workspaceId, {String? id, required String name, String kind = '', int capacity = 1}) async {
    final values = {'name': name.trim(), 'kind': kind.trim().isEmpty ? null : kind.trim(), 'capacity': capacity};
    final row = id == null
        ? await _client.from(_rooms).insert({'workspace_id': workspaceId, ...values}).select().single()
        : await _client.from(_rooms).update(values).eq('id', id).eq('workspace_id', workspaceId).select().single();
    return SessionRoom.fromRow(row);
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
    final hours = await fetchAllPages(
        table: _hours,
        build: () => _client
            .from(_hours)
            .select('practitioner_id, weekday, starts, ends')
            .eq('workspace_id', workspaceId)
            .not('weekday', 'is', null)
            .order('weekday', ascending: true)
            .order('starts', ascending: true));
    final servicesOf = <String, Set<String>>{};
    for (final s in services) {
      final r = JsonReader.of(s, context: _services);
      (servicesOf[r.string('practitioner_id')] ??= {}).add(r.string('service_id'));
    }
    final hoursOf = <String, List<WeeklyHours>>{};
    for (final h in hours) {
      final r = JsonReader.of(h, context: _hours);
      (hoursOf[r.string('practitioner_id')] ??= []).add(
          (weekday: r.integer('weekday'), startMinute: _minuteOf(r.string('starts')), endMinute: _minuteOf(r.string('ends'))));
    }
    return [
      for (final row in rows)
        _practitionerOf(row, servicesOf, hoursOf),
    ];
  }

  SessionPractitioner _practitionerOf(
      Map<String, Object?> row, Map<String, Set<String>> servicesOf, Map<String, List<WeeklyHours>> hoursOf) {
    final r = JsonReader.of(row, context: _practitioners);
    final id = r.string('id');
    return SessionPractitioner(
      id: id,
      displayName: r.string('display_name'),
      publicLines: r.stringOr('public_lines'),
      publicConsent: r.isTrue('public_consent'),
      linkedToMember: r.stringOrNull('member_id') != null,
      serviceIds: servicesOf[id] ?? const {},
      hours: hoursOf[id] ?? const [],
      retired: r.stringOrNull('retired_at') != null,
    );
  }

  @override
  Future<SessionPractitioner> savePractitioner(String workspaceId, PractitionerDraft draft, {String? id}) async {
    final values = {'display_name': draft.displayName.trim(), 'public_lines': draft.publicLines.trim()};
    final row = id == null
        ? await _client.from(_practitioners).insert({'workspace_id': workspaceId, ...values}).select().single()
        : await _client.from(_practitioners).update(values).eq('id', id).eq('workspace_id', workspaceId).select().single();
    final saved = JsonReader.of(row, context: _practitioners).string('id');
    await _client.from(_services).delete().eq('workspace_id', workspaceId).eq('practitioner_id', saved);
    if (draft.serviceIds.isNotEmpty) {
      await _client.from(_services).insert([
        for (final s in draft.serviceIds) {'workspace_id': workspaceId, 'practitioner_id': saved, 'service_id': s},
      ]);
    }
    await _client.from(_hours).delete().eq('workspace_id', workspaceId).eq('practitioner_id', saved).not('weekday', 'is', null);
    if (draft.hours.isNotEmpty) {
      await _client.from(_hours).insert([
        for (final h in draft.hours)
          {
            'workspace_id': workspaceId,
            'practitioner_id': saved,
            'weekday': h.weekday,
            'starts': _timeOf(h.startMinute),
            'ends': _timeOf(h.endMinute),
          },
      ]);
    }
    return (await practitioners(workspaceId)).firstWhere((p) => p.id == saved);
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

String _timeOf(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
