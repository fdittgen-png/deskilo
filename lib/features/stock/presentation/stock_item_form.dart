// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one form for goods, for a new item and for a change: name, whether it is sold and bought, for an item that is
// sold its price with its VAT and the rate, then unit, barcode and home place; the description and the sale unit
// under "More". It asks nothing a service is asked (how long, where it is supplied). What a person may not change is
// shown and not editable, with who may; what could not be read says so, with "Try again". The saves are
// StockItemSave's.
import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/failure/item_column.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../core/ui/moved_values.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_item_save.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import 'stock_item_example.dart';
import 'stock_item_form_at.dart';
import 'stock_item_form_draft.dart';
import 'stock_item_form_fields.dart';
import 'stock_item_form_setup.dart';
import 'stock_item_group_field.dart';
import 'stock_item_price_proposal.dart';
import 'stock_item_reorder_fields.dart';
import 'stock_item_uses_draft.dart' show StockItemUse;
import 'stock_item_uses_section.dart';

export 'stock_item_form_setup.dart';

/// The form for goods.
abstract final class StockItemForm {
  /// Opens it for a new item, or for the item [start] is; true when something was saved, also when the form was
/// left after a refusal of the rest. [onServiceSettings] opens what else its service holds, [onOpenItem] another item
/// (the one that has the barcode already), both over the form.
  static Future<bool> show(
    BuildContext context,
    StockItemSave save,
    StockItemFormSetup setup, {
    StockItemFormStart? start,
    Future<void> Function()? onServiceSettings,
    Future<void> Function(String itemId)? onOpenItem,
  }) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final draft = StockItemFormDraft(save, setup, start, format, onOpenItem)
      ..opening = StockItemOpening(setup.at)
      // the unit an item is sold in stands under "More"
      ..more = setup.at == StockItemFormPlace.sell;
    await draft.uses?.openStored();
    if (setup.at == StockItemFormPlace.startKeeping) draft.uses?.turn(StockItemUse.keep, on: true, refresh: () {});
    if (!context.mounted) {
      draft.dispose();
      return false;
    }
    await showTask<bool>(
      context,
      size: TaskSize.wide, // the uses and their fields stand side by side
      builder: (_) => AppFormSheet(
        title: start == null ? l10n.stockItemNewTitle : l10n.stockItemEditDetails,
        submitLabel: l10n.stockEditSave,
        submitKey: const ValueKey('stock-new-item-save'),
        onDispose: draft.dispose,
        validate: () => draft.validate(l10n),
        onSubmit: () => draft.submit(l10n),
        refusedFields: () => draft.refused,
        builder: (context, refresh) => draft.build(context, refresh, onServiceSettings),
      ),
    );
    if (draft.unfinished && context.mounted) AppSnack.info(context, l10n.stockItemKeptUnfinished(draft.fields.text(StockItemFormField.name).trim()));
    return save.saved.isNotEmpty;
  }
}

