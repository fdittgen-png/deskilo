// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4169 (B2) -- a supplier's article mapped to an item: the supplier, the
// article reference, the variant it is and the package unit it is bought in.
// An explicit save, never a guess from a name; the same article of one
// supplier is mapped once, and a unit the item does not list is refused with
// its field.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/currency_field.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_reads.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_drafts.dart';
import '../domain/stock_variants.dart';
import '../providers/stock_item_providers.dart' show ShownStockSuppliers;
import 'stock_config_text.dart';
import 'stock_quantity_field.dart';

/// The supplier articles of [itemId], each opening its editor; one is added
/// from the button.
///
/// [groups]: where the business has item groups, so an article without a unit of its own can show the one its item's group buys it in (#4479).
/// [shown]: what the list and the editor call the suppliers read, when that is not what the server calls them.
Future<void> showStockMappings(
  BuildContext context,
  StockConfigCommands commands, {
  required String workspaceId,
  required String itemId,
  required String itemName,
  ItemGroups? groups,
  ShownStockSuppliers? shown,
}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => _MappingsSheet(commands: commands, workspaceId: workspaceId, itemId: itemId, itemName: itemName, groups: groups, shown: shown),
);

class _Loaded {
  const _Loaded(this.item, this.mappings, this.suppliers, this.variants, this.inheritedUnit);

  final StockItemConfig item;
  final List<SupplierItemMapping> mappings;
  final List<StockSupplierRef> suppliers;
  final List<StockVariant> variants;

  /// #4479 -- the unit the item's group buys it in, as in force for the item: what an article without a unit of its own follows.
  final String? inheritedUnit;
}

class _MappingsSheet extends StatefulWidget {
  const _MappingsSheet({
    required this.commands,
    required this.workspaceId,
    required this.itemId,
    required this.itemName,
    required this.groups,
    required this.shown,
  });

  /// Names the suppliers as the page shows them; null: as they were sent.
  final ShownStockSuppliers? shown;
  final ItemGroups? groups;
  final StockConfigCommands commands;
  final String workspaceId;
  final String itemId;
  final String itemName;

  @override
  State<_MappingsSheet> createState() => _MappingsSheetState();
}

class _MappingsSheetState extends State<_MappingsSheet> {
  late Future<_Loaded> _loaded = _read();

  Future<_Loaded> _read() async {
    final read = await StockReads(widget.commands, groups: widget.groups).mappingsOf(widget.workspaceId, widget.itemId);
    final suppliers = await widget.shown?.call(read.suppliers) ?? read.suppliers;
    return _Loaded(read.item, read.mappings, suppliers, read.variants, read.inheritedUnit);
  }

