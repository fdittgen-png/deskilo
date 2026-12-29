// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is typed of the stock settings of an item: how it is followed, its packs and its codes. Its own editor and the form
// for goods use the same rows, so that a pack or a code is asked for in one way.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/format/amount_input.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/group_unit_defaults.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_check.dart';
import '../domain/stock_config_commands.dart';
import 'stock_config_text.dart';
import 'stock_item_form_fields.dart';
import 'stock_item_units_section.dart';
import 'stock_unit_picker.dart';

/// The fields of the stock settings no group sets, by the name a refusal gives them.
abstract final class StockItemFieldName {
  static const stockable = 'stockable';
}

/// One pack of the item as it is typed.
class ItemPackRow {
  ItemPackRow(StockUnitDraft u, this.money)
    : unit = TextEditingController(text: u.unit),
      price = TextEditingController(text: u.priceCents == null ? '' : amountInputText(u.priceCents!, currency: money.currency, locale: money.locale)),
      num = TextEditingController(text: '${u.factorNum}'),
      den = TextEditingController(text: '${u.factorDen}'),
      defaultPurchase = u.defaultPurchase,
      defaultSale = u.defaultSale; // carried as read: the legacy flags are no longer edited (#4546)

  final ({String currency, String locale}) money;
  final TextEditingController unit;

  /// #4479 -- the price of one of this unit; empty: the item's price times the factor.
  final TextEditingController price;
  final TextEditingController num;
  final TextEditingController den;
  bool defaultPurchase;
  bool defaultSale;

  StockUnitDraft get draft => StockUnitDraft(
    unit: unit.text.trim(),
    factorNum: int.tryParse(num.text.trim()) ?? 0,
    factorDen: int.tryParse(den.text.trim()) ?? 0,
    defaultPurchase: defaultPurchase,
    defaultSale: defaultSale,
    priceCents: priceCents,
  );

  /// The price typed, in minor units; null when none is typed or it is no amount ([priceProblem] tells which).
  int? get priceCents => priceProblem ? null : readAmountInput(price.text, locale: money.locale, currency: money.currency, allowNegative: false).minor;

  bool get priceProblem => price.text.trim().isNotEmpty && readAmountInput(price.text, locale: money.locale, currency: money.currency, allowNegative: false).minor == null;

  void dispose() {
    price.dispose();
    unit.dispose();
    num.dispose();
    den.dispose();
  }
}

/// One code of the item as it is typed.
class ItemCodeRow {
  ItemCodeRow(StockCodeDraft c) : code = TextEditingController(text: c.code), kind = c.kind, unit = c.unit, variantId = c.variantId;

  final TextEditingController code;
  String kind;
  String? unit;

  /// The variant the code names; carried as it was read.
  final String? variantId;

  StockCodeDraft get draft => StockCodeDraft(code: code.text.trim(), kind: kind, unit: unit, variantId: variantId);

  void dispose() => code.dispose();
}

/// The stock settings of one item while they are typed: its own editor shows all of them, the form for goods those of a use.
class ItemSettingsDraft {
  ItemSettingsDraft(this.config, {required GroupUnitDefaults groupUnits, required this.workspaceId, required this.unitCodes, required this.lotsOn, bool keepInStock = false, this.own = const {}, required this.money})
    : tracking = config.tracking,
      shelfLife = TextEditingController(text: config.shelfLifeDays?.toString() ?? ''),
      stockable = keepInStock || config.stockable,
      purchasable = config.purchasable,
      sellable = config.sellable,
      unitsDraft = ItemUnitsDraft(config, groupUnits),
      units = [for (final u in config.units) ItemPackRow(u, money)],
      codes = [for (final c in config.codes) ItemCodeRow(c)];

  final StockItemConfig config;

  /// The unit the stock is counted in, by which a code without a pack is named.
  late String inventoryUnit = config.inventoryUnit;

  /// The business's currency and the member's number format: what a unit's price is read in.
  final ({String currency, String locale}) money;

  /// The business whose units an extra unit of the item is picked from (#4471).
  final String workspaceId;

