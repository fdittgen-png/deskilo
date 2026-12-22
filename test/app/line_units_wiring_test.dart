// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The units a picked item is sold in, read through the app's own wiring with nobody listening, as a quotation or an order
// line reads them when an item is picked: the answer comes whole although the stock takes its time.
import 'package:deskilo/app/feature_sheets_wiring.dart';
import 'package:deskilo/features/money/providers/line_unit_offer.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/unit_conversions.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/stock/stock_items_fakes.dart';

/// Long enough for a provider nobody listens to to be disposed while the stock is still answering.
const _slow = Duration(milliseconds: 20);

/// A stock that answers late.
class _LateStock extends FakeItemConfig {
  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async {
    await Future<void>.delayed(_slow);
    return StockItemConfig(
      itemId: itemId,
      revision: 1,
      stockable: true,
      purchasable: true,
      sellable: true,
      inventoryUnit: 'piece',
      tracking: 'none',
      shelfLifeDays: null,
      units: const [],
      codes: const [],
    );
  }
}

void main() {
  test('the units of an item are read whole while nobody listens to them', () async {
    final container = ProviderContainer(
      overrides: [
        ...featureSheetsFromApp,
        enabledFeaturesSyncProvider.overrideWithValue(const <WorkspaceFeature>{}),
        stockConfigCommandsProvider.overrideWithValue(_LateStock()),
        workspaceUnitListProvider.overrideWith((ref, workspaceId) async {
          await Future<void>.delayed(_slow);
          return builtInUnits;
        }),
        unitConversionListProvider.overrideWith((ref, workspaceId) async => const <UnitConversion>[]),
      ],
    );
    addTearDown(container.dispose);

    final offer = await readLineUnitOffer(container, workspaceId: 'ws-1', itemId: 'mugs', use: LineUnitUse.sell);

    expect((offer.startUnit, offer.restricted), ('piece', true));
    expect(offer.units.map((u) => u.code), contains('piece'));
  });
}
