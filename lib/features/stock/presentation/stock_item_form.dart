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

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_item_save.dart';
import '../domain/stock_config.dart';
import '../domain/stock_service_creator.dart';
import '../domain/stock_sites.dart';
import 'measure_unit_text.dart';
import 'stock_config_text.dart';
import 'stock_item_form_fields.dart';
import 'stock_item_form_setup.dart';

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
    final draft = _ItemFormDraft(save, setup, start, format, onOpenItem);
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: start == null ? l10n.stockItemNewTitle : l10n.stockItemEditDetails,
        submitLabel: l10n.stockEditSave,
        submitKey: const ValueKey('stock-new-item-save'),
        onDispose: draft.fields.dispose,
        validate: () => draft.validate(l10n),
        onSubmit: () => draft.submit(l10n),
        refusedFields: () => draft.refused,
        builder: (context, refresh) => draft.build(context, refresh, onServiceSettings),
      ),
    );
    return save.saved.isNotEmpty;
  }
}

// the fields of the form, as its controllers and its errors name them
const _name = 'name';
const _price = 'price';
const _barcode = 'barcode';
const _description = 'description';

/// What is typed and chosen in one open form.
class _ItemFormDraft {
  _ItemFormDraft(this.save, this.setup, this.start, this.format, this.onOpenItem)
    : unit = start?.values.unit ?? (setup.units.any((u) => u.code == setup.unit) ? setup.unit : setup.units.first.code),
      home = start?.values.home,
      saleUnit = start?.values.saleUnit ?? '',
      settings = start?.config,
      sold = start?.values.sellable ?? true,
      bought = start?.values.purchasable ?? true,
      _rate = start?.values.vatRateId,
      fields = FormControllers({
        _name: start?.values.name ?? '',
        // the 0 of an item that is not sold is no price somebody named: it is asked for when the item goes on sale
        _price: start == null || (!start.values.sellable && start.values.priceCents == 0) ? '' : amountInputText(start.values.priceCents, currency: setup.currency, locale: format.locale),
        _barcode: start?.values.barcode ?? '',
        _description: start?.values.description ?? '',
      }) {
    _presetHome();
  }

  /// A new item goes to the only place there is, unless a place was chosen.
  void _presetHome() {
    if (start == null && home == null && places.length == 1) home = places.single.id;
  }

  final StockItemSave save;
  final StockItemFormSetup setup;
  final StockItemFormStart? start;
  final AppFormat format;
  final FormControllers fields;

  /// Opens another item over the form; null where there is no way to it.
  final Future<void> Function(String itemId)? onOpenItem;

  /// "I sell this": without it no price is shown or asked for; an item that has one keeps it for when it is sold again.
  bool sold;

  /// "I buy this".
  bool bought;

  /// What the last refusal says under a field, when it names one.
  FieldErrors refused = const {};

  /// The item that has the typed barcode already, and that barcode; null while no save was refused for it.
  ({String code, StockCodeHolder item})? _taken;
  String unit;
  String? home;

  /// The sale unit chosen; empty while it follows its group's or the unit.
  String saleUnit;

  /// The stock settings of the item as last read; null for a new item, and where the person cannot read them.
  StockItemConfig? settings;

  /// The rate chosen or stored; null while nothing was chosen, empty for the business's standard one.
  String? _rate;
  bool more = false;

  List<StockVatChoice> get rates => setup.vat.value ?? const []; // empty-ok: the form says itself that the rates were not read

  /// The places goods can be at, and the one the item has.
  List<StockPlaceConfig> get places {
    final read = setup.places.value ?? const <StockPlaceConfig>[]; // empty-ok: the form says itself that the places were not read
    final real = stockRealPlaces(read);
    return [...real, for (final p in read) if (p.id == start?.values.home && !real.contains(p)) p];
  }

  /// The rate the item is taxed at as the form stands: the one chosen, else that of the item made last, else the
  /// standard one.
  StockVatChoice? get rate {
    StockVatChoice? of(String? id) => rates.where((v) => v.id == id).firstOrNull;
    final chosen = _rate;
    if (chosen != null && chosen.isNotEmpty) return of(chosen);
    return (chosen == null ? of(setup.lastRate) : null) ?? rates.firstOrNull;
  }

  /// Whether the price field is empty: a question, never a price of nothing.
  bool get _unpriced => fields.text(_price).trim().isEmpty;

  /// The price in minor units; null while nothing, or no amount, is typed.
  int? get price {
    final text = fields.text(_price);
    if (_unpriced) return null;
    // read in the currency the field was filled in, so that what is stored comes back as the same number
    return format.readAmount(text, currency: setup.currency, allowNegative: false).minor;
  }

