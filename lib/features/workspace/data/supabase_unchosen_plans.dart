// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plans nobody chose, as one mixin composed into
// `SupabaseWorkspaceRepository`.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/unchosen_plans_repository.dart';

/// Reads and takes away the plans nobody chose, with the server's two
/// commands for it.
mixin SupabaseUnchosenPlans implements UnchosenPlansRepository {
  /// The client of the class this is mixed into.
  SupabaseClient get client;

  @override
  Future<UnchosenPlans> fetchUnchosenPlans(String workspaceId) async {
    final r = JsonReader.of(
      await client.rpc<Object?>(
        'unchosen_plans_v1',
        params: {'p_workspace_id': workspaceId},
      ),
      context: 'unchosen plans',
    );
    return UnchosenPlans(
      people: r.objects(
        'people',
        (person) => UnchosenPlan(
          memberId: person.string('member_id'),
          share: person.integer('share'),
          monthlyMinor: person.integer('monthly_minor'),
        ),
      ),
      monthlyMinor: r.integer('monthly_minor'),
      revision: r.string('revision'),
    );
  }

  @override
  Future<UnchosenPlansCleared> clearUnchosenPlans(
    String workspaceId,
    UnchosenPlans seen,
  ) async {
    final r = JsonReader.of(
      await client.rpc<Object?>(
        'unchosen_plans_clear_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_revision': seen.revision,
          'p_members': [for (final person in seen.people) person.memberId],
        },
      ),
      context: 'unchosen plans taken away',
    );
    return (changed: r.integer('changed'), waiting: r.integer('waiting'));
  }
}
