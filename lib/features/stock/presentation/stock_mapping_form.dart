// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of one supplier's article of an item: the supplier, the article reference, the variant it is, the unit it is
// bought in and the price of one of that unit. An explicit save, never a guess from a name; the same article of one
// supplier is mapped once, and a unit the item does not list is refused with its field.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/currency_field.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/kit_metrics.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/supplier_contact.dart' show SupplierTerms;
import '../../money/providers/credit_providers.dart' show businessChargesVatProvider;
import '../../money/providers/supplier_contact_providers.dart' show supplierTermsProvider;
import '../application/stock_reads.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_drafts.dart';
import '../domain/stock_variants.dart';
import '../providers/stock_providers.dart' show stockConfigCommandsProvider;
import 'stock_mapping_text.dart';
import 'stock_place_text.dart' show stockUnitWord;
import 'stock_quantity_field.dart';

/// Opens the form of [mapping], or of a new article of the item [data] was read for. It closes when the saved article is
/// in the list behind it.
Future<void> showStockMappingForm(
  BuildContext context, {
  required String workspaceId,
  required String itemName,
  required StockMappingsRead data,
  required SupplierItemMapping? mapping,
  required AppFormat format,
}) => showTask<bool>(
  context,
  size: TaskSize.standard,
  builder: (_) => _MappingForm(workspaceId: workspaceId, itemName: itemName, data: data, mapping: mapping, format: format),
);

/// The form while it is open: it follows the supplier that is chosen.
class _MappingForm extends ConsumerStatefulWidget {
  const _MappingForm({required this.workspaceId, required this.itemName, required this.data, required this.mapping, required this.format});

  final String workspaceId;
  final String itemName;
  final StockMappingsRead data;
  final SupplierItemMapping? mapping;
  final AppFormat format;

  @override
  ConsumerState<_MappingForm> createState() => _MappingFormState();
}

class _MappingFormState extends ConsumerState<_MappingForm> {
  late final _MappingDraft _draft = _MappingDraft(widget.data, widget.mapping, widget.format);
  late final StockConfigCommands _commands = ref.read(stockConfigCommandsProvider);
  late final SavedTables _saves = SavedTables(ref, const ['supplier_item_mappings']);

  @override
  void initState() {
    super.initState();
    if (_draft.supplier case final supplier?) unawaited(_readCurrency(supplier));
  }

  /// Takes the chosen [supplier], and the currency its orders are placed in.
  void _choose(String? supplier) {
    setState(() => _draft.supplier = supplier);
    if (supplier != null) unawaited(_readCurrency(supplier));
  }

  /// Proposes the currency the orders of [supplier] are placed in. One that cannot be read is not guessed: the business's
  /// own stands there, and can be changed.
  Future<void> _readCurrency(String supplier) async {
    final terms = await guardRead<SupplierTerms?>(
      domain: 'stock',
      message: 'the currency of the orders of a supplier could not be read',
      read: () => ref.read(supplierTermsProvider((workspaceId: widget.workspaceId, supplierId: supplier)).future),
      fallback: (_) => null,
    );
    if (!mounted || _draft.supplier != supplier) return;
    setState(() => _draft.proposeCurrency(terms?.orderCurrency));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final supplier = stockMappingSupplierName(widget.data, _draft.supplier);
    return AppFormSheet(
      title: supplier == null ? l10n.stockMappingNewFor(widget.itemName) : l10n.stockMappingAt(widget.itemName, supplier),
      submitLabel: l10n.stockEditSave,
      submitKey: const ValueKey('stock-mapping-save'),
      onDispose: _draft.dispose,
      validate: () => {
        if (_draft.supplier == null) 'supplier_id': l10n.stockRequiredSupplier,
        if (_draft.article.text.trim().isEmpty) 'article_ref': l10n.stockRequiredArticle,
        ..._draft.termProblems(l10n),
      },
      onSubmit: () => _draft.save(l10n, _commands, widget.workspaceId, _saves),
      builder: (context, refresh) => _draft.build(context, refresh: refresh, onSupplier: _choose, withVat: ref.watch(businessChargesVatProvider)),
    );
  }
}

/// What is typed for one article: its fields, the choices made, and the draft they come to.
class _MappingDraft {
  _MappingDraft(this.data, this.mapping, this.format)
    : article = TextEditingController(text: mapping?.articleRef ?? ''),
      description = TextEditingController(text: mapping?.terms.description ?? ''),
      currency = TextEditingController(text: mapping?.terms.priceCurrency ?? ''),
      price = TextEditingController(text: _priceText(mapping?.terms, format)),
      minimum = TextEditingController(text: _quantityText(mapping?.terms.minOrderQuantity)),
      multiple = TextEditingController(text: _quantityText(mapping?.terms.orderMultiple)),
      lead = TextEditingController(text: mapping?.terms.leadDays?.toString() ?? ''),
      supplier = mapping?.supplierId,
      variant = mapping?.variantId,
      unit = mapping?.purchaseUnit {
    final stored = currency.text;
    _priceCurrency = Currencies.isKnown(stored) ? stored : format.currencyCode;
    if (_priceCurrency != stored) currency.text = _priceCurrency;
    _currencyDecided = _priceCurrency == stored;
  }

