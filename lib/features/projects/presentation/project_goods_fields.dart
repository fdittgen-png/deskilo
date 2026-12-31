// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a sale on a project is of: an item from the business's stock with its variant, how much of it and in which unit.
// The choices are those of an invoice's line. A picked item fills the name, the unit and the price before VAT; what the
// person typed stays.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/read_failure.dart' show refusesTheReader;
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../money/domain/invoice_goods.dart';
import '../../money/domain/item_offer.dart';
import '../../money/domain/line_price.dart' show LinePriceQuestion;
import '../../money/domain/line_variant.dart';
import '../../money/presentation/standalone/line_unit_text.dart' show freeLineUnitName;
import '../../money/presentation/widgets/line_unit_picker.dart';
import '../../money/providers/credit_providers.dart' show businessChargesVatProvider;
import '../../money/providers/item_rates_provider.dart';
import '../../money/providers/item_variants_provider.dart';
import '../../money/providers/line_price_provider.dart';
import '../../money/providers/line_unit_offer.dart';
import '../../money/providers/money_providers.dart' show vatRatesProvider;
import '../../money/providers/standalone_invoice_providers.dart' show invoiceGoodsItemsProvider;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project_amount.dart';
import 'project_editor_state.dart';
import 'project_entry_line.dart' show projectQuantityText;
import 'project_form_fields.dart';
import 'project_price_vat.dart';
import 'project_words.dart';

/// The fields of what a sale is of; [onChanged] redraws the form.
class ProjectGoodsFields extends ConsumerStatefulWidget {
  const ProjectGoodsFields({super.key, required this.editor, required this.onChanged});

  final ProjectEditorState editor;
  final VoidCallback onChanged;

  @override
  ConsumerState<ProjectGoodsFields> createState() => _ProjectGoodsFieldsState();
}

/// Draws the fields, and asks for the configured price whenever something it depends on is another one.
class _ProjectGoodsFieldsState extends ConsumerState<ProjectGoodsFields> {
  ProjectEditorState get editor => widget.editor;
  VoidCallback get onChanged => widget.onChanged;
  String get _workspace => editor.request.workspaceId;

  /// The day the form was drawn with last: a price is configured for a day.
  late DateTime _day = editor.day;

