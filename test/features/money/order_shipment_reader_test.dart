// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sentence that names the linked customer who reads the ship days and deliveries: said while the server tells them,
// and never otherwise.
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/presentation/orders/order_shipment_reader.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_schema_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _stands = {'state': 'stands'};

/// The shared order as the seller reads it, with [more] in place of what stands in the row.
Counterpart _row([Map<String, Object?> more = const {}]) => Counterpart.fromJson({
  'id': 'c1', 'side': 'seller', 'partner_name': 'Atelier', 'origin': 'purchase_order', 'received': true,
  'state': 'linked', 'version': 1, 'revision': 1, 'proposed_at': '2026-12-22T09:00:00Z',
  'payload': const {'reference': 'PO-4', 'currency': 'EUR', 'net_cents': 1000, 'lines': <Object?>[]},
  'documents': const {'sales_order': 'so'},
  'sync_state': 'in_sync', 'mine': _stands, 'theirs': _stands,
  ...more,
});

/// Pumps the sentence for the order of [row], on a server at [schema].
Future<void> _pump(WidgetTester tester, Counterpart? row, {int? schema = 1439, bool on = true, bool readable = true}) async {
  await pumpApp(
    tester,
    const Scaffold(body: OrderShipmentReader(workspaceId: 'ws', kind: CounterpartKind.salesOrder, documentId: 'so')),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {
          WorkspaceFeature.salesOrders,
          WorkspaceFeature.billingCustomers,
          if (on) WorkspaceFeature.interWorkspaceOrders,
        },
      ),
      currentWorkspaceSchemaProvider.overrideWithValue(schema),
      counterpartsProvider.overrideWith((ref, id) async => readable ? [?row] : throw Exception('no answer')),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  final sentence = find.text('Atelier reads the ship days and deliveries you enter here.');

  testWidgets('the seller reads who sees what it enters', (tester) async {
    await _pump(tester, _row());
    expect(sentence, findsOneWidget);
  });

  for (final (name, row) in [
    ('the order is not shared', null),
    ('the customer has not answered', _row(const {'state': 'proposed'})),
    ('the link has ended', _row(const {'state': 'ended'})),
    ('one of the two keeps no shared orders', _row(const {'theirs': null})),
    ('the customer has only a draft', _row(const {'theirs': {'state': 'draft'}})),
    ('the customer cancelled its order', _row(const {'theirs': {'state': 'cancelled'}})),
    ('the own order is a draft', _row(const {'mine': {'state': 'draft'}})),
    ('the customer closed its order', _row(const {'sync_state': 'diverged', 'sync_reason': 'closed'})),
  ]) {
    testWidgets('nothing is said while $name', (tester) async {
      await _pump(tester, row);
      expect(sentence, findsNothing);
    });
  }

  testWidgets('nothing is said on an older server, one that has not answered, without the function, or unread', (tester) async {
    await _pump(tester, _row(), schema: 1438);
    expect(sentence, findsNothing);
    await _pump(tester, _row(), schema: null);
    expect(sentence, findsNothing);
    await _pump(tester, _row(), on: false);
    expect(sentence, findsNothing);
    await _pump(tester, _row(), readable: false);
    expect(sentence, findsNothing);
  });
}