  /// The codes of the units the business offers: an extra unit that is none of them cannot be saved.
  final Set<String> unitCodes;

  /// Whether lots and expiry are asked for in this business (stockLots).
  final bool lotsOn;

  /// The settings the item keeps its own value of, against its group.
  final Set<String> own;

  /// The line under the field of a parameter; by itself it only marks what the item keeps as its own.
  Widget? Function(BuildContext context, String parameter)? lineUnder;

  /// The mark at a value of the item's own, where nobody gave a line of another kind.
  Widget? _ownMark(AppLocalizations l10n, BuildContext context, String parameter) => own.contains(parameter)
      ? Text(l10n.itemGroupOwn, key: ValueKey('stock-item-own-$parameter'), style: Theme.of(context).textTheme.bodySmall)
      : null;
  String tracking;
  final TextEditingController shelfLife;

  /// One per editor: a retry of the same save answers once.
  final String requestId = newRequestId();
  bool stockable;
  bool purchasable;
  bool sellable;
  final List<ItemPackRow> units;
  final ItemUnitsDraft unitsDraft;
  final List<ItemCodeRow> codes;

  void dispose() {
    shelfLife.dispose();
    for (final u in units) {
      u.dispose();
    }
    for (final c in codes) {
      c.dispose();
    }
  }

  /// Puts the stored [units] and [codes] in the place of the rows.
  void takeRows(List<StockUnitDraft> units, List<StockCodeDraft> codes) {
    for (final u in this.units) {
      u.dispose();
    }
    for (final c in this.codes) {
      c.dispose();
    }
    this.units
      ..clear()
      ..addAll([for (final u in units) ItemPackRow(u, money)]);
    this.codes
      ..clear()
      ..addAll([for (final c in codes) ItemCodeRow(c)]);
  }

  StockItemConfig get current => StockItemConfig(
    itemId: config.itemId,
    revision: config.revision,
    stockable: stockable,
    purchasable: purchasable,
    sellable: sellable,
    inventoryUnit: config.inventoryUnit,
    tracking: tracking,
    shelfLifeDays: int.tryParse(shelfLife.text.trim()),
    units: [for (final u in units) u.draft],
    codes: [for (final c in codes) c.draft],
  );

  FieldErrors validate(AppLocalizations l10n) => {
    if (lotsOn && shelfLife.text.trim().isNotEmpty && (int.tryParse(shelfLife.text.trim()) ?? 0) <= 0)
      'shelf_life_days': stockRefusalText(l10n, StockRefusal.outOfRange),
    for (final e in checkStockItem(
      units: [for (final u in units) u.draft],
      codes: [for (final c in codes) c.draft],
    ).entries)
      e.key: stockRefusalText(l10n, e.value),
    // #4471 -- an extra unit is one of the business's units, never a name typed
    for (final (i, u) in units.indexed)
      if (u.unit.text.trim().isNotEmpty && !unitCodes.contains(u.unit.text.trim())) stockUnitField(i, 'unit'): l10n.masterDataUnlisted,
    for (final (i, u) in units.indexed)
      if (u.priceProblem) stockUnitField(i, 'price_cents'): stockRefusalText(l10n, StockRefusal.priceInvalid),
  };

  Future<String?> save(AppLocalizations l10n, StockConfigCommands commands, String workspaceId) async {
    var itemSaved = false;
    return guardSave(
      domain: 'stock',
      message: 'the stock settings of an item were not saved',
      requestId: requestId,
      action: () async {
        final saved = await commands.saveItem(workspaceId, current, requestId);
        itemSaved = true;
        final change = unitsDraft.change;
        if (!change.isEmpty) {
          await afterFirstWrite(
            () => commands.saveItemUnits(workspaceId, itemId: config.itemId, expectedRevision: saved.revision, requestId: '$requestId-units', change: change),
          );
        }
      },
      problem: (e) => stockProblemText(l10n, e, notDone: itemSaved ? l10n.stockEditUnitsNotSaved : null),
    );
  }

