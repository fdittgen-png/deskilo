// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4546 -- the units an item is sold and bought in, and the one it is counted in: three pickers in place of the default switches of its
// package units. A picker left empty follows the item's group, live ("Group: <unit>"); one set is the item's own, with a button back to the
// group's. The inventory unit is shown fixed, with its reason, once the stock has moved.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/group_unit_defaults.dart';
import '../domain/stock_config.dart';
import 'stock_item_form_fields.dart';
import 'stock_unit_picker.dart';

/// What the editor holds of the sale and purchase unit while it is open; [change] says what a save has to write.
class ItemUnitsDraft {
  ItemUnitsDraft(this.config, this.group)
    : sale = config.ownSale?.unit ?? '',
      purchase = config.ownPurchase?.unit ?? '';

  final StockItemConfig config;

  /// What the item's group gives: the words of an empty picker.
  final GroupUnitDefaults group;
  String sale;
  String purchase;

  /// What a save has to write: the units changed since the editor opened; one emptied goes back to the group's.
  ItemUnitsChange get change => ItemUnitsChange(
    sale: sale == (config.ownSale?.unit ?? '') ? const UnitChange.keep() : UnitChange.to(sale.isEmpty ? null : OwnUnit(unit: sale)),
    purchase: purchase == (config.ownPurchase?.unit ?? '') ? const UnitChange.keep() : UnitChange.to(purchase.isEmpty ? null : OwnUnit(unit: purchase)),
  );

  List<Widget> fields(BuildContext context, VoidCallback refresh, String workspaceId) {
    final l10n = context.l10n;
    Widget picker(String id, String label, String value, String? groupUnit, ValueChanged<String> set) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StockUnitPicker(
          key: ValueKey('stock-item-$id-unit'),
          workspaceId: workspaceId,
          value: value,
          label: label,
          none: groupUnit == null ? l10n.stockEditUnitNone : l10n.stockEditUnitGroup(groupUnit),
          onChanged: (code) {
            set(code);
            refresh();
          },
        ),
        if (value.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: ValueKey('stock-item-$id-unit-group'),
              onPressed: () {
                set('');
                refresh();
              },
              child: Text(l10n.stockEditUseGroupUnit),
            ),
          ),
        const FormGap.small(),
      ],
    );
    return [
      picker('sale', l10n.stockEditSaleUnit, sale, group.saleUnit, (v) => sale = v),
      picker('purchase', l10n.stockEditPurchaseUnit, purchase, group.purchaseUnit, (v) => purchase = v),
      ListTile(
        key: const ValueKey('stock-item-inventory-unit'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.stockEditInventoryUnit),
        subtitle: Text(stockUnitFixedText(l10n, appFormatOf(context), config.movedSince), style: Theme.of(context).textTheme.bodySmall),
        trailing: Text(config.inventoryUnit),
      ),
    ];
  }
}