  Future<void> _edit(_Loaded data, SupplierItemMapping? mapping) async {
    final saved = await _showMappingEditor(context, widget.commands, workspaceId: widget.workspaceId, data: data, mapping: mapping);
    if (saved && mounted) {
      setState(() {
        _loaded = _read();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: FutureBuilder<_Loaded>(
          future: _loaded,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              TraceLogger.instance.warn('stock', 'the supplier articles could not be read', error: snapshot.error, stackTrace: snapshot.stackTrace);
              return Text(l10n.stockReadFailed, key: const ValueKey('stock-mappings-failed'));
            }
            final data = snapshot.data;
            if (data == null) return const LoadingView();
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.stockMappingsTitle(widget.itemName), style: Theme.of(context).textTheme.titleMedium),
                if (data.mappings.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                    child: Text(l10n.stockMappingNone, key: const ValueKey('stock-mappings-none')),
                  ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final m in data.mappings)
                        ListTile(
                          key: ValueKey('stock-mapping-${m.id}'),
                          title: Text(m.articleRef),
                          subtitle: Text(
                            data.suppliers.where((s) => s.id == m.supplierId).map((s) => s.name).firstOrNull ?? '',
                          ),
                          onTap: () => _edit(data, m),
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('stock-mapping-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.stockMappingAdd),
                  onPressed: () => _edit(data, null),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Future<bool> _showMappingEditor(
  BuildContext context,
  StockConfigCommands commands, {
  required String workspaceId,
  required _Loaded data,
  required SupplierItemMapping? mapping,
}) {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final draft = _MappingDraft(data, mapping, format);
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.stockMappingsEdit,
      submitLabel: l10n.stockEditSave,
      submitKey: const ValueKey('stock-mapping-save'),
      onDispose: draft.dispose,
      validate: () => {
        if (draft.supplier == null) 'supplier_id': l10n.stockRequiredSupplier,
        if (draft.article.text.trim().isEmpty) 'article_ref': l10n.stockRequiredArticle,
        ...draft.termProblems(l10n),
      },
      onSubmit: () => draft.save(l10n, commands, workspaceId),
      builder: draft.build,
    ),
  );
}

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
      unit = mapping?.purchaseUnit;

  static String _priceText(MappingTerms? t, AppFormat format) {
    final cents = t?.netPriceCents;
    final code = t?.priceCurrency;
    if (cents == null || code == null || !Currencies.isKnown(code)) return '';
    return amountInputText(cents, currency: code, locale: format.locale);
  }

  static String _quantityText(double? q) => q == null ? '' : (q == q.roundToDouble() ? q.toInt().toString() : q.toString());

  final _Loaded data;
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

  /// One per editor: a retry of the same save answers once.
  final String requestId = newRequestId();

  void dispose() {
    for (final c in [article, description, currency, price, minimum, multiple, lead]) {
      c.dispose();
    }
  }

  String? get _currencyCode {
    final code = currency.text.trim().toUpperCase();
    return code.isEmpty ? null : code;
  }

  bool get _priceCurrencyKnown => _currencyCode != null && Currencies.isKnown(_currencyCode!);

  /// The terms as typed; null in a part that is empty or cannot be read (what cannot be read is a problem of its field).
  MappingTerms terms() => MappingTerms(
    description: description.text.trim().isEmpty ? null : description.text.trim(),
    netPriceCents: _priceCurrencyKnown ? format.readAmount(price.text, currency: _currencyCode!, allowNegative: false).minor : null,
    priceCurrency: _currencyCode,
    minOrderQuantity: _number(minimum.text),
    orderMultiple: _number(multiple.text),
    leadDays: int.tryParse(lead.text.trim()),
  );

  double? _number(String text) => text.trim().isEmpty ? null : format.parseNumber(text, grouping: false)?.toDouble();

  /// What a person typed that is not a number, each under its field.
  Map<String, String> termProblems(AppLocalizations l10n) => {
    if (price.text.trim().isNotEmpty && _priceCurrencyKnown && format.readAmount(price.text, currency: _currencyCode!, allowNegative: false).minor == null)
      'net_price_cents': l10n.amountFieldNotANumber,
    if (minimum.text.trim().isNotEmpty && _number(minimum.text) == null) 'min_order_quantity': l10n.stockReasonMalformed,
    if (multiple.text.trim().isNotEmpty && _number(multiple.text) == null) 'order_multiple': l10n.stockReasonMalformed,
    if (lead.text.trim().isNotEmpty && int.tryParse(lead.text.trim()) == null) 'lead_days': l10n.stockReasonMalformed,
  };

  Future<String?> save(AppLocalizations l10n, StockConfigCommands commands, String workspaceId) async {
    return guardSave(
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
            active: true,
            terms: terms(),
          ),
          requestId: requestId,
          mappingId: mapping?.id,
          expectedRevision: mapping?.revision,
        );
      },
      problem: (e) => stockProblemText(l10n, e),
    );
  }

  /// What an article without a unit of its own is bought in: its item's group's unit, else the item's own.
  String _followsText(AppLocalizations l10n) {
    final inherited = data.inheritedUnit;
    return inherited == null ? data.item.inventoryUnit : l10n.stockMappingUnitFromGroup(inherited);
  }

  /// The three states of the unit, in words: following the group, the article's own, and the way back.
  String? _unitHelp(AppLocalizations l10n) {
    if (data.inheritedUnit == null) return null;
    return unit == null ? l10n.stockMappingUnitFollowsHelp : l10n.stockMappingUnitOwnHelp;
  }

  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      AppDropdownField<String?>(
        key: const ValueKey('stock-mapping-supplier'),
        value: supplier,
        label: l10n.stockMappingSupplier,
        items: [for (final s in data.suppliers) (s.id, s.name)],
        onChanged: (v) {
          supplier = v;
          refresh();
        },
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
          for (final u in data.item.units) (u.unit, u.unit),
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
      CurrencyField(
        textKey: const ValueKey('stock-mapping-currency'),
        controller: currency,
        fieldKey: 'price_currency',
        label: l10n.stockMappingPriceCurrency,
        onChanged: (_) => refresh(),
      ),
      const FormGap(),
      if (_priceCurrencyKnown)
        AppAmountField(
          key: const ValueKey('stock-mapping-price'),
          controller: price,
          fieldKey: 'net_price_cents',
          label: l10n.stockMappingPrice,
          currency: _currencyCode!,
          allowNegative: false,
        ),
      if (_priceCurrencyKnown) const FormGap(),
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