  /// The mistakes the form can see, each under its field.
  FieldErrors validate(AppLocalizations l10n) => {
    if (fields.text(_name).trim().isEmpty) _name: l10n.stockItemNewNameRequired,
    if (sold && setup.mayServices && price == null) _price: _unpriced ? l10n.stockItemPriceAsk : l10n.stockItemNewPriceInvalid,
  };

  /// The price a save stores: the one typed while the item is sold. While it is not, and for whoever may not change
  /// prices, the one that is stored stays; a new item that is not sold has none, which is 0 here.
  int get _priceToSave => sold && setup.mayServices ? price ?? 0 : start?.values.priceCents ?? 0;

  /// What a save sends. A rate left alone is sent as it is stored, the standard one of the business unnamed.
  StockItemValues get values => StockItemValues(
    name: fields.text(_name).trim(),
    priceCents: _priceToSave,
    sellable: sold,
    purchasable: bought,
    vatRateId: start != null ? _rate : (setup.chargesVat ? rate?.id : null),
    unit: unit,
    barcode: fields.text(_barcode).trim(),
    home: home,
    description: fields.text(_description).trim(),
    saleUnit: saleUnit,
  );

  /// Saves; null when all of it is stored, else what is not and why.
  Future<String?> submit(AppLocalizations l10n) async {
    refused = const {};
    _taken = null;
    // a new item is not made at a rate nobody could see
    if (start == null && sold && setup.chargesVat && setup.vat.value == null) return l10n.stockReadFailed;
    return guardSave(
      domain: 'stock',
      message: 'an item was not saved',
      action: () => save.save(values),
      problem: (e) {
        final partly = save.saved.isNotEmpty;
        final moved = save.moved;
        final reason = moved != null
            ? _takeOver(l10n, moved)
            : e is StockServiceMoved
            ? l10n.refusalChangedMeanwhile
            : stockProblemText(l10n, e, notDone: partly ? '' : null);
        final field = _refusedField(e);
        final open = save.open(values);
        if (!partly || open.isEmpty) {
          // said under its field where the form shows it; after a part was saved the whole sentence stands above the buttons
          if (field != null) refused = {field: reason};
          return reason;
        }
        return l10n.stockItemFormPartly(_parts(l10n, save.saved), _parts(l10n, open), reason).trim();
      },
    );
  }

  /// The field the refusal [e] is about, where the form has one; remembers the item that holds the code.
  String? _refusedField(Object e) {
    if (e is! StockConfigRefused) return null;
    if (e.reason == StockRefusal.priceMissing) return _price;
    if (e.reason != StockRefusal.codeDuplicate) return null;
    if (e.holder case final item?) _taken = (code: fields.text(_barcode).trim(), item: item);
    return _barcode;
  }

  /// Somebody else changed the item's settings: a field nobody touched here takes what is stored now, one that was
  /// changed here stays, and the answer says what is stored now, so that nothing is written over unseen.
  String _takeOver(AppLocalizations l10n, StockItemMoved moved) {
    final (:before, :now) = moved.settings;
    if (unit == before.unit) unit = now.unit;
    if (saleUnit == before.saleUnit) saleUnit = now.saleUnit;
    if (fields.text(_barcode).trim() == before.barcode) fields[_barcode].text = now.barcode;
    if (sold == before.sellable) sold = now.sellable;
    if (bought == before.purchasable) bought = now.purchasable;
    settings = moved.config;
    String yesNo({required bool on}) => on ? l10n.itemGroupYes : l10n.itemGroupNo;
    String named(String code) => _unitChoices(l10n, code).firstWhere((u) => u.$1 == code).$2;
    return l10n.stockItemFormMoved(
      [
        l10n.labelWithValue(l10n.stockItemNewUnit, named(now.unit)),
        l10n.labelWithValue(l10n.stockItemNewBarcode, now.barcode.isEmpty ? '–' : now.barcode),
        l10n.labelWithValue(l10n.stockEditSaleUnit, named(now.saleUnit.isEmpty ? setup.groupSaleUnit ?? now.unit : now.saleUnit)),
        if (now.sellable != before.sellable) l10n.labelWithValue(l10n.stockEditSellable, yesNo(on: now.sellable)),
        if (now.purchasable != before.purchasable) l10n.labelWithValue(l10n.stockEditPurchasable, yesNo(on: now.purchasable)),
      ].join(', '),
    );
  }

