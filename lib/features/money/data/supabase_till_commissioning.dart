// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4932 -- the owner's commissioning acts behind the port: `counter_evidence_record_v1`, `counter_exemption_grant_v1`
// and `counter_tse_outage_reopen_v1` (migration 1183), called as the person. A refusal is thrown as the server sent it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/till_commissioning.dart';

class SupabaseTillCommissioning implements TillCommissioningPort {
  SupabaseTillCommissioning(this._client);

  final SupabaseClient _client;

  @override
  Future<void> recordEvidence(
    String workspaceId, {
    required String kind,
    required String reference,
    String? tillId,
    String? release,
    DateTime? validUntil,
  }) async {
    await _client.rpc<Object?>(
      'counter_evidence_record_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_till_id': tillId,
        'p_kind': kind,
        'p_reference': reference.trim(),
        'p_release': release?.trim(),
        'p_valid_until': validUntil == null ? null : isoDay(validUntil),
      },
    );
  }

  @override
  Future<void> grantExemption(
    String workspaceId, {
    required String basis,
    required DateTime expiresAt,
  }) async {
    await _client.rpc<Object?>(
      'counter_exemption_grant_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_basis': basis.trim(),
        'p_expires_at': expiresAt.toUtc().toIso8601String(),
      },
    );
  }

  @override
  Future<void> setMode(
    String workspaceId, {
    required TillCommissioningMode mode,
    String? release,
  }) async {
    await _client.rpc<Object?>(
      'counter_commissioning_mode_set_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_mode': mode.wire,
        if ((release ?? '').trim().isNotEmpty) 'p_release': release!.trim(),
      },
    );
  }

  @override
  Future<void> reopenOutage(
    String workspaceId, {
    required String outageId,
    required String reason,
  }) async {
    await _client.rpc<Object?>(
      'counter_tse_outage_reopen_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_outage_id': outageId,
        'p_reason': reason.trim(),
      },
    );
  }
}
