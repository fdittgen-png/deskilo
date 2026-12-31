// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stopped halfway outside DesKilo, from the server of the business.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/data/released_call.dart';
import '../domain/stopped_outside.dart';

/// Reads `stopped_outside_v1`, once for the sources that ask together, and what other servers refused. A server that has not taken the migration yet has no such read,
/// and then there is nothing to tell; any other failure is thrown, so that the list says the part could not be read.
class SupabaseStoppedOutside implements StoppedOutsideRepository {
  SupabaseStoppedOutside(this._client);

  final SupabaseClient _client;

  /// The read to come for each business: the sources in it, and the answer they wait for.
  final _next = <String, ({Set<StoppedSource> sources, Future<Map<StoppedSource, List<StoppedOutside>>> answer})>{};

  @override
  Future<List<StoppedOutside>> of(String workspaceId, StoppedSource source) async {
    final next = _next[workspaceId] ??= (
      sources: {},
      // a turn later, when the other sources of the page have asked too
      answer: Future(() => _read(workspaceId, _next.remove(workspaceId)!.sources)),
    );
    next.sources.add(source);
    return (await next.answer)[source] ?? const [];
  }

  /// What waits in each of [sources].
  Future<Map<StoppedSource, List<StoppedOutside>>> _read(String workspaceId, Set<StoppedSource> sources) => callOrReleased(
    _client,
    function: 'stopped_outside_v1',
    call: () async {
      final said = JsonReader.of(
        await _client.rpc<Object?>('stopped_outside_v1', params: {
          'p_workspace_id': workspaceId,
          'p_sources': [for (final s in sources) s.name],
        }),
        context: 'stopped_outside_v1',
      );
      return {for (final s in sources) s: _rows(said.list(s.name), StoppedOutside.fromJson)};
    },
    released: () async => const {},
  );

  @override
  Future<List<RefusedStatuses>> refused() async {
    final said = await Future.wait([
      _refused('instance_refused_statuses_v1', RefusedStatuses.fromJson),
      _refused('instance_refused_memberships_v1', RefusedStatuses.membership),
    ]);
    return [...said.first, ...said.last];
  }

  /// The rows of one [function] that says what was refused.
  Future<List<RefusedStatuses>> _refused(String function, RefusedStatuses Function(JsonReader) read) => callOrReleased(
    _client,
    function: function,
    call: () async => _rows(await _client.rpc<Object?>(function), read),
    released: () async => const [],
  );

  @override
  Future<StatusesAgain> sendAgain(String id) async {
    final said = JsonReader.of(
      await _client.rpc<Object?>('instance_refused_statuses_again_v1', params: {'p_installation_id': id}),
      context: 'instance_refused_statuses_again_v1',
    );
    return (again: said.integer('again'), late: said.integer('late'));
  }

  @override
  Future<int> settle(List<String> messages, String note) async => JsonReader.of(
    await _client.rpc<Object?>('instance_refused_statuses_settle_v1', params: {'p_messages': messages, 'p_note': note}),
    context: 'instance_refused_statuses_settle_v1',
  ).integer('settled');

  @override
  Future<List<SettledStatuses>> settled() => callOrReleased(
    _client,
    function: 'instance_settled_statuses_v1',
    call: () async => _rows(await _client.rpc<Object?>('instance_settled_statuses_v1'), SettledStatuses.fromJson),
    released: () async => const [],
  );

  /// Each row of the list [said].
  static List<T> _rows<T>(Object? said, T Function(JsonReader) read) => [
    for (final row in said! as List) read(JsonReader.of(row, context: 'stopped outside')),
  ];
}
