// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The scan field of a delivery hands on what a code names and where that lies: a piece by its tag, a piece that left as in
// no place, and a code whose places cannot be read without any, so that the server decides.
import 'package:deskilo/features/money/domain/delivery_picks.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart' show deliveryCodesReadableProvider;
import 'package:deskilo/features/stock/domain/stock_code_resolver.dart';
import 'package:deskilo/features/stock/domain/stock_where_is.dart';
import 'package:deskilo/features/stock/presentation/delivery_scan_field.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show myPermissionsProvider;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Every code but X is the tag of a drill.
class _Codes implements StockCodeResolver {
  @override
  Future<StockCodeResolution> resolve(String workspaceId, String code) async => code == 'X'
      ? StockCodeResolution.unknown(code)
      : StockCodeResolution(
          kind: ScannedKind.tag,
          code: code,
          item: const ScannedItem(id: 'drill', name: 'Drill', unit: 'C62'),
          tagBound: true,
          tagOwnerKind: 'piece',
        );
}

/// A lies in MAIN, B was sold.
class _Where implements StockWhereIs {
  bool fails = false;

  @override
  Future<WhereIsAnswer> whereIs(String workspaceId, String itemId, {String? lotId, DateTime? at}) async {
    if (fails) throw StateError('no connection');
    WhereIsPiece piece(String tag, String state) =>
        WhereIsPiece(pieceId: 'id-$tag', state: state, locationId: 'p1', locationCode: 'MAIN', tags: [tag]);
    return WhereIsAnswer(
      itemId: itemId,
      itemName: 'Drill',
      unit: 'C62',
      onHand: ExactQuantity.parse('1'),
      places: const [],
      documents: const [],
      pieces: [piece('A', 'in_stock'), piece('B', 'sold')],
    );
  }
}

void main() {
  test('a code is read by who may see the stock, not by who may only invoice', () {
    bool readable(Set<WorkspacePermission> held) {
      final container = ProviderContainer(
        overrides: [myPermissionsProvider.overrideWithValue(held), deliveryCodesFromStock],
      );
      addTearDown(container.dispose);
      return container.read(deliveryCodesReadableProvider);
    }

    expect(readable({WorkspacePermission.issueInvoices}), isFalse);
    expect(readable({WorkspacePermission.viewStock}), isTrue);
    expect(readable({WorkspacePermission.manageStock}), isTrue);
  });

  testWidgets('a typed code is answered with its places, and the field is ready for the next', (tester) async {
    final read = <ScannedGoods>[];
    final where = _Where();
    await pumpApp(
      tester,
      Scaffold(body: DeliveryScanField(onGoods: read.add, error: 'not here')),
      overrides: [
        ...standardTestOverrides(),
        stockCodeResolverProvider.overrideWithValue(_Codes()),
        stockWhereIsProvider.overrideWithValue(where),
      ],
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('not here'), findsOneWidget);
    final field = find.byKey(const ValueKey('goods-deliver-scan'));
    for (final code in ['A', 'B', 'X', 'A']) {
      where.fails = read.length == 3;
      await tester.enterText(field, code);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(read.map((g) => (g.kind, g.code, g.places)).toList().toString(), [
      (ScannedGoodsKind.piece, 'A', {'p1': 'MAIN'}),
      (ScannedGoodsKind.piece, 'B', <String, String>{}),
      (ScannedGoodsKind.unknown, 'X', null),
      (ScannedGoodsKind.piece, 'A', null),
    ].toString());
    expect(find.descendant(of: field, matching: find.text('A')), findsNothing);
  });
}
