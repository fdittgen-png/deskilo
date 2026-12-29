// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is typed of the variants of an item: the rows its own editor and the form for goods both show.
import 'package:flutter/material.dart';

import '../../../core/format/amount_input.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_reads.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_check.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_variants.dart';
import 'stock_config_text.dart';
import 'stock_dimensions_sheet.dart';

/// One variant of the item as it is typed.
class VariantRow {
  VariantRow({required this.format, this.id, Map<String, String>? values, int? price, this.active = true})
    : values = {...?values},
      price = TextEditingController(
        text: price == null ? '' : amountInputText(price, currency: format.currencyCode, locale: format.locale),
      );

  /// The member's format and the business's currency: what the price is typed and read in.
  final AppFormat format;
  final String? id;
  final Map<String, String> values;
  final TextEditingController price;
  bool active;

  AmountRead get _read =>
      readAmountInput(price.text, locale: format.locale, currency: format.currencyCode, allowNegative: false);

  /// The price in minor units, or null when none is typed (or what is typed is no amount, said under the field).
  int? get priceCents => _read.minor;
  AmountInputProblem? get priceProblem => _read.problem;
}

/// The variants of one item while they are typed, in their own editor and in the form for goods.
class VariantsDraft {
  VariantsDraft(this.commands, this.workspaceId, this.item, this.dimensions, List<StockVariant> variants, this.format)
    : rows = [
        for (final v in variants) VariantRow(format: format, id: v.id, values: v.values, price: v.priceCents, active: v.active),
      ];

  final AppFormat format;

  final StockConfigCommands commands;
  final String workspaceId;
  /// The item as it was read; null in the form for goods, which saves the variants itself.
  final StockItemConfig? item;
  List<StockDimension> dimensions;
  final List<VariantRow> rows;

  /// One per editor: a retry of the same save answers once.
  final String requestId = newRequestId();

  void dispose() {
    for (final r in rows) {
      r.price.dispose();
    }
  }

  Iterable<StockDimension> get _active => dimensions.where((d) => d.active);

  FieldErrors validate(AppLocalizations l10n) => {
    for (final e in checkStockVariants([
      for (final r in rows) (values: r.values, priceCents: r.priceCents),
    ]).entries)
      e.key: stockRefusalText(l10n, e.value),
    for (final (i, r) in rows.indexed)
      if (r.priceProblem case final problem?)
        'variants[$i].price_cents': amountInputProblemText(l10n, problem, currency: format.currencyCode),
  };

  /// Puts the [stored] variants in the place of the rows.
  void takeRows(List<StockVariant> stored) {
    dispose();
    rows
      ..clear()
      ..addAll([for (final v in stored) VariantRow(format: format, id: v.id, values: v.values, price: v.priceCents, active: v.active)]);
  }

  /// The variants as they are typed.
  List<StockVariant> get variants => [
    for (final r in rows) StockVariant(id: r.id, values: r.values, priceCents: r.priceCents, active: r.active, label: ''),
  ];

  /// Saves them; null when it is done, else why not.
  Future<String?> save(AppLocalizations l10n) async {
    final item = this.item!;
    return guardSave(
      domain: 'stock',
      message: 'the variants of an item were not saved',
      requestId: requestId,
      action: () async {
        await commands.saveVariants(
          workspaceId,
          item.itemId,
          variants: variants,
          expectedRevision: item.revision,
          requestId: requestId,
        );
      },
      problem: (e) => stockProblemText(l10n, e),
    );
  }

  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      Text(l10n.stockVariantsHint, style: Theme.of(context).textTheme.bodySmall),
      const FormGap.small(),
      if (_active.isEmpty) Text(l10n.stockVariantsNoDimensions, key: const ValueKey('stock-variants-no-dimensions')),
      for (var i = 0; i < rows.length; i++) ..._row(context, l10n, i, refresh),
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          TextButton.icon(
            key: const ValueKey('stock-variants-add'),
            icon: const Icon(Icons.add),
            label: Text(l10n.stockVariantsAdd),
            onPressed: _active.isEmpty
                ? null
                : () {
                    rows.add(VariantRow(format: format));
                    refresh();
                  },
          ),
          TextButton(
            key: const ValueKey('stock-dimensions-manage'),
            onPressed: () async {
              await showStockDimensions(context, commands, workspaceId: workspaceId);
              dimensions = await guardRead(
                domain: 'stock',
                message: 'the dimensions could not be read again',
                read: () => StockReads(commands).dimensions(workspaceId),
                fallback: (_) => dimensions,
              );
              refresh();
            },
            child: Text(l10n.stockDimensionsManage),
          ),
        ],
      ),
    ];
  }

  List<Widget> _row(BuildContext context, AppLocalizations l10n, int i, VoidCallback refresh) {
    final r = rows[i];
    return [
      for (final d in _active)
        AppDropdownField<String?>(
          key: ValueKey('stock-variant-$i-${d.id}'),
          value: d.values.any((v) => v.id == r.values[d.id]) ? r.values[d.id] : null,
          label: d.name,
          items: [
            (null, l10n.itemGroupNotSet),
            for (final v in d.values.where((v) => v.active || v.id == r.values[d.id])) (v.id, v.label),
          ],
          onChanged: (value) {
            if (value == null) {
              r.values.remove(d.id);
            } else {
              r.values[d.id] = value;
            }
            refresh();
          },
        ),
      // Below the form's error scope, so the row can read its own problem.
      Builder(
        builder: (context) => switch (FormErrorsScope.maybeOf(context)?.errors['variants[$i].values']) {
          final String error => Text(
            error,
            key: ValueKey('stock-variant-$i-error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          _ => const SizedBox.shrink(),
        },
      ),
      Row(
        children: [
          Expanded(
            child: AppAmountField(
              key: ValueKey('stock-variant-$i-price'),
              controller: r.price,
              fieldKey: 'variants[$i].price_cents',
              label: l10n.stockVariantPrice,
              currency: format.currencyCode,
              allowNegative: false,
            ),
          ),
          IconButton(
            key: ValueKey('stock-variant-$i-remove'),
            tooltip: l10n.stockEditRemove,
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              rows.removeAt(i).price.dispose();
              refresh();
            },
          ),
        ],
      ),
      AppSwitchRow(
        key: ValueKey('stock-variant-$i-active'),
        title: l10n.stockPlaceActive,
        value: r.active,
        onChanged: (v) {
          r.active = v;
          refresh();
        },
      ),
      const Divider(),
    ];
  }
}
