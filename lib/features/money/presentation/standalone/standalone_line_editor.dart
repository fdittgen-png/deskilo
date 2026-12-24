// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The editor of one itemised line of a quote, an order or an invoice: the fields a person types and chooses. What they
// hold is the line's form (`standalone_line_form.dart`).
import 'dart:async';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../domain/invoice_goods.dart';
import '../../domain/invoice_services.dart';
import '../../domain/line_unit.dart';
import 'goods_unit_field.dart' show startGoodsLine;
import 'line_asks.dart';
import 'line_facts.dart';
import 'line_pricing.dart';
import 'line_rate_field.dart';
import 'line_service_field.dart';
import 'line_unit_field.dart';
import 'line_unit_text.dart';
import 'line_variant_field.dart';
import 'standalone_line_form.dart';

/// The editor of one line.
class StandaloneLineEditor extends StatelessWidget {
  const StandaloneLineEditor({
    super.key,
    required this.index,
    required this.form,
    required this.rates,
    required this.onChanged,
    required this.onRemove,
    this.enabled = true,
    this.goods = const [],
    this.services = const [],
    this.pieces = false,
    this.units = const [],
    this.workspaceId = '',
    this.pricing,
    this.priceFacts = const [],
    this.noVat,
    this.onNewService,
  });

  final int index;
  final StandaloneLineForm form;
  final List<VatRate> rates;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;
  final bool enabled;

  /// #4433 -- the items kept in stock a line may sell; none offers no choice.
  final List<InvoiceGoodsItem> goods;

  /// #4510 -- the services of the catalogue a line may be picked from; none offers no choice.
  final List<InvoiceService> services;

  /// Whether a line may name the pieces it sells (a standalone invoice; a quote names none).
  final bool pieces;

  /// #4442 -- the business's own units a free line may also be sold in; none while the feature is off.
  final List<LineUnit> units;

  /// The business the line is sold by (the units and prices of an item are its stock's).
  final String workspaceId;

  /// The configured prices of the document's lines; null: none are asked for.
  final LinePricing? pricing;

  /// Where the price comes from, said under it; none where the document says it above the line.
  final List<LineFact> priceFacts;

  /// Why the business charges no VAT, said in place of the rate; null when it charges it.
  final String? noVat;

  /// Makes a new service for the line; null for a person who may not, or while the catalogue is off.
  final NewLineService? onNewService;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final sold = goods.where((g) => g.id == form.itemId).firstOrNull;
    form.offered = units;
    return Card(
      key: ValueKey('standalone-line-$index'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text('${l.standaloneInvoiceLines} · ${index + 1}',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary))),
            if (onRemove != null)
              IconButton(
                  key: ValueKey('standalone-line-$index-remove'),
                  tooltip: l.standaloneInvoiceRemoveLine,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: enabled ? onRemove : null,
              ),
            ]),
            const FormGap.small(),
            AppTextField(
              key: ValueKey('standalone-line-$index-description'),
              controller: form.description,
              focusNode: form.asking.nodes[StandaloneLineFact.description],
              error: form.ask(l, StandaloneLineFact.description),
              label: l.standaloneInvoiceLineDescription,
              enabled: enabled,
              onChanged: (_) => onChanged(),
            ),
            if (goods.isNotEmpty || form.itemId != null) ...[
              const FormGap(),
              AppDropdownField<String?>(
                key: ValueKey('standalone-line-$index-goods'),
                value: form.itemId,
                label: l.standaloneInvoiceLineGoods,
                error: form.ask(l, StandaloneLineFact.item),
                items: [
                  (null, l.standaloneInvoiceLineNoGoods),
                  if (form.itemId != null && sold == null) (form.itemId, form.description.text),
                  for (final g in goods) (g.id, g.name),
                ],
                onChanged: enabled
                    ? (v) {
                        form.sell(goods.where((g) => g.id == v).firstOrNull);
                        onChanged();
                        if (v != null) unawaited(startGoodsLine(ProviderScope.containerOf(context), form, v, (workspaceId: workspaceId, locale: appFormatOf(context).locale, labelOf: (u) => lineUnitName(l, code: u.code, label: u.label), pricing: pricing), done: onChanged));
                      }
                    : null,
              ),
            ],
            LineVariantField(key: ValueKey('standalone-line-$index-variant-field'), index: index, workspaceId: workspaceId, form: form, enabled: enabled, onChanged: onChanged, pricing: pricing),
            if ((services.isNotEmpty || form.serviceId != null || onNewService != null) && form.itemId == null) ...[
              const FormGap(),
              LineServiceField(key: ValueKey('standalone-line-$index-service-field'), index: index, form: form, services: services, enabled: enabled, onChanged: onChanged, pricing: pricing, onNew: onNewService),
            ],
            const FormGap(),
            // one tree for every width: on a phone the price and its unit stay side by side under the quantity
            FieldPair(
              secondFlex: 2,
              first: AppTextField(
                key: ValueKey('standalone-line-$index-quantity'),
                controller: form.quantityField,
                focusNode: form.asking.nodes[StandaloneLineFact.quantity],
                error: form.ask(l, StandaloneLineFact.quantity),
                label: l.standaloneInvoiceLineQuantity,
                enabled: enabled,
                onChanged: (_) => onChanged(),
              ),
              second: FieldPair(
                labels: (l.standaloneInvoiceLinePrice, l.standaloneInvoiceLineUnit),
                first: AppTextField(
                  key: ValueKey('standalone-line-$index-price'),
                  controller: form.price,
                  focusNode: form.asking.nodes[StandaloneLineFact.unitPrice],
                  error: form.ask(l, StandaloneLineFact.unitPrice),
                  label: l.standaloneInvoiceLinePrice,
                  enabled: enabled,
                  onChanged: (_) {
                    form.priceTyped();
                    onChanged();
                  },
                ),
                second: LineUnitField(key: ValueKey('standalone-line-$index-unit-field'), index: index, form: form, workspaceId: workspaceId, enabled: enabled, onChanged: onChanged, pricing: pricing),
              ),
            ),
            LineFactsArea(facts: priceFacts),
            LinePriceNote(index: index, line: form, pricing: pricing, enabled: enabled),
            if (pieces && (sold?.byPiece ?? form.tags.text.isNotEmpty)) ...[
              const FormGap(),
              AppTextField(
                key: ValueKey('standalone-line-$index-pieces'),
                controller: form.tags,
                label: l.standaloneInvoiceLinePieces,
                helper: l.standaloneInvoiceLinePiecesHint,
                enabled: enabled,
                onChanged: (_) => onChanged(),
              ),
            ],
            const FormGap(),
            SwitchListTile(
              key: ValueKey('standalone-line-$index-gross'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.standaloneInvoiceLineGross),
              value: form.gross,
              onChanged: enabled
                  ? (v) {
                      form
                        ..gross = v
                        ..priceTyped();
                      onChanged();
                    }
                  : null,
            ),
            LineRateField(
              key: ValueKey('standalone-line-$index-rate-field'),
              index: index,
              form: form,
              rates: rates,
              noVat: noVat,
              enabled: enabled,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}
