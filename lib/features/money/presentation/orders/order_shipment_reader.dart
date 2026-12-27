// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who else reads the ship days and deliveries a seller enters: the linked customer the document is shared with. Said
// where they are entered, and only while the server really tells them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../workspace/providers/workspace_schema_providers.dart';
import '../../domain/counterpart.dart';
import '../../providers/counterpart_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/billing_party_link_texts.dart' show filmedName;

/// The server that first tells the buyer what the seller ships.
const int _tellsSince = 1439;

/// One sentence that names the linked customer who reads what is entered for the document [documentId] of [kind].
class OrderShipmentReader extends ConsumerWidget {
  const OrderShipmentReader({required this.workspaceId, required this.kind, required this.documentId, super.key});

  final String workspaceId;
  final CounterpartKind kind;
  final String documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tells = (ref.watch(currentWorkspaceSchemaProvider) ?? 0) >= _tellsSince;
    if (!tells || !MoneyViewData.gates(ref).linkedOrdersOn) return const SizedBox.shrink();
    // shared orders that cannot be read are none here: nothing is claimed of a customer
    final row = counterpartOf(ref.watch(counterpartsProvider(workspaceId)).settled, kind, documentId);
    if (row == null || !sellerShipmentTold(row)) return const SizedBox.shrink();
    return Text(
      context.l10n.orderShipmentReader(filmedName(ref, row.partnerId ?? row.id, row.partner)),
      key: const ValueKey('order-shipment-reader'),
    );
  }
}
