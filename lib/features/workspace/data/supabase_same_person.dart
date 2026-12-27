// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question "who is here already" and the pair told apart, as the server answers them.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/people/data/person_hit_wire.dart';
import '../../../core/people/same_person.dart';

/// Asks the server of a business.
class SupabaseSamePerson implements SamePersonPort {
  const SupabaseSamePerson(this._client);

  final SupabaseClient _client;

  @override
  Future<SamePersonAnswer> ask(String workspaceId, PersonFacts facts) async {
    final answer = await _client.rpc<Object?>(
      'same_person_v1',
      params: {'p_workspace': workspaceId, 'p_facts': facts.toWire()},
    );
    JsonReader.of(answer, context: 'same_person_v1');
    final map = answer! as Map<Object?, Object?>;
    return (
      hits: [for (final hit in (map['hits'] as List<Object?>?) ?? const []) ?personHitOf(hit, context: 'same_person_v1')],
      more: map['more'] == true,
    );
  }

  @override
  Future<void> tellApart(
    String workspaceId, {
    required PersonHitKind kind,
    required String id,
    required List<PersonHit> others,
    required String requestId,
  }) => _client.rpc<Object?>('people_tell_apart_v1', params: {
    'p_workspace': workspaceId,
    'p_kind': kind.wire,
    'p_id': id,
    'p_others': [for (final other in others) {'kind': other.kind.wire, 'id': other.id}],
    'p_request_id': requestId,
  });
}
