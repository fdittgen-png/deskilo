// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question "who is here already" and the pair told apart, as the server answers them.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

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
      hits: [for (final hit in (map['hits'] as List<Object?>?) ?? const []) ?_hitOf(hit)],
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

/// One hit of the answer; null for a kind this app does not know yet.
PersonHit? _hitOf(Object? json) {
  final r = JsonReader.of(json, context: 'same_person_v1');
  final kind = PersonHitKind.values.where((k) => k.wire == r.string('kind')).firstOrNull;
  if (kind == null) return null;
  final map = json! as Map<Object?, Object?>;
  final of = map['of'];
  return PersonHit(
    kind: kind,
    id: r.string('id'),
    name: r.stringOr('name'),
    relation: switch (map['relation']) {
      'works_for' => PersonHitRelation.worksFor,
      'contact_of' => PersonHitRelation.contactOf,
      _ => PersonHitRelation.same,
    },
    strength: switch (map['strength']) {
      'probably' => PersonHitStrength.probably,
      'could_be' => PersonHitStrength.couldBe,
      _ => PersonHitStrength.nameOnly,
    },
    reason: r.stringOr('reason'),
    since: r.dateTimeOrNull('since'),
    until: r.dateTimeOrNull('until'),
    archived: map['archived'] == true,
    invoices: map['invoices'] as int?,
    roles: {for (final role in (map['roles'] as List<Object?>?) ?? const []) '$role'},
    of: of is Map ? of['name'] as String? : null,
  );
}
