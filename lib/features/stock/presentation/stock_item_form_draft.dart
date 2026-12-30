// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one open form for goods holds: what is typed and chosen, the mistakes it can see, the values a save sends, and
// what a refused save says. The fields that show it are in stock_item_form.dart.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/failure/item_column.dart';
import '../../../core/failure/moved_value.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/refusal_text.dart' show refusalCodeOf;
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/form_submit_keys.dart';
import '../../../core/ui/moved_value_words.dart';
import '../../../core/ui/moved_values.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_item_save.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_service_creator.dart';
import '../domain/stock_sites.dart';
import 'measure_unit_text.dart';
import 'stock_config_text.dart';
import 'stock_item_form_at.dart';
import 'stock_item_form_setup.dart';
import 'stock_item_group_draft.dart';
import 'stock_item_price_draft.dart';
import 'stock_item_reorder_fields.dart';
import 'stock_item_uses_draft.dart';
import 'stock_item_uses_section.dart' show stockItemUseName;

/// The fields of the form, as its controllers and its errors name them.
abstract final class StockItemFormField {
  static const name = 'name';
  static const price = 'price';
  static const barcode = 'barcode';
  static const description = 'description';
}

/// What is typed and chosen in one open form.
class StockItemFormDraft {
  StockItemFormDraft(this.save, this.setup, this.start, this.format, this.onOpenItem)
    : unit = start?.values.unit ?? (setup.units.any((u) => u.code == setup.unit) ? setup.unit : setup.units.first.code),
      home = start?.values.home,
      saleUnit = start?.values.saleUnit ?? '',
      purchaseUnit = start?.values.purchaseUnit ?? '',
      settings = start?.config,
      sold = start?.values.sellable ?? true,
      bought = start?.values.purchasable ?? true,
      chosenRate = start?.values.vatRateId,
      fields = FormControllers({
        StockItemFormField.name: start?.values.name ?? '',
        // the 0 of an item that is not sold is no price somebody named: it is asked for when the item goes on sale
        StockItemFormField.price: start == null || (!start.values.sellable && start.values.priceCents == 0) ? '' : amountInputText(start.values.priceCents, currency: setup.currency, locale: format.locale),
        StockItemFormField.barcode: start?.values.barcode ?? '',
        StockItemFormField.description: start?.values.description ?? '',
      }) {
    presetHome();
    if (setup.uses case final given?) {
      uses = StockItemUsesDraft(given, save, format, (
        itemId: save.itemId ?? '', unit: unit, unitCodes: {for (final u in setup.units) u.code}, currency: setup.currency,
        config: start?.config, stored: start?.values.more,
      ));
      if (save.reorder != null) {
        final reorder = uses!.reorder = StockItemReorderDraft(
          save, () => setup.places.value ?? const [], format, // empty-ok: the form says itself that the places were not read
          unit: () => unit, group: uses!.group, unread: given.reorder?.error,
        );
        uses!.group?.saysReorder = () => uses!.isOn(StockItemUse.keep) && reorder.sites.isNotEmpty;
      }
      uses!.itemPrice = () => fields.text(StockItemFormField.price);
      final group = uses?.group;
      if (group != null) _followGroup(group);
      final pricing = this.pricing = StockItemPriceDraft(
        group,
        fields[StockItemFormField.price],
        (unit: () => unit, vatPercent: () => setup.chargesVat ? rate?.percent : 0, percentOf: (id) => rates.where((r) => r.id == id).firstOrNull?.percent),
        chargesVat: setup.chargesVat,
        currency: setup.currency,
        format: format,
        units: setup.units,
        config: start?.config,
        costs: given.costs,
        settings: given.settings,
      );
      group?.saysPrice = () => sold && pricing.proposal != null;
    }
  }

