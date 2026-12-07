// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the rental prices of the places (space_rental_fees, read under its policy) and the two commands
// (set_space_rental_fees_v1, space_rental_book_v1). A refusal reaches the command as the server's code.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/space_rental.dart';

class SupabaseSpaceRentalRepository implements SpaceRentalRepository {
  const SupabaseSpaceRentalRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SpaceRentalFee>> fees(String workspaceId) async {
    final rows = await fetchConfigurationList(
      table: 'space_rental_fees',
      build: () => _client
          .from('space_rental_fees')
          .select('office_id, level_id, unit, fee_cents')
          .eq('workspace_id', workspaceId),
    );
    return [for (final r in rows) SpaceRentalFee.fromJson(r)];
  }

  @override
  Future<void> setFees(
    String workspaceId, {
    String? officeId,
    String? levelId,
    required List<({RoomFeeUnit unit, int feeCents})> fees,
  }) => _client.rpc<void>(
    'set_space_rental_fees_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_office_id': officeId,
      'p_level_id': levelId,
      'p_fees': [for (final f in fees) {'unit': f.unit.wire, 'fee_cents': f.feeCents}],
    },
  );

  @override
  Future<SpaceRented> rent(
    String workspaceId, {
    required String requestId,
    required String customerId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    final answer = await _client.rpc<Object?>(
      'space_rental_book_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_customer_id': customerId,
        'p_office_id': officeId,
        'p_level_id': levelId,
        'p_starts_at': startsAt.toUtc().toIso8601String(),
        'p_ends_at': endsAt.toUtc().toIso8601String(),
      },
    );
    final r = JsonReader.of(answer, context: 'space rental');
    return (reservationId: r.string('reservation_id'), amountCents: r.integer('amount_cents'));
  }
}