  List<Widget> fields(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      SwitchListTile(
        key: const ValueKey('stock-item-stockable'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.stockEditStockable),
        subtitle: Text(stockable ? l10n.itemKindProduct : l10n.itemKindService, key: const ValueKey('stock-item-kind')), // #4547
        value: stockable,
        onChanged: (v) {
          stockable = v;
          refresh();
        },
      ),
      SwitchListTile(
        key: const ValueKey('stock-item-purchasable'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.stockEditPurchasable),
        value: purchasable,
        onChanged: (v) {
          purchasable = v;
          refresh();
        },
      ),
      SwitchListTile(
        key: const ValueKey('stock-item-sellable'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.stockEditSellable),
        // putting an item on sale asks for its price, which stands in the form of the item, not here
        subtitle: config.sellable ? null : Text(l10n.stockItemSellInDetails),
        value: sellable,
        onChanged: !config.sellable
            ? null
            : (v) {
                sellable = v;
                refresh();
              },
      ),
      ...unitsDraft.fields(context, refresh, workspaceId),
      if (lotsOn) ...trackingFields(context, l10n, refresh),
      ...packFields(context, refresh),
    ];
  }

  /// The packs and the codes. Without [variantCodes] a code that names a variant is not among them.
  List<Widget> packFields(BuildContext context, VoidCallback refresh, {bool variantCodes = true}) {
    final l10n = context.l10n;
    final unitNames = _unitNames;
    return [
      const FormGap(),
      FormSection(
        title: l10n.stockEditUnitsTitle,
        children: [
          Text(l10n.stockEditUnitsHint, style: Theme.of(context).textTheme.bodySmall),
          const FormGap.small(),
          for (var i = 0; i < units.length; i++) ..._unitRow(context, l10n, i, refresh),
          TextButton.icon(
            key: const ValueKey('stock-item-add-unit'),
            icon: const Icon(Icons.add),
            label: Text(l10n.stockEditAddUnit),
            onPressed: () {
              units.add(ItemPackRow(const StockUnitDraft(unit: '', factorNum: 1, factorDen: 1), money));
              refresh();
            },
          ),
        ],
      ),
      const FormGap(),
      FormSection(
        title: l10n.stockEditCodesTitle,
        children: [
          for (var i = 0; i < codes.length; i++)
            if (variantCodes || codes[i].variantId == null) ..._codeRow(context, l10n, i, unitNames, refresh),
          TextButton.icon(
            key: const ValueKey('stock-item-add-code'),
            icon: const Icon(Icons.add),
            label: Text(l10n.stockEditAddCode),
            onPressed: () {
              codes.add(ItemCodeRow(const StockCodeDraft(code: '', kind: 'own')));
              refresh();
            },
          ),
        ],
      ),
    ];
  }

  /// The codes that name one size, each under the words [sizeOf] has for it.
  List<Widget> sizeCodeFields(BuildContext context, VoidCallback refresh, {required String? Function(String variantId) sizeOf}) {
    final unitNames = _unitNames;
    return [
      for (final (i, c) in codes.indexed)
        if (c.variantId case final id?) ...[
          if (sizeOf(id) case final size?) Text(size, style: Theme.of(context).textTheme.titleSmall),
          ..._codeRow(context, context.l10n, i, unitNames, refresh),
        ],
    ];
  }

  /// The units of the packs as they are typed, one of which a code may name.
  List<String> get _unitNames => [for (final u in units) u.unit.text.trim()].where((n) => n.isNotEmpty).toList();

  /// How the item is followed, and its shelf life where that is asked for.
  List<Widget> trackingFields(BuildContext context, AppLocalizations l10n, VoidCallback refresh) => [
    const FormGap(),
    SegmentedButton<String>(
      key: const ValueKey('stock-item-tracking'),
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: 'none', label: Text(l10n.stockEditTrackingNone)),
        ButtonSegment(value: 'lot', label: Text(l10n.stockEditTrackingLot)),
        ButtonSegment(value: 'expiry', label: Text(l10n.stockEditTrackingExpiry)),
      ],
      selected: {tracking},
      onSelectionChanged: config.hasMovements
          ? null
          : (s) {
              tracking = s.first;
              refresh();
            },
    ),
    const FormGap.small(),
    Text(
      stockTrackingFixedText(l10n, appFormatOf(context), config.movedSince),
      key: const ValueKey('stock-item-tracking-fixed'),
      style: Theme.of(context).textTheme.bodySmall,
    ),
    ...?_ownLine(l10n, context, 'tracking'),
    if (ItemTracking.of(tracking).asksExpiry) ...[
      const FormGap.small(),
      AppTextField(
        key: const ValueKey('stock-item-shelf-life'),
        controller: shelfLife,
        fieldKey: 'shelf_life_days',
        label: l10n.stockEditShelfLife,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      ),
      ...?_ownLine(l10n, context, 'shelf_life_days'),
    ],
  ];

  /// What stands under the field of [parameter]; null for nothing.
  List<Widget>? _ownLine(AppLocalizations l10n, BuildContext context, String parameter) {
    final given = lineUnder;
    final mark = given == null ? _ownMark(l10n, context, parameter) : given(context, parameter);
    return mark == null ? null : [mark];
  }

  List<Widget> _unitRow(BuildContext context, AppLocalizations l10n, int i, VoidCallback refresh) {
    final u = units[i];
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: StockUnitPicker(
              key: ValueKey('stock-unit-$i-name'),
              workspaceId: workspaceId,
              fieldKey: stockUnitField(i, 'unit'),
              value: u.unit.text.trim(),
              label: l10n.stockEditUnitName,
              onChanged: (code) {
                u.unit.text = code;
                refresh();
              },
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 2,
            child: AppTextField(
              controller: u.num,
              fieldKey: stockUnitField(i, 'factor_num'),
              label: l10n.stockEditFactorNum,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              key: ValueKey('stock-unit-$i-num'),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 2,
            child: AppTextField(
              controller: u.den,
              fieldKey: stockUnitField(i, 'factor_den'),
              label: l10n.stockEditFactorDen,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              key: ValueKey('stock-unit-$i-den'),
            ),
          ),
          IconButton(
            key: ValueKey('stock-unit-$i-remove'),
            tooltip: l10n.stockEditRemove,
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              units.removeAt(i).dispose();
              refresh();
            },
          ),
        ],
      ),
      AppAmountField(
        key: ValueKey('stock-unit-$i-price'),
        controller: u.price,
        fieldKey: stockUnitField(i, 'price_cents'),
        label: l10n.stockEditUnitPrice,
        helper: l10n.stockEditUnitPriceHelp,
        currency: money.currency,
        allowNegative: false,
      ),
    ];
  }

  List<Widget> _codeRow(
    BuildContext context,
    AppLocalizations l10n,
    int i,
    List<String> unitNames,
    VoidCallback refresh,
  ) {
    final c = codes[i];
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AppTextField(
              controller: c.code,
              fieldKey: stockCodeField(i, 'code'),
              label: l10n.stockEditCode,
              key: ValueKey('stock-code-$i-code'),
            ),
          ),
          IconButton(
            key: ValueKey('stock-code-$i-remove'),
            tooltip: l10n.stockEditRemove,
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              codes.removeAt(i).dispose();
              refresh();
            },
          ),
        ],
      ),
      SegmentedButton<String>(
        key: ValueKey('stock-code-$i-kind'),
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: 'gtin', label: Text(l10n.stockEditCodeGtin)),
          ButtonSegment(value: 'own', label: Text(l10n.stockEditCodeOwn)),
        ],
        selected: {c.kind},
        onSelectionChanged: (s) {
          c.kind = s.first;
          refresh();
        },
      ),
      const FormGap.small(),
      AppDropdownField<String?>(
        key: ValueKey('stock-code-$i-unit'),
        label: l10n.stockEditCodeUnit,
        value: unitNames.contains(c.unit) ? c.unit : null,
        items: [(null, inventoryUnit), for (final n in unitNames) (n, n)],
        onChanged: (v) => c.unit = v,
      ),
      const FormGap(),
    ];
  }
}