  /// The units to choose from; [held] is one of them even when it came to the item after the form was opened.
  List<(String, String)> _unitChoices(AppLocalizations l10n, String held) => [
    for (final u in setup.units) (u.code, measureUnitName(l10n, u)),
    if (!setup.units.any((u) => u.code == held)) (held, held),
  ];

  /// The names of [parts], as one list.
  String _parts(AppLocalizations l10n, List<StockItemPart> parts) => [
    for (final p in parts)
      switch (p) {
        StockItemPart.item => l10n.stockItemPartItem,
        StockItemPart.service => l10n.stockItemPartService,
        StockItemPart.settings => l10n.stockItemPartSettings,
        StockItemPart.saleUnit => l10n.stockItemPartSaleUnit,
        StockItemPart.home => l10n.stockItemPartHome,
      },
  ].join(', ');

  /// The fields, side by side where there is room for two.
  List<Widget> build(BuildContext context, VoidCallback refresh, Future<void> Function()? onServiceSettings) {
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
      AppTextField(
        key: const ValueKey('stock-new-item-name'),
        controller: fields[_name],
        fieldKey: _name,
        label: l10n.stockItemNewName,
        autofocus: start == null,
        enabled: setup.mayServices,
        help: HelpDot(l10n.stockItemsTitle, anchor: MoneyHelpAnchor.moneyStockItemForm),
      ),
      if (showStock) ...[const FormGap.small(), _uses(refresh)],
      if (sold) ...[const FormGap(), _priceAndRate(context, l10n, refresh)],
      if (showStock) ...[
        const FormGap(),
        FieldPair(first: _unit(l10n, refresh), second: _barcodeField(refresh)),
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

  /// What the item is for. Putting one on sale asks for its price, so whoever may not name prices cannot do it.
  Widget _uses(VoidCallback refresh) => StockItemUses(
    sold: sold,
    bought: bought,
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
  );

  /// The price with what is left of it before VAT, and beside it the rate; the price alone where none is charged.
  Widget _priceAndRate(BuildContext context, AppLocalizations l10n, VoidCallback refresh) {
    final label = setup.chargesVat ? l10n.stockItemFormPriceVat : l10n.servicesPrice;
    final price = AppTextField(
      key: const ValueKey('stock-new-item-price'),
      controller: fields[_price],
      fieldKey: _price,
      label: label,
      suffixText: setup.currency,
      helper: _beforeVat(l10n),
      enabled: setup.mayServices,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      onChanged: (_) => refresh(),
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
                _rate = v;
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
      _presetHome();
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
      items: _unitChoices(l10n, unit),
      onChanged: moved != null || !setup.mayStock
          ? null
          : (v) {
              unit = v ?? unit;
              refresh();
            },
    );
  }

  /// The barcode, with the way to the item that has it while the refused code still stands there.
  Widget _barcodeField(VoidCallback refresh) {
    final taken = _taken;
    return StockItemBarcodeField(
      controller: fields[_barcode],
      fieldKey: _barcode,
      enabled: setup.mayStock,
      onChanged: refresh,
      holder: taken != null && taken.code == fields.text(_barcode).trim() ? taken.item : null,
      onOpenHolder: onOpenItem,
    );
  }

  /// The home place, or that the places could not be read; nothing in a business without places.
  List<Widget> _home(AppLocalizations l10n, VoidCallback refresh) {
    if (setup.places.error case final error?) return [const FormGap(), _unread('places', error, setup.places.read, refresh)];
    if (places.isEmpty) return const [];
    return [
      const FormGap(),
      AppDropdownField<String?>(
        key: const ValueKey('stock-new-item-home'),
        label: l10n.stockItemNewHome,
        value: home,
        items: [(null, l10n.stockItemNewNoHome), for (final p in places) (p.id, stockAddress(p, setup.separator))],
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
    final follows = setup.groupSaleUnit ?? unit;
    return [
      const FormGap.small(),
      AppTextField(
        key: const ValueKey('stock-item-form-description'),
        controller: fields[_description],
        label: l10n.servicesDescription,
        maxLines: 3,
        enabled: setup.mayServices,
      ),
      if (showStock) ...[
        const FormGap(),
        AppDropdownField<String>(
          key: const ValueKey('stock-item-form-sale-unit'),
          label: l10n.stockEditSaleUnit,
          value: saleUnit.isEmpty ? follows : saleUnit,
          items: _unitChoices(l10n, saleUnit.isEmpty ? follows : saleUnit),
          onChanged: !setup.mayStock
              ? null
              : (v) {
                  saleUnit = v == null || v == follows ? '' : v;
                  refresh();
                },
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