  /// Lets the group fill the unit, the rate and the units it is sold and bought in, and of a new item its home place.
  void _followGroup(StockItemGroupDraft group) {
    group
      ..follow(
        ItemGroupParam.inventoryUnit.wire,
        read: () => unit,
        put: (v) => uses!.settings.inventoryUnit = unit = '$v',
        fixed: () => settings?.movedSince != null,
      )
      ..follow(ItemGroupParam.saleVat.wire, read: () => chosenRate, put: (_) => chosenRate = start?.values.vatRateId == null ? null : '', live: true)
      ..follow(groupParamSaleUnit, read: () => saleUnit, put: (_) => saleUnit = '', live: true)
      ..follow(groupParamPurchaseUnit, read: () => purchaseUnit, put: (_) => purchaseUnit = '', live: true);
    // a proposal: it is copied into a new item and never followed by a stored one
    if (start != null) return;
    group.follow(
      ItemGroupParam.homeZone.wire,
      read: () => home,
      put: (v) {
        if (v == null || places.any((p) => p.id == v)) home = v as String?;
      },
    );
  }

  /// The unit it is sold in while it has none of its own.
  String get followedSaleUnit => switch (uses?.group) {
    final group? when group.setup.error == null => group.given(groupParamSaleUnit)?.value as String? ?? unit,
    _ => setup.groupSaleUnit ?? unit,
  };

  /// The unit it is bought in while it has none of its own.
  String get followedPurchaseUnit => switch (uses?.group) {
    final group? when group.setup.error == null => group.given(groupParamPurchaseUnit)?.value as String? ?? unit,
    _ => setup.groupPurchaseUnit ?? unit,
  };

  /// The rate the item's group gives it; null where it gives none.
  String? get _groupRate => uses?.group?.given(ItemGroupParam.saleVat.wire)?.value as String?;

  /// What is done with the item beside selling and buying it; null where that is not shown.
  StockItemUsesDraft? uses;

  /// What the item costs and the price its group proposes; null for a person who may not change the stock.
  StockItemPriceDraft? pricing;

  /// Whether the last save stored only some parts of a new item, which is not on sale since.
  bool unfinished = false;