  /// The price of the stored article as the field shows it.
  static String _priceText(MappingTerms? t, AppFormat format) {
    final cents = t?.netPriceCents;
    final code = t?.priceCurrency;
    if (cents == null || code == null || !Currencies.isKnown(code)) return '';
    return amountInputText(cents, currency: code, locale: format.locale);
  }

  /// A stored quantity as its field shows it, a whole one without decimals.
  static String _quantityText(double? q) => q == null ? '' : (q == q.roundToDouble() ? q.toInt().toString() : q.toString());

  final StockMappingsRead data;
  final SupplierItemMapping? mapping;
  final AppFormat format;
  final TextEditingController article;
  final TextEditingController description;
  final TextEditingController currency;
  final TextEditingController price;
  final TextEditingController minimum;
  final TextEditingController multiple;
  final TextEditingController lead;
  String? supplier;
  String? variant;
  String? unit;

  /// The currency the price field reads: the last known one that was chosen or proposed.
  late String _priceCurrency;

  /// Whether the article or the person said the currency; no proposal replaces it then.
  late bool _currencyDecided;

  /// Whether the choice of another currency is open.
  bool choosesCurrency = false;

  /// Takes [code], the currency the supplier's orders are placed in, or without a known one the business's own. An amount
  /// that is typed already keeps the currency it was typed in.
  void proposeCurrency(String? code) {
    if (_currencyDecided || price.text.trim().isNotEmpty) return;
    _priceCurrency = code != null && Currencies.isKnown(code) ? code : format.currencyCode;
    currency.text = _priceCurrency;
  }

  /// What was typed or picked in the currency field; the price follows as soon as it is a currency.
  void chooseCurrency() {
    _currencyDecided = true;
    if (_currencyKnown) _priceCurrency = _currencyCode!;
  }

  /// The unit the article is bought in, as chosen now.
  String get boughtIn => stockMappingBoughtIn(data, unit);

  /// One per editor: a retry of the same save answers once.
  final String requestId = newRequestId();

  /// Gives the fields back.
  void dispose() {
    for (final c in [article, description, currency, price, minimum, multiple, lead]) {
      c.dispose();
    }
  }

  /// The currency as it stands in its field; none while the field is empty.
  String? get _currencyCode {
    final code = currency.text.trim().toUpperCase();
    return code.isEmpty ? null : code;
  }

  /// Whether what stands in the currency field is a currency the app knows.
  bool get _currencyKnown => _currencyCode != null && Currencies.isKnown(_currencyCode!);

  /// The price as typed, read in its currency.
  AmountRead get _priceRead => format.readAmount(price.text, currency: _priceCurrency, allowNegative: false);

  /// The terms as typed; null in a part that is empty or cannot be read (what cannot be read is a problem of its field).
  /// A currency goes only with a price.
  MappingTerms terms() {
    final cents = _priceRead.minor;
    return MappingTerms(
      description: description.text.trim().isEmpty ? null : description.text.trim(),
      netPriceCents: cents,
      priceCurrency: cents == null ? null : _priceCurrency,
      minOrderQuantity: _number(minimum.text),
      orderMultiple: _number(multiple.text),
      leadDays: int.tryParse(lead.text.trim()),
    );
  }

  /// The number in [text]; none where it is empty or no number.
  double? _number(String text) => text.trim().isEmpty ? null : format.parseNumber(text, grouping: false)?.toDouble();

  /// What a person typed that cannot be read, each under its field.
  Map<String, String> termProblems(AppLocalizations l10n) => {
    if (_priceRead.problem case final problem? when price.text.trim().isNotEmpty)
      'net_price_cents': amountInputProblemText(l10n, problem, currency: _priceCurrency),
    if (price.text.trim().isNotEmpty && !_currencyKnown) 'price_currency': l10n.stockReasonCurrencyUnknown,
    if (minimum.text.trim().isNotEmpty && _number(minimum.text) == null) 'min_order_quantity': l10n.stockReasonMalformed,
    if (multiple.text.trim().isNotEmpty && _number(multiple.text) == null) 'order_multiple': l10n.stockReasonMalformed,
    if (lead.text.trim().isNotEmpty && int.tryParse(lead.text.trim()) == null) 'lead_days': l10n.stockReasonMalformed,
  };

  /// Saves the article and reads again what [saves] names; null once it is done, else the sentence for the form. Whether
  /// the article is used is said of a new one only: one that was stopped stays stopped when its form is saved.
  Future<String?> save(AppLocalizations l10n, StockConfigCommands commands, String workspaceId, SavedTables saves) async {
    final problem = await guardSave(
      saves: saves,
      domain: 'stock',
      message: 'a supplier article was not saved',
      requestId: requestId,
      action: () async {
        await commands.saveMapping(
          workspaceId,
          mapping: SupplierMappingDraft(
            supplierId: supplier,
            itemId: data.item.itemId,
            variantId: variant,
            articleRef: article.text.trim(),
            purchaseUnit: unit,
            active: mapping == null ? true : null,
            terms: terms(),
          ),
          requestId: requestId,
          mappingId: mapping?.id,
          expectedRevision: mapping?.revision,
        );
      },
      problem: (e) => stockMappingProblemText(l10n, e),
    );
    // not saved, or not known: the list behind the form shows what the server holds
    if (problem != null) unawaited(saves.refresh());
    return problem;
  }