  /// Asks for the price again when the sale is on another day.
  @override
  void didUpdateWidget(ProjectGoodsFields before) {
    super.didUpdateWidget(before);
    if (editor.day == _day) return;
    _day = editor.day;
    unawaited(_askPrice(ref));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final goods = editor.goods;
    final keepsStock = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement);
    final item = goods.item;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (keepsStock) _items(context, ref, ref.watch(invoiceGoodsItemsProvider(_workspace))),
        if (item != null)
          _variants(context, ref, ref.watch(itemVariantsProvider((workspaceId: _workspace, itemId: item)))),
        FieldPair(
          first: projectNumberField(
            editor,
            ProjectField.quantity,
            l10n.standaloneInvoiceLineQuantity,
            // recorder-key-exempt: projectNumberField keys the field by its name
            onChanged: onChanged,
          ),
          second: LineUnitPicker(
            key: const ValueKey('project-field-sale-unit'),
            workspaceId: _workspace,
            itemId: item,
            label: l10n.standaloneInvoiceLineUnit,
            value: goods.unit ?? '',
            errorText: FormErrorsScope.maybeOf(context)?.errors[ProjectField.saleUnit],
            required: item != null,
            builtIn: item == null ? freeLineUnits(business: const []) : const [],
            wordOf: item == null ? (u) => freeLineUnitName(l10n, u) : null,
            onChanged: (code) {
              goods.unit = code.isEmpty ? null : code;
              if (goods.unit != null) editor.startQuantity();
              FormErrorsScope.maybeOf(context)?.onEdit(ProjectField.saleUnit);
              onChanged();
              unawaited(_askPrice(ref));
            },
          ),
        ),
      ],
    );
  }

  /// The items of the stock that are sold, as [read]: nothing where the person may not read them or there is none. One
  /// the sale has already stays, and says that it is no longer sold.
  Widget _items(BuildContext context, WidgetRef ref, AsyncValue<List<InvoiceGoodsItem>> read) => switch (read) {
    AsyncValue(:final value?) when ItemOffer.toSell(value).isNotEmpty || ItemOffer.leftSale(value, editor.goods.item) => AppDropdownField<String?>(
      key: const ValueKey('project-field-item'),
      fieldKey: ProjectField.item,
      label: context.l10n.standaloneInvoiceLineGoods,
      value: editor.goods.item,
      helper: ItemOffer.leftSale(value, editor.goods.item) ? context.l10n.lineItemNotSold : null,
      items: [
        (null, context.l10n.standaloneInvoiceLineNoGoods),
        if (ItemOffer.leftSale(value, editor.goods.item))
          (editor.goods.item, value.where((i) => i.id == editor.goods.item).firstOrNull?.name ?? context.l10n.lineItemNotSold),
        for (final item in ItemOffer.toSell(value)) (item.id, item.name),
      ],
      onChanged: (id) {
        final picked = value.where((item) => item.id == id).firstOrNull;
        editor.sell(id: picked?.id, name: picked?.name, unit: picked?.unit);
        onChanged();
        if (picked != null) unawaited(_startUnit(ref, picked.id));
      },
    ),
    AsyncValue(:final error?) when !refusesTheReader(error) => ReadFailureBanner(
      error: error,
      onRetry: () => ref.invalidate(invoiceGoodsItemsProvider(_workspace)),
    ),
    _ => const SizedBox.shrink(),
  };

  /// The variants of the chosen item as [read]; nothing for an item without any.
  Widget _variants(BuildContext context, WidgetRef ref, AsyncValue<List<LineVariant>> read) => switch (read) {
    AsyncValue(:final value?) when value.isNotEmpty => AppDropdownField<String>(
      key: const ValueKey('project-field-variant'),
      fieldKey: ProjectField.variant,
      label: context.l10n.standaloneFieldVariant,
      hint: context.l10n.standaloneInvoiceLineVariantHint,
      value: editor.goods.variant,
      items: [for (final v in value) (v.id, v.label)],
      onChanged: (id) {
        editor.goods.variant = id;
        onChanged();
        unawaited(_askPrice(ref));
      },
    ),
    AsyncValue(:final error?) => ReadFailureBanner(error: error, onRetry: () => ref.invalidate(itemVariantsProvider)),
    _ => const SizedBox.shrink(),
  };

  /// Counts the sale in the unit [item] is sold in, and then asks for its price.
  Future<void> _startUnit(WidgetRef ref, String item) async {
    final context = ref.context;
    try {
      final offer = await readLineUnitOffer(
        ProviderScope.containerOf(context),
        workspaceId: _workspace,
        itemId: item,
        use: LineUnitUse.sell,
      );
      if (!context.mounted || editor.goods.item != item) return;
      editor.goods.unit = offer.startUnit ?? editor.goods.unit;
      onChanged();
    } on Object catch (e, st) {
      // the sale stays counted in the item's own unit, which the picker shows
      TraceLogger.instance.warn('projects', 'the units of an item could not be read', error: e, stackTrace: st);
    }
    if (context.mounted && editor.goods.item == item) await _askPrice(ref);
  }

  /// Puts the price the business configured for what is sold into the form, unless the person typed one: as it was
  /// configured, and before VAT where the form does not ask whether the VAT is in it.
  Future<void> _askPrice(WidgetRef ref) async {
    final context = ref.context;
    final goods = editor.goods, item = goods.item;
    if (item == null || editor.priceIsTyped) return;
    final asked = ++goods.asked;
    ExactDecimal? price;
    var unread = false, gross = false;
    try {
      final answer = await ref
          .read(linePriceReaderProvider)
          .linePrice(
            _workspace,
            LinePriceQuestion(
              itemId: item,
              unit: goods.unit ?? '',
              variantId: goods.variant,
              memberId: editor.book.project(editor.project)?.customer,
              onDate: editor.day,
            ),
          );
      if (answer.unitPrice case final text? when context.mounted) {
        final stated = ExactDecimal.parse(text);
        gross = answer.gross && readPriceWithVat(ref, editor.book.entries);
        price = answer.gross && !gross ? await _withoutVat(ref, item, stated) : stated;
      }
    } on Object catch (e, st) {
      unread = true;
      TraceLogger.instance.warn('projects', 'the price of an item could not be read', error: e, stackTrace: st);
    }
    // another choice, or a price typed meanwhile, makes this answer out of date
    if (!context.mounted || goods.asked != asked || editor.priceIsTyped) return;
    editor.fillPrice(price, gross: gross, unread: unread);
    onChanged();
  }

  /// [gross] without its VAT, under the rate the invoice will use: the item's own, else the project's, else the usual one.
  Future<ExactDecimal> _withoutVat(WidgetRef ref, String item, ExactDecimal gross) async {
    if (!ref.read(businessChargesVatProvider)) return gross;
    final own = ref.read(itemRatesInForceProvider(_workspace).future);
    final List<VatRate> rates = await ref.read(vatRatesProvider.future);
    final id = (await own)[item]?.sale ?? editor.book.project(editor.project)?.vatRateId;
    final rate = rates.firstWhere((r) => id == null ? r.isDefault : r.id == id);
    return projectNetOf(gross, projectAmount(rate.percent), editor.decimals);
  }
}

/// Under the price and the cost of a sale: that both are for one unit, what they come to, and that the configured price
/// could not be read. Nothing while the sale has no quantity.
class ProjectSaleTotal extends StatelessWidget {
  const ProjectSaleTotal({super.key, required this.editor});

  final ProjectEditorState editor;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final theme = Theme.of(context);
    final quantity = editor.amountIn(ProjectField.quantity), price = editor.amountIn(ProjectField.sell);
    final unread = editor.goods.priceUnread && !editor.priceIsTyped;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (unread) Text(l10n.linePriceUnread, style: TextStyle(color: theme.colorScheme.error)),
        if (editor.fields.text(ProjectField.quantity).isNotEmpty)
          Text(l10n.projectsPerUnit, style: theme.textTheme.bodySmall),
        if (quantity != null && price != null)
          Text(
            switch (l10n.projectsEntrySale(
              projectQuantityText(l10n, format, quantity, editor.goods.unit),
              projectMoney(format, price),
              projectMoney(format, projectQuantityAmount(price, quantity, editor.decimals)),
            )) {
              final sale when editor.sellGross => l10n.projectsSaleGross(sale),
              final sale => sale,
            },
            key: const ValueKey('project-sale-total'),
          ),
      ],
    );
  }
}