/// The fields that show what the form holds.
extension _ItemFormFields on StockItemFormDraft {
  /// The fields, with the notes about what somebody else changed meanwhile.
  List<Widget> build(BuildContext context, VoidCallback redraw, Future<void> Function()? onServiceSettings) {
    // whatever changed, the cost, the group, the rate or the unit, the proposed price follows it before it is drawn
    void refresh() {
      pricing?.sync();
      uses?.reorder?.sync();
      redraw();
    }

    this.refresh = refresh;
    if (uses case final uses?) {
      if (uses.group case final group?) {
        uses.lineUnder = (context, parameter) => stockItemSourceLine(context, group, parameter, refresh: setup.mayStock ? refresh : null);
      }
    }
    return [
      MovedValuesScope(
        key: scope,
        values: movedValues,
        words: (value) => movedWords(context.l10n, value),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: spacedFields(_fields(context, refresh, onServiceSettings)),
        ),
      ),
    ];
  }

  /// The fields, side by side where there is room for two.
  List<Widget> _fields(BuildContext context, VoidCallback refresh, Future<void> Function()? onServiceSettings) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    final showStock = start == null || start!.config != null;
    return [
      if (!setup.mayServices) ...[
        Text(l10n.stockItemFormServicesBy(l10n.permManageServices), key: const ValueKey('stock-item-form-services-by'), style: small),
        const FormGap(),
      ],
      if (!setup.mayStock) ...[
        Text(l10n.stockItemFormStockBy(l10n.permManageStock), key: const ValueKey('stock-item-form-stock-by'), style: small),
        const FormGap(),
      ],
      MovedValuePlace(
        columns: const {ItemColumn.name},
        child: AppTextField(
          key: const ValueKey('stock-new-item-name'),
          controller: fields[StockItemFormField.name],
          fieldKey: StockItemFormField.name,
          label: l10n.stockItemNewName,
          autofocus: start == null,
          enabled: setup.mayServices,
          help: HelpDot(l10n.stockItemsTitle, anchor: MoneyHelpAnchor.moneyStockItemForm),
        ),
      ),
      if (showStock && uses == null) ...[const FormGap.small(), _uses(context, refresh)],
      if (sold) ...[
        const FormGap(),
        // one place for both: beside each other they leave a sentence with two buttons no room on a phone
        StockItemFormAt(
          place: StockItemFormPlace.sell,
          opening: opening,
          child: MovedValuePlace(columns: const {ItemColumn.price, ItemColumn.vatRate}, child: _priceAndRate(context, l10n, refresh)),
        ),
        if (pricing case final pricing? when pricing.marginBps != null) StockItemPriceProposal(draft: pricing, chargesVat: setup.chargesVat, refresh: refresh),
        if (setup.chargesVat) ?_line(context, ItemGroupParam.saleVat.wire),
        if (setup.chargesVat && groupRateGone) Text(l10n.stockItemGroupRateGone, key: const ValueKey('stock-item-form-rate-gone'), style: small),
      ],
      if (showStock) ...[
        if (uses case final uses? when uses.group != null) ...[
          const FormGap(),
          StockItemFormAt(
            place: StockItemFormPlace.group,
            opening: opening,
            child: StockItemGroupField(uses: uses, enabled: setup.mayStock, refresh: refresh),
          ),
        ],
        const FormGap(),
        FieldPair(first: _unit(l10n, refresh), second: _barcodeField(refresh)),
        ?_line(context, ItemGroupParam.inventoryUnit.wire),
        if (uses case final uses?) ...[
          const FormGap(),
          StockItemUsesSection(uses: uses, trade: _uses(context, refresh), home: [..._home(l10n, refresh), if (uses.reorder case final reorder?) StockItemReorderFields(draft: reorder, separator: setup.separator, enabled: setup.mayStock, refresh: refresh)], enabled: setup.mayStock, refresh: refresh, opening: opening),
          if (setup.example case final ask?) StockItemExample(form: this, ask: ask),
        ] else
          ..._home(l10n, refresh),
      ],
      const FormGap.small(),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('stock-item-form-more'),
          icon: Icon(more ? Icons.expand_less : Icons.expand_more),
          label: Text(l10n.featureMore),
          onPressed: () {
            more = !more;
            refresh();
          },
        ),
      ),
      if (more) ..._more(context, l10n, refresh, showStock: showStock, onServiceSettings: onServiceSettings),
    ];
  }

  /// Where the value of [parameter] comes from; null where no group says anything of it.
  Widget? _line(BuildContext context, String parameter) => uses?.lineUnder?.call(context, parameter);

  /// What the item is for. Putting one on sale asks for its price, so whoever may not name prices cannot do it.
  Widget _uses(BuildContext context, VoidCallback refresh) => StockItemUses(
    sold: sold,
    bought: bought,
    opening: opening,
    onSold: !setup.mayStock || !(setup.mayServices || sold || (start?.values.sellable ?? true))
        ? null
        : (on) {
            sold = on;
            refresh();
          },
    onBought: !setup.mayStock
        ? null
        : (on) {
            bought = on;
            refresh();
          },
    boughtIn: _tradeUnit(
      context,
      refresh,
      parameter: groupParamPurchaseUnit,
      unit: (own: purchaseUnit, follows: followedPurchaseUnit),
      choose: (v) => purchaseUnit = v,
    ),
  );

  /// The unit the item is sold or bought in: its own [unit], or while that is empty the one it follows, with where it comes from.
  Widget _tradeUnit(
    BuildContext context,
    VoidCallback refresh, {
    required String parameter,
    required ({String own, String follows}) unit,
    required ValueChanged<String> choose,
  }) {
    final selling = parameter == groupParamSaleUnit;
    final held = unit.own.isEmpty ? unit.follows : unit.own;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppDropdownField<String>(
          key: ValueKey(selling ? 'stock-item-form-sale-unit' : 'stock-item-form-purchase-unit'),
          label: selling ? context.l10n.stockEditSaleUnit : context.l10n.stockEditPurchaseUnit,
          value: held,
          items: unitChoices(context.l10n, held),
          onChanged: !setup.mayStock
              ? null
              : (v) {
                  // what it follows anyway is no choice of its own
                  choose(v == null || v == unit.follows ? '' : v);
                  refresh();
                },
        ),
        ?_line(context, parameter),
      ],
    );
  }

  /// The price with what is left of it before VAT, and beside it the rate; the price alone where none is charged.
  Widget _priceAndRate(BuildContext context, AppLocalizations l10n, VoidCallback refresh) {
    final label = setup.chargesVat ? l10n.stockItemFormPriceVat : l10n.servicesPrice;
    final price = AppTextField(
      key: const ValueKey('stock-new-item-price'),
      controller: fields[StockItemFormField.price],
      fieldKey: StockItemFormField.price,
      label: label,
      suffixText: setup.currency,
      helper: _beforeVat(l10n),
      enabled: setup.mayServices,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      onChanged: (_) {
        pricing?.typed();
        refresh();
      },
    );
    if (!setup.chargesVat) return price;
    if (setup.vat.error case final error?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [price, const FormGap(), _unread('vat', error, setup.vat.read, refresh)],
      );
    }
    if (rates.isEmpty) return price;
    return FieldPair(
      labels: (label, l10n.vatServiceRate),
      first: price,
      second: AppDropdownField<String?>(
        key: const ValueKey('stock-new-item-vat'),
        label: l10n.vatServiceRate,
        value: rate?.id,
        items: [for (final v in rates) (v.id, v.label)],
        onChanged: !setup.mayServices
            ? null
            : (v) {
                chosenRate = v;
                refresh();
              },
      ),
    );
  }

  /// The line under the price: what it is before VAT, and the rate; nothing without a price or a rate.
  String? _beforeVat(AppLocalizations l10n) {
    final gross = price;
    final rate = this.rate;
    if (!setup.chargesVat || rate == null || gross == null) return null;
    final net = save.services.beforeVat(gross, rate.percent);
    return l10n.stockItemFormBeforeVat(format.moneyIn(setup.currency).formatMinor(net), format.ratePercent(rate.percent));
  }

  /// A list that could not be read, with "Try again".
  Widget _unread(String name, Object error, Future<void> Function() read, VoidCallback refresh) => ReadFailureBanner(
    key: ValueKey('stock-item-form-$name-failed'),
    error: error,
    onRetry: () async {
      await read();
      presetHome();
      refresh();
    },
  );

  /// What the stock is counted in; fixed once the stock has moved, and said so before and after.
  Widget _unit(AppLocalizations l10n, VoidCallback refresh) {
    final moved = settings?.movedSince;
    return AppDropdownField<String>(
      key: const ValueKey('stock-new-item-unit'),
      label: l10n.stockItemNewUnit,
      value: unit,
      helper: stockUnitFixedText(l10n, format, moved),
      items: unitChoices(l10n, unit),
      onChanged: moved != null || !setup.mayStock
          ? null
          : (v) {
              unit = v ?? unit;
              uses?.settings.inventoryUnit = unit;
              refresh();
            },
    );
  }

  /// The barcode, with the way to the item that has it while the refused code still stands there.
  Widget _barcodeField(VoidCallback refresh) {
    final taken = this.taken;
    return StockItemBarcodeField(
      controller: fields[StockItemFormField.barcode],
      fieldKey: StockItemFormField.barcode,
      enabled: setup.mayStock,
      onChanged: refresh,
      holder: taken != null && taken.code == fields.text(StockItemFormField.barcode).trim() ? taken.item : null,
      onOpenHolder: onOpenItem,
    );
  }

  /// The home place, or that the places could not be read; nothing in a business without places.
  List<Widget> _home(AppLocalizations l10n, VoidCallback refresh) {
    final offered = places;
    // one that is no longer read stays the item's until another is chosen
    final gone = home != null && !offered.any((p) => p.id == home);
    if (setup.places.error case final error?) return [const FormGap(), _unread('places', error, setup.places.read, refresh)];
    if (offered.isEmpty && !gone) return const [];
    return [
      const FormGap(),
      AppDropdownField<String?>(
        key: const ValueKey('stock-new-item-home'),
        label: l10n.stockItemNewHome,
        helper: l10n.stockRegistryHomeHelp,
        value: home,
        items: [(null, l10n.stockItemNewNoHome), for (final p in offered) (p.id, stockAddress(p, setup.separator)), if (gone) (home, l10n.masterDataUnlisted)],
        onChanged: !setup.mayStock
            ? null
            : (v) {
                home = v;
                refresh();
              },
      ),
    ];
  }

  /// Under "More": the description, the unit it is sold in, and the way to what else its service holds.
  List<Widget> _more(
    BuildContext context,
    AppLocalizations l10n,
    VoidCallback refresh, {
    required bool showStock,
    required Future<void> Function()? onServiceSettings,
  }) {
    return [
      const FormGap.small(),
      MovedValuePlace(
        columns: const {ItemColumn.description},
        child: AppTextField(
          key: const ValueKey('stock-item-form-description'),
          controller: fields[StockItemFormField.description],
          label: l10n.servicesDescription,
          maxLines: 3,
          enabled: setup.mayServices,
        ),
      ),
      if (showStock) ...[
        const FormGap(),
        _tradeUnit(
          context,
          refresh,
          parameter: groupParamSaleUnit,
          unit: (own: saleUnit, follows: followedSaleUnit),
          choose: (v) => saleUnit = v,
        ),
      ],
      if (onServiceSettings != null && setup.mayServices)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('stock-item-form-service-settings'),
            onPressed: () => unawaited(onServiceSettings()),
            child: Text(l10n.stockItemFormServiceSettings),
          ),
        ),
    ];
  }
}