  /// What an article without a unit of its own is bought in: its item's group's unit, else the item's own.
  String _followsText(AppLocalizations l10n) {
    final inherited = data.inheritedUnit;
    return inherited == null
        ? stockUnitWord(l10n, data.item.inventoryUnit)
        : l10n.stockMappingUnitFromGroup(stockUnitWord(l10n, inherited));
  }

  /// The three states of the unit, in words: following the group, the article's own, and the way back.
  String? _unitHelp(AppLocalizations l10n) {
    if (data.inheritedUnit == null) return null;
    return unit == null ? l10n.stockMappingUnitFollowsHelp : l10n.stockMappingUnitOwnHelp;
  }

  /// The fields. [refresh] draws them again after a choice; [onSupplier] hears which supplier was chosen. The price is before VAT
  /// in a business that charges it ([withVat]), else what is paid.
  List<Widget> build(BuildContext context, {required VoidCallback refresh, required ValueChanged<String?> onSupplier, required bool withVat}) {
    final l10n = context.l10n;
    return [
      AppDropdownField<String?>(
        key: const ValueKey('stock-mapping-supplier'),
        value: data.suppliers.any((s) => s.id == supplier) ? supplier : null,
        label: l10n.stockMappingSupplier,
        items: [for (final s in data.suppliers) (s.id, s.name)],
        onChanged: onSupplier,
      ),
      const FormGap(),
      AppTextField(
        key: const ValueKey('stock-mapping-article'),
        controller: article,
        fieldKey: 'article_ref',
        label: l10n.stockMappingArticle,
      ),
      const FormGap(),
      AppDropdownField<String?>(
        key: const ValueKey('stock-mapping-variant'),
        value: data.variants.any((v) => v.id == variant) ? variant : null,
        label: l10n.stockMappingVariant,
        items: [
          (null, l10n.stockMappingNoVariant),
          for (final v in data.variants.where((v) => v.active)) (v.id, v.label),
        ],
        onChanged: (v) {
          variant = v;
          refresh();
        },
      ),
      const FormGap(),
      AppDropdownField<String?>(
        key: const ValueKey('stock-mapping-unit'),
        value: data.item.units.any((u) => u.unit == unit) ? unit : null,
        label: l10n.stockMappingUnit,
        helper: _unitHelp(l10n),
        items: [
          (null, _followsText(l10n)),
          for (final u in data.item.units) (u.unit, stockUnitWord(l10n, u.unit)),
        ],
        onChanged: (v) {
          unit = v;
          refresh();
        },
      ),
      const FormGap(),
      AppTextField(
        key: const ValueKey('stock-mapping-description'),
        controller: description,
        fieldKey: 'purchase_description',
        label: l10n.stockMappingDescription,
      ),
      const FormGap(),
      AppAmountField(
        key: const ValueKey('stock-mapping-price'),
        controller: price,
        fieldKey: 'net_price_cents',
        label: withVat ? l10n.stockMappingPrice(stockUnitWord(l10n, boughtIn)) : l10n.stockMappingPriceWithTax(stockUnitWord(l10n, boughtIn)),
        currency: _priceCurrency,
        allowNegative: false,
      ),
      if (choosesCurrency) ...[
        const FormGap(),
        CurrencyField(
          textKey: const ValueKey('stock-mapping-currency'),
          controller: currency,
          fieldKey: 'price_currency',
          label: l10n.stockMappingPriceCurrency,
          onChanged: (_) {
            chooseCurrency();
            refresh();
          },
        ),
      ] else
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('stock-mapping-other-currency'),
            style: TextButton.styleFrom(minimumSize: const Size(KitMetrics.minTarget, KitMetrics.minTarget)),
            onPressed: () {
              choosesCurrency = true;
              refresh();
            },
            child: Text(l10n.stockMappingOtherCurrency),
          ),
        ),
      const FormGap(),
      StockQuantityField(
        key: const ValueKey('stock-mapping-minimum'),
        controller: minimum,
        fieldKey: 'min_order_quantity',
        label: l10n.stockMappingMinimum,
      ),
      const FormGap(),
      StockQuantityField(
        key: const ValueKey('stock-mapping-multiple'),
        controller: multiple,
        fieldKey: 'order_multiple',
        label: l10n.stockMappingMultiple,
      ),
      const FormGap(),
      AppTextField(
        key: const ValueKey('stock-mapping-lead-days'),
        controller: lead,
        fieldKey: 'lead_days',
        label: l10n.stockMappingLeadDays,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      ),
    ];
  }
}
