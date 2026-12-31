// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stopped halfway outside DesKilo, from the server of the business.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/data/released_call.dart';
import '../domain/stopped_outside.dart';

/// Reads `stopped_outside_v1` and `instance_refused_statuses_v1`. A server that has not taken the migration yet has no such read,
/// and then there is nothing to tell; any other failure is thrown, so that the list says the part could not be read.
class SupabaseStoppedOutside implements StoppedOutsideRepository {
  const SupabaseStoppedOutside(this._client);

  final SupabaseClient _client;

  @override
  Future<List<StoppedOutside>> of(String workspaceId, StoppedSource source) => callOrReleased(
    _client,
    function: 'stopped_outside_v1',
    call: () async => _rows(
      await _client.rpc<Object?>('stopped_outside_v1', params: {'p_workspace_id': workspaceId, 'p_source': source.name}),
      StoppedOutside.fromJson,
    ),
    released: () async => const [],
  );

  @override
  Future<List<RefusedStatuses>> refused() => callOrReleased(
    _client,
    function: 'instance_refused_statuses_v1',
    call: () async => _rows(await _client.rpc<Object?>('instance_refused_statuses_v1'), RefusedStatuses.fromJson),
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

  /// Each row of the list [said].
  static List<T> _rows<T>(Object? said, T Function(JsonReader) read) => [
    for (final row in said! as List) read(JsonReader.of(row, context: 'stopped outside')),
  ];
}