  /// A new item goes to the only place there is, unless a place was chosen.
  void presetHome() {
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

  /// What somebody else changed of the item's name, price, rate and description, found when it was saved.
  late final movedValues = MovedValues(put: _put, again: _again);

  /// The form around the fields: where a decision about the last of these values saves it again.
  final scope = GlobalKey(debugLabel: 'the fields of the form for goods');

  /// Draws the fields again; set by the form that shows them.
  VoidCallback refresh = () {};

  /// The item that has the typed barcode already, and that barcode; null while no save was refused for it.
  ({String code, StockCodeHolder item})? taken;
  String unit;
  String? home;

  /// The sale unit chosen; empty while it follows its group's or the unit.
  String saleUnit;

  /// The purchase unit chosen; empty while it follows its group's or the unit.
  String purchaseUnit;

  /// The stock settings of the item as last read; null for a new item, and where the person cannot read them.
  StockItemConfig? settings;

  /// The rate chosen or stored; null while nothing was chosen, empty for the business's standard one.
  String? chosenRate;
  bool more = false;

  /// The place the form opens at; null for its start.
  StockItemOpening? opening;

  List<StockVatChoice> get rates => setup.vat.value ?? const []; // empty-ok: the form says itself that the rates were not read

  /// The places goods can be at, and the one the item has.
  List<StockPlaceConfig> get places {
    final read = setup.places.value ?? const <StockPlaceConfig>[]; // empty-ok: the form says itself that the places were not read
    final real = stockRealPlaces(read);
    return [...real, for (final p in read) if (p.id == start?.values.home && !real.contains(p)) p];
  }

  /// Whether the item follows a rate of its group that the business no longer uses. The server goes on counting that rate,
  /// so no other one is shown in its place.
  bool get groupRateGone => (chosenRate ?? '').isEmpty && _groupRate != null && setup.vat.value != null && !rates.any((v) => v.id == _groupRate);

  /// The rate the item is taxed at as the form stands; null while that of its group is gone. It is the one chosen, else its group's, else that of the item made last,
  /// else the standard one.
  StockVatChoice? get rate {
    StockVatChoice? of(String? id) => rates.where((v) => v.id == id).firstOrNull;
    final chosen = chosenRate;
    if (chosen != null && chosen.isNotEmpty) return of(chosen);
    if (groupRateGone) return null;
    return of(_groupRate) ?? (chosen == null ? of(setup.lastRate) : null) ?? rates.firstOrNull;
  }

  /// Whether the price field is empty: a question, never a price of nothing.
  bool get _unpriced => fields.text(StockItemFormField.price).trim().isEmpty;

  /// The price in minor units; null while nothing, or no amount, is typed.
  int? get price {
    final text = fields.text(StockItemFormField.price);
    if (_unpriced) return null;
    // read in the currency the field was filled in, so that what is stored comes back as the same number
    return format.readAmount(text, currency: setup.currency, allowNegative: false).minor;
  }

  /// The mistakes the form can see, each under its field.
  FieldErrors validate(AppLocalizations l10n) => {
    if (fields.text(StockItemFormField.name).trim().isEmpty) StockItemFormField.name: l10n.stockItemNewNameRequired,
    if (sold && setup.mayServices && price == null) StockItemFormField.price: _unpriced ? l10n.stockItemPriceAsk : l10n.stockItemNewPriceInvalid,
    ...?uses?.validate(l10n),
    if (uses case final uses? when uses.isOn(StockItemUse.keep)) ...?uses.reorder?.validate(l10n),
  };

  /// The price a save stores: the one typed while the item is sold. While it is not, and for whoever may not change
  /// prices, the one that is stored stays; a new item that is not sold has none, which is 0 here.
  int get _priceToSave => sold && setup.mayServices ? price ?? 0 : save.storedPrice;

  /// What a save sends. A rate left alone is sent as it is stored, the standard one of the business unnamed.
  StockItemValues get values => StockItemValues(
    name: fields.text(StockItemFormField.name).trim(),
    priceCents: _priceToSave,
    sellable: sold,
    purchasable: bought,
    // unnamed where the group gives it, so that the item follows the group
    vatRateId: start != null || (chosenRate == null && _groupRate != null) ? chosenRate : (setup.chargesVat ? rate?.id : null),
    unit: unit,
    barcode: fields.text(StockItemFormField.barcode).trim(),
    home: home,
    description: fields.text(StockItemFormField.description).trim(),
    saleUnit: saleUnit,
    purchaseUnit: purchaseUnit,
    more: uses?.more,
  );

  /// Saves; null when all of it is stored, else what is not and why.
  Future<String?> submit(AppLocalizations l10n) async {
    refused = const {};
    taken = null;
    unfinished = false;
    uses?.group?.moved = null;
    // a new item is not made at a rate nobody could see
    if (start == null && sold && setup.chargesVat && setup.vat.value == null) return l10n.stockReadFailed;
    _theirs = const [];
    return guardSave(domain: 'stock', message: 'an item was not saved', action: _send, problem: (e) => _problem(l10n, e));
  }

  /// What somebody else changed of the uses, as the last refused save found it.
  List<({StockItemUse use, String now})> _theirs = const [];

  /// Sends what the form holds. After a refusal the rows somebody else changed are taken over here, because new ones may
  /// have to be read before the refusal is said.
  Future<void> _send() async {
    // first, because the values read next take from what is stored what the person does not see or may not change
    save.tell(movedValues.handOver());
    final group = uses?.group;
    if (group != null && (group.groupId != group.storedGroup || group.inherited.isNotEmpty)) await group.verify();
    try {
      await save.save(values);
    } catch (e, st) {
      unfinished = start == null && save.itemId != null && save.waitsForSale(values);
      if (save.moved case final moved?) await _takeUses(moved);
      Error.throwWithStackTrace(e, st);
    }
  }

  /// Takes over what [moved] says of the uses, and remembers what of it is told.
  Future<void> _takeUses(StockItemMoved moved) async {
    final (before, now) = (moved.settings.before.more, moved.settings.now.more);
    if (before == null || now == null) return;
    _theirs = await uses?.takeOver(before, now, made: moved.made) ?? const [];
    if (moved.effective case final effective?) await uses?.group?.takeOver(effective, before: before.groupId);
  }

  /// What the refusal [e] of a save says; empty when it stands under the fields somebody else changed.
  String _problem(AppLocalizations l10n, Object e) {
    if (e case StockServiceMoved(values: final now) when now.isNotEmpty) {
      // a note stands under its field, so the field has to be there
      if (now.any((v) => v.column == ItemColumn.description)) more = true;
      movedValues.refused(now);
      return save.saved.isEmpty ? '' : l10n.stockItemFormPartly(_parts(l10n, save.saved), _parts(l10n, save.open(values)), l10n.movedValuesTitle);
    }
    final reason = _reason(l10n, e);
    final open = save.open(values);
    final field = _refusedField(e, open.firstOrNull);
    if (save.saved.isNotEmpty && open.isNotEmpty) return _partly(l10n, reason, open, field);
    // said under its field where the form shows it; after a part was saved the whole sentence stands above the buttons
    if (field != null) refused = {field: reason};
    return reason;
  }

  /// Whether the group was refused with [e] because it changes what the item is sold for, which this person may not see: only
  /// the server's own code for a missing right says so.
  bool _groupNeedsFinances(Object e) =>
      refusalCodeOf(e).code == DkCode.dkn01 && !(uses?.group?.setup.mayPrices ?? true) && save.itemId != null && save.open(values).firstOrNull == StockItemPart.group;

  /// Why a save was refused with [e], in one sentence.
  String _reason(AppLocalizations l10n, Object e) {
    if (uses?.group?.moved case final name?) return l10n.stockItemGroupMoved(name);
    if (_groupNeedsFinances(e)) return l10n.stockItemGroupFinances(l10n.permManageServices, l10n.permViewFinances);
    if (save.moved case final moved?) return _takeOver(l10n, moved, _theirs);
    // the two commands of the group name nothing else by its id: what they do not find is the item
    if (e is StockTagRefused && e.code == DkCode.dkg04 && const [StockItemPart.group, StockItemPart.groupValues].contains(save.open(values).firstOrNull)) return l10n.stockItemGone;
    if (e is StockServiceMoved) return l10n.refusalChangedMeanwhile;
    return stockProblemText(l10n, e, notDone: save.saved.isEmpty ? null : '');
  }

  /// The [reason] a save stopped half way, with what is saved, what is [open], and that a new item is not on sale yet. The
  /// form shows either a field's words or those above its buttons: at a use the whole sentence stands at its [field].
  String _partly(AppLocalizations l10n, String reason, List<StockItemPart> open, String? field) {
    final said = [
      l10n.stockItemFormPartly(_parts(l10n, save.saved), _parts(l10n, open), reason).trim(),
      if (unfinished) l10n.stockItemNotOnSaleYet,
    ].join(' ');
    if (field != null && field.startsWith(RegExp(r'use\.|group_id|units|codes|variants|parts'))) refused = {field: said};
    return said;
  }

  /// Puts what somebody else stored into its field.
  void _put(MovedValue value) {
    final now = value.now;
    switch (value.column) {
      case ItemColumn.name:
        fields[StockItemFormField.name].text = now as String? ?? '';
      case ItemColumn.price:
        fields[StockItemFormField.price].text = amountInputText(now as int? ?? 0, currency: setup.currency, locale: format.locale);
      case ItemColumn.description:
        fields[StockItemFormField.description].text = now as String? ?? '';
      case ItemColumn.vatRate:
        chosenRate = now as String? ?? '';
        // a rate that was not there when the form was opened is read, to be shown with its name
        if (rate == null) unawaited(_readRates());
    }
    refresh();
  }

  /// Reads the rates again and shows them while the form is still open.
  Future<void> _readRates() async {
    await setup.vat.read();
    if (scope.currentContext != null) refresh();
  }

  /// Saves the form again as its button does.
  void _again() {
    if (scope.currentContext case final form?) unawaited(FormSubmitKeys.submit(form));
  }

  /// The words of the note about [value].
  MovedValueWords movedWords(AppLocalizations l10n, MovedValue value) {
    String? rateName(Object? id) =>
        value.column == ItemColumn.vatRate ? rates.where((r) => r.id == id).firstOrNull?.label : null;
    // the 0 of an item that is not sold was never shown as a price
    final noPrice = value.column == ItemColumn.price && value.seen == 0 && !(start?.values.sellable ?? true);
    return itemMovedValueWords(
      l10n,
      format,
      value,
      currency: setup.currency,
      labels: (field: '', seen: noPrice ? l10n.movedValueNone : rateName(value.seen), now: value.label ?? rateName(value.now)),
    );
  }

  /// Lets go of the controllers and of the values.
  void dispose() {
    fields.dispose();
    uses?.dispose();
    pricing?.dispose();
    movedValues.dispose();
  }

  /// The field the refusal [e] is about, where the form has one; remembers the item that holds the code.
  String? _refusedField(Object e, StockItemPart? part) {
    if (uses?.group?.moved != null || _groupNeedsFinances(e)) return StockItemUsesDraft.groupField;
    if (e is! StockConfigRefused) return null;
    final barcode = fields.text(StockItemFormField.barcode).trim().isNotEmpty;
    if (part != null) {
      if (uses?.placeOf(part, e.at ?? e.field, barcode: barcode) case final place?) return place;
    }
    if (e.reason == StockRefusal.priceMissing) return StockItemFormField.price;
    if (e.reason != StockRefusal.codeDuplicate) return null;
    if (e.holder case final item?) taken = (code: fields.text(StockItemFormField.barcode).trim(), item: item);
    return StockItemFormField.barcode;
  }

  /// Somebody else changed the item's settings: a field nobody touched here takes what is stored now, one that was
  /// changed here stays, and the answer says what is stored now, so that nothing is written over unseen.
  String _takeOver(AppLocalizations l10n, StockItemMoved moved, List<({StockItemUse use, String now})> theirs) {
    final (:before, :now) = moved.settings;
    if (unit == before.unit) unit = now.unit;
    if (saleUnit == before.saleUnit) saleUnit = now.saleUnit;
    if (purchaseUnit == before.purchaseUnit) purchaseUnit = now.purchaseUnit;
    if (fields.text(StockItemFormField.barcode).trim() == before.barcode) fields[StockItemFormField.barcode].text = now.barcode;
    if (sold == before.sellable) sold = now.sellable;
    if (bought == before.purchasable) bought = now.purchasable;
    settings = moved.config;
    String yesNo({required bool on}) => on ? l10n.itemGroupYes : l10n.itemGroupNo;
    String named(String code) => unitChoices(l10n, code).firstWhere((u) => u.$1 == code).$2;
    return l10n.stockItemFormMoved(
      [
        l10n.labelWithValue(l10n.stockItemNewUnit, named(now.unit)),
        l10n.labelWithValue(l10n.stockItemNewBarcode, now.barcode.isEmpty ? '–' : now.barcode),
        l10n.labelWithValue(l10n.stockEditSaleUnit, named(now.saleUnit.isEmpty ? (uses?.group == null ? setup.groupSaleUnit : followedSaleUnit) ?? now.unit : now.saleUnit)),
        if (now.purchaseUnit != before.purchaseUnit)
          l10n.labelWithValue(l10n.stockEditPurchaseUnit, named(now.purchaseUnit.isEmpty ? (uses?.group == null ? setup.groupPurchaseUnit : followedPurchaseUnit) ?? now.unit : now.purchaseUnit)),
        if (now.sellable != before.sellable) l10n.labelWithValue(l10n.stockEditSellable, yesNo(on: now.sellable)),
        if (now.purchasable != before.purchasable) l10n.labelWithValue(l10n.stockEditPurchasable, yesNo(on: now.purchasable)),
        if (uses?.group case final group? when now.more?.groupId != before.more?.groupId)
          l10n.labelWithValue(l10n.taxRefGroup, now.more?.groupId == null ? l10n.itemGroupAssignNone : group.nameOf(now.more?.groupId) ?? '–'),
        for (final t in theirs) l10n.labelWithValue(stockItemUseName(l10n, t.use), t.now.isEmpty ? '–' : t.now),
      ].join(', '),
    );
  }

  /// The units to choose from; [held] is one of them even when it came to the item after the form was opened.
  List<(String, String)> unitChoices(AppLocalizations l10n, String held) => [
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
        StockItemPart.purchaseUnit => l10n.stockItemPartPurchaseUnit,
        StockItemPart.home => l10n.stockItemPartHome,
        StockItemPart.group || StockItemPart.groupValues => l10n.stockItemPartGroup,
        StockItemPart.variants => l10n.stockItemPartVariants,
        StockItemPart.components => l10n.stockItemPartComponents,
        StockItemPart.onSale => l10n.stockItemPartOnSale,
        StockItemPart.reorder => l10n.stockItemPartReorder,
      },
  ].join(', ');
}
