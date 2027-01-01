// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of settings of an item group says the name of each setting and its value. It never repeats the sentence that
// explains how a field is filled in, a unit is said by its word and not by its code, an amount is money, a rounding is a number
// as the language writes it, and a factor is one number, told once. Checked in the five languages, on the list of groups at
// a phone and at a desk width.
import 'package:deskilo/core/demo/data/demo_item_groups.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/features/money/domain/line_unit_codes.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/presentation/item_groups_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// What the group in the test proposes: twelve units in a piece bought, a third of one in a box received, half of one in a kilo sold.
const _parameters = <String, Object?>{
  groupParamPurchaseUnit: lineUnitPiece,
  groupParamPurchaseFactorNum: 12,
  groupParamPurchaseFactorDen: 1,
  groupParamReceiveUnit: 'box',
  groupParamReceiveFactorNum: 1,
  groupParamReceiveFactorDen: 3,
  groupParamSaleUnit: 'kg',
  groupParamSaleFactorNum: 1,
  groupParamSaleFactorDen: 2,
  'price_rounding': '0.10',
};

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('a group with factors at ${size.width.toInt()} px in $locale: the name of the setting, then its value', (tester) async {
        final l10n = lookupAppLocalizations(locale);
        final config = DemoStockConfigCommands('ws-1');
        final groups = DemoItemGroups('ws-1', config, () => DateTime(2026, 11, 22));
        await groups.save('ws-1', requestId: 'seed', groupId: 'boxes', expectedRevision: 0, body: const ItemGroupDraft(name: 'Boxes', parentId: null, parameters: _parameters));
        await pumpApp(
          tester,
          const ItemGroupsScreen(),
          size: size,
          locale: locale,
          overrides: [
            ...standardTestOverrides(pinFormats: false),
            ...formatPinOverrides(locale: locale.languageCode),
            itemGroupsProvider.overrideWithValue(groups),
            stockConfigCommandsProvider.overrideWithValue(config),
            myPermissionsProvider.overrideWithValue({WorkspacePermission.viewStock}),
            enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement, WorkspaceFeature.stockItemGroups}),
          ],
        );
        await tester.pumpAndSettle();

        final card = find.byKey(const ValueKey('item-group-boxes'));
        await tester.scrollUntilVisible(size.width < 600 ? card : find.text('Boxes'), 200, scrollable: find.byType(Scrollable).last);
        final lines = [for (final t in tester.widgetList<Text>(find.byType(Text))) t.data ?? ''];
        final line = lines.singleWhere((t) => t.contains(l10n.itemGroupPurchaseUnit));
        for (final sentence in [l10n.itemGroupPurchaseFactor, l10n.itemGroupReceiveFactor, l10n.itemGroupSaleFactor]) {
          expect(line, isNot(contains(sentence)), reason: 'the sentence that explains a field is not the name of its value');
        }
        for (final said in [
          l10n.labelWithValue(l10n.itemGroupPurchaseUnit, l10n.standaloneUnitPiece),
          l10n.labelWithValue(l10n.itemGroupPurchaseFactorName, '12'),
          l10n.labelWithValue(l10n.itemGroupReceiveFactorName, '1/3'),
          l10n.labelWithValue(l10n.itemGroupSaleFactorName, '1/2'),
          l10n.labelWithValue(l10n.itemGroupRounding, locale.languageCode == 'en' ? '0.10' : '0,10'),
        ]) {
          expect(said.allMatches(line), hasLength(1), reason: said);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
