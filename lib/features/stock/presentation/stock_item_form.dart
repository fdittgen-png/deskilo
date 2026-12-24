// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one form for goods, for a new item and for a change: name, price with its VAT, rate, unit, barcode and home
// place; the description and the sale unit under "More". It asks nothing a service is asked (how long, where it is
// supplied). What a person may not change is shown and not editable, with who may; what could not be read says so,
// with "Try again". The saves are StockItemSave's.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
import '../domain/workspace_units.dart';
import 'measure_unit_text.dart';
import 'stock_config_text.dart';

/// One list the form chooses from: what was read, or why it could not be.
class StockFormRead<T> {
  StockFormRead(this._read);

  final Future<List<T>> Function() _read;

  /// Null until it was read.
  List<T>? value;
  Object? error;

  /// Reads the list, or reads it again; a failure is kept for the form to say.
  Future<void> read() => guardRead<void>(
    domain: 'stock',
    message: 'a list of the item form could not be read',
    read: () async {
      value = await _read();
      error = null;
    },
    fallback: (e) => error = e,
  );
}

/// What the form is opened with: the lists it chooses from, the business's words and what the person may change.
class StockItemFormSetup {
  const StockItemFormSetup({
    required this.vat,
    required this.places,
    required this.units,
    required this.separator,
    required this.currency,
    required this.unit,
    this.chargesVat = true,
    this.lastRate,
    this.groupSaleUnit,
    this.mayServices = true,
    this.mayStock = true,
  });

  /// The rates, the business's standard one first.
  final StockFormRead<StockVatChoice> vat;
  final StockFormRead<StockPlaceConfig> places;
  final List<WorkspaceUnit> units;

  /// What stands between the codes of a place's address.
  final String separator;
  final String currency;

  /// The unit a new item starts with.
  final String unit;
  final bool chargesVat;

  /// The rate of the item made last, which a new one starts with.
  final String? lastRate;

  /// The sale unit the item's group gives it.
  final String? groupSaleUnit;
  final bool mayServices;
  final bool mayStock;
}

/// The item a change starts from: its values as they are stored and its stock settings; [config] is null where the
/// person cannot read them.
typedef StockItemFormStart = ({StockItemValues values, StockItemConfig? config});

/// The form for goods.
abstract final class StockItemForm {
  /// Opens it for a new item, or for the item [start] is; true when something was saved, also when the form was
/// left after a refusal of the rest. [onServiceSettings] opens what else the item's service holds.
static Future<bool> show(
  BuildContext context,
  StockItemSave save,
  StockItemFormSetup setup, {
  StockItemFormStart? start,
  Future<void> Function()? onServiceSettings,
}) async {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final draft = _ItemFormDraft(save, setup, start, format);
  await showAppFormSheet(
    context,
    AppFormSheet(
      title: start == null ? l10n.stockItemNewTitle : l10n.stockItemEditDetails,
      submitLabel: l10n.stockEditSave,
      submitKey: const ValueKey('stock-new-item-save'),
      onDispose: draft.fields.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.submit(l10n),
      builder: (context, refresh) => draft.build(context, refresh, onServiceSettings),
    ),
  );
  if (draft.wantsServiceSettings) await onServiceSettings?.call();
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
  _ItemFormDraft(this.save, this.setup, this.start, this.format)
    : unit = start?.values.unit ?? (setup.units.any((u) => u.code == setup.unit) ? setup.unit : setup.units.first.code),
      home = start?.values.home,
      saleUnit = start?.values.saleUnit ?? '',
      _rate = start?.values.vatRateId,
      fields = FormControllers({
        _name: start?.values.name ?? '',
        _price: start == null ? '' : amountInputText(start.values.priceCents, currency: setup.currency, locale: format.locale),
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
  String unit;
  String? home;

  /// The sale unit chosen; empty while it follows its group's or the unit.
  String saleUnit;

  /// The rate chosen or stored; null while nothing was chosen, empty for the business's standard one.
  String? _rate;
  bool more = false;
  bool wantsServiceSettings = false;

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

  /// The price in minor units; an empty field is a price of nothing, null is no price.
  int? get price {
    final text = fields.text(_price).trim();
    return text.isEmpty ? 0 : format.parseMinor(text);
  }

  /// The mistakes the form can see, each under its field.
  FieldErrors validate(AppLocalizations l10n) => {
    if (fields.text(_name).trim().isEmpty) _name: l10n.stockItemNewNameRequired,
    if (price == null) _price: l10n.stockItemNewPriceInvalid,
  };

  /// What a save sends. A rate left alone is sent as it is stored, the standard one of the business unnamed.
  StockItemValues get values => StockItemValues(
    name: fields.text(_name).trim(),
    priceCents: price ?? 0,
    vatRateId: start != null ? _rate : (setup.chargesVat ? rate?.id : null),
    unit: unit,
    barcode: fields.text(_barcode).trim(),
    home: home,
    description: fields.text(_description).trim(),
    saleUnit: saleUnit,
  );

  /// Saves; null when all of it is stored, else what is not and why.
  Future<String?> submit(AppLocalizations l10n) async {
    // a new item is not made at a rate nobody could see
    if (start == null && setup.chargesVat && setup.vat.value == null) return l10n.stockReadFailed;
    return guardSave(
      domain: 'stock',
      message: 'an item was not saved',
      action: () => save.save(values),
      problem: (e) {
        if (save.saved.isEmpty) return stockProblemText(l10n, e);
        return l10n.stockItemFormPartly(_parts(l10n, save.saved), _parts(l10n, save.open(values)), stockProblemText(l10n, e, notDone: '')).trim();
      },
    );
  }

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
      ),
      const FormGap(),
      _priceAndRate(context, l10n, refresh),
      if (showStock) ...[
        const FormGap(),
        FieldPair(first: _unit(l10n, refresh), second: _barcodeField(l10n)),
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
    if (!setup.chargesVat || rate == null || gross == null || fields.text(_price).trim().isEmpty) return null;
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

  /// What the stock is counted in; fixed once the stock has moved.
  Widget _unit(AppLocalizations l10n, VoidCallback refresh) {
    final moved = start?.config?.hasMovements ?? false;
    return AppDropdownField<String>(
      key: const ValueKey('stock-new-item-unit'),
      label: l10n.stockItemNewUnit,
      value: unit,
      helper: moved ? l10n.stockEditInventoryUnitFixed : null,
      items: [for (final u in setup.units) (u.code, measureUnitName(l10n, u))],
      onChanged: moved || !setup.mayStock
          ? null
          : (v) {
              unit = v ?? unit;
              refresh();
            },
    );
  }

  Widget _barcodeField(AppLocalizations l10n) => AppTextField(
    key: const ValueKey('stock-new-item-barcode'),
    controller: fields[_barcode],
    fieldKey: _barcode,
    label: l10n.stockItemNewBarcode,
    enabled: setup.mayStock,
  );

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
          items: [for (final u in setup.units) (u.code, measureUnitName(l10n, u))],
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
            onPressed: () {
              wantsServiceSettings = true;
              Navigator.of(context).pop(false);
            },
            child: Text(l10n.stockItemFormServiceSettings),
          ),
        ),
    ];
  }
}
