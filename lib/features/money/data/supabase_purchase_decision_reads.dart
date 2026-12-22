// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/own_decision.dart';

/// Asks the server what the reader can do with a purchase document.
class SupabasePurchaseDecisionReads implements PurchaseDecisionReads {
  const SupabasePurchaseDecisionReads(this.client);

  final SupabaseClient client;

  @override
  Future<PurchaseDecisionState> decision(String workspaceId, String purchaseId) async => PurchaseDecisionState.fromJson(
    await client.rpc<Object?>(
      'purchase_decision_state_v1',
      params: {'p_workspace_id': workspaceId, 'p_purchase_id': purchaseId},
    ),
  );
}
