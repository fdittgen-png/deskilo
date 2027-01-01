// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the put-away of a delivery shows: on its own sheet every line with its fields, and in the form that records a
// delivery the switch "goods into stock", the one place for the whole delivery and, under each line, what is
// different about it.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/widgets/line_unit_picker.dart';
import '../domain/item_group_params.dart';
import '../domain/stock_receiving.dart';
import 'purchase_order_putaway.dart';
import 'put_away_line.dart';
import 'put_away_outcome.dart';
import 'put_away_tags.dart';
import 'stock_place_text.dart' show stockUnitWord;
import 'stock_quantity_field.dart';
import 'stock_scan_bar.dart';
import 'stock_scan_hint.dart';

/// The widgets of a put-away being entered.
extension PutAwayForm on PutAwayDraft {
  /// Every line with its fields: the sheet that puts away what remains.
  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    onChanged = refresh;
    return [
      if (scanner != null) StockScanBar(feed: scanner!, onOpenItems: () => _openItems(context)) else const StockScanHint(insideSheet: true),
      if (parts.length > 1) ..._wholePlace(context, refresh),
      for (final l in lines) ..._notStock(l10n, l.lineNo),
      for (final p in parts) ...[
        Text(p.line.description, style: Theme.of(context).textTheme.titleSmall),
        ..._fields(context, l10n, p, refresh),
      ],
      ..._check(),
    ];
  }

  /// The switch "goods into stock" with, while it is on, the place of the whole delivery: always when nobody has said
  /// one, else only with the lines ([linesOpen]). [locked]: the delivery may be saved, so the choice stands.
  List<Widget> buildSwitch(BuildContext context, VoidCallback refresh, {required bool linesOpen, required bool locked}) => [
    if (!isEmpty)
      SwitchListTile(
        key: const ValueKey('purchase-order-receive-also'),
        contentPadding: EdgeInsets.zero,
        title: Text(context.l10n.stockPutAwayAlso),
        value: also,
        onChanged: locked || mayBeSaved
            ? null
            : (v) {
                also = v;
                refresh();
              },
      ),
    if (also && (linesOpen || asksPlace)) ..._wholePlace(context, refresh),
    ..._check(),
  ];

  /// What stands under the delivered line [lineNo] while the goods go into stock: that it is no stock item, or the
  /// button "Different place, lot or cost" with the fields it opens.
  List<Widget> buildLine(BuildContext context, int lineNo, VoidCallback refresh) {
    final l10n = context.l10n;
    if (!also) return const [];
    onChanged = refresh;
    return [
      ..._notStock(l10n, lineNo),
      for (final p in parts)
        if (p.line.lineNo == lineNo) ...[
          TextButton.icon(
            key: ValueKey('putaway-$lineNo-different'),
            onPressed: () {
              if (!opened.remove(lineNo)) opened.add(lineNo);
              refresh();
            },
            icon: Icon(opened.contains(lineNo) ? Icons.expand_less : Icons.expand_more),
            label: Text(l10n.stockPutAwayDifferent),
          ),
          if (opened.contains(lineNo)) ..._fields(context, l10n, p, refresh),
        ],
    ];
  }

  /// What the usual delivery does, in one sentence: into which place, at which cost; null while nothing goes into stock.
  String? usual(AppLocalizations l10n) {
    if (!also) return null;
    final place = sharedPlace;
    return l10n.stockPutAwayUsual(
      place != null ? 'one' : (parts.any((p) => placeOf(p) == null) ? 'none' : 'own'),
      context.places.where((p) => p.id == place).firstOrNull?.code ?? '',
      parts.every((p) => p.cost == PutAwayCostChoice.order) ? 'order' : 'unknown',
    );
  }

  /// The check of a put-away that may be saved.
  List<Widget> _check() => [if (mayBeSaved) PutAwayOutcomeCheck(workspaceId: context.workspaceId, order: order)];

  /// The one place of the whole delivery; with a single place there is nothing to choose.
  List<Widget> _wholePlace(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    if (this.context.places.length == 1) return const [];
    final place = sharedPlace;
    return [
      KeyedSubtree(
        // a line of its own, or a scan, changes it from outside: the field starts again from it
        key: ValueKey('putaway-place-$place'),
        child: AppDropdownField<String?>(
          key: const ValueKey('putaway-place'),
          fieldKey: 'putaway-place',
          label: l10n.stockPutAwayWholePlace,
          hint: parts.any((p) => placeOf(p) == null) ? l10n.stockRequiredPlace : l10n.stockPutAwayOwnPlaces,
          value: place,
          items: [for (final pl in this.context.places) (pl.id, pl.label)],
          onChanged: (v) {
            choosePlace(v);
            refresh();
          },
        ),
      ),
    ];
  }

  /// That line [lineNo] is no stock item: named, never dropped.
  List<Widget> _notStock(AppLocalizations l10n, int lineNo) => [
    for (final l in lines)
      if (l.lineNo == lineNo && !context.items.containsKey(lineNo))
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Text(l10n.stockPutAwayNotStock(l.description), key: ValueKey('putaway-$lineNo-not-stock')),
        ),
  ];

  /// The fields of [p]: how much, where, as which variant and lot, and at which cost.
  List<Widget> _fields(BuildContext context, AppLocalizations l10n, PutAwayLine p, VoidCallback refresh) {
    final n = p.line.lineNo;
    final item = this.context.items[n]!;
    final variants = this.context.variants[n] ?? const [];
    return [
      StockQuantityField(
        key: ValueKey('putaway-$n-qty'),
        controller: p.qty,
        focusNode: p.focus,
        fieldKey: 'putaway-$n-qty',
        label: l10n.stockPutAwayQuantity(stockUnitWord(l10n, p.unit ?? (p.line.unit.isEmpty ? item.inventoryUnit : p.line.unit))),
        helper: followsDelivery ? l10n.stockPutAwayAll : null,
      ),
      if (!this.context.perUnit.contains(n) && putAwayUnits(item, p.line.unit, receive: this.context.receive[n]).length > 1)
        LineUnitPicker(
          key: ValueKey('putaway-$n-unit'),
          workspaceId: this.context.workspaceId,
          itemId: item.itemId,
          use: LineUnitUse.receive,
          required: true,
          label: l10n.purchaseOrderUnit,
          value: p.unit ?? (p.line.unit.isEmpty ? item.inventoryUnit : p.line.unit),
          onChanged: (u) { p.unit = u == (p.line.unit.isEmpty ? item.inventoryUnit : p.line.unit) ? null : u; refresh(); },
        ),
      if (this.context.places.length > 1) KeyedSubtree(
        // a scan sets the place from outside: the field starts again from it
        key: ValueKey('putaway-$n-place-${placeOf(p)}'),
        child: AppDropdownField<String?>(
          key: ValueKey('putaway-$n-place'),
          fieldKey: 'putaway-$n-place',
          label: l10n.stockPutAwayPlace,
          value: placeOf(p),
          items: [for (final pl in this.context.places) (pl.id, pl.label)],
          onChanged: (v) {
            p.place = v;
            refresh();
          },
        ),
      ),
      if (variants.isNotEmpty)
        AppDropdownField<String?>(
          key: ValueKey('putaway-$n-variant'),
          label: l10n.stockPutAwayVariant,
          helper: switch (orderedVariant(n)) {
            '' => null,
            final name => l10n.stockPutAwayOrdered(name),
          },
          value: p.variant,
          items: [for (final v in variants) (v.id, v.label)],
          onChanged: (v) {
            p.variant = v;
            refresh();
          },
        ),
      if (this.context.perUnit.contains(n)) ..._tagFields(context, l10n, p),
      // a lot is asked of goods tracked by lot or expiry (0840); a piece is its own identity
      if (ItemTracking.of(item.tracking).asksLot)
        AppTextField(
          key: ValueKey('putaway-$n-lot'),
          controller: p.lot,
          fieldKey: 'putaway-$n-lot',
          label: l10n.stockPutAwayLot,
          maxLength: TextLimits.lotCode,
        ),
      if (ItemTracking.of(item.tracking).asksExpiry)
        AppDateField(
          key: ValueKey('putaway-$n-expiry'),
          fieldKey: 'putaway-$n-expiry',
          label: l10n.stockPutAwayExpiry,
          value: p.expiry.date,
          first: DateTime(2000),
          last: DateTime(2100),
          onChanged: (read) => p.expiry = read,
        ),
      ..._costFields(context, l10n, p, refresh),
      const FormGap(),
    ];
  }

  /// What the goods of [p] cost: the order's price, a total entered, or not known.
  List<Widget> _costFields(BuildContext context, AppLocalizations l10n, PutAwayLine p, VoidCallback refresh) {
    final n = p.line.lineNo;
    final foreign = order.currency != this.context.currency;
    return [
      Text(l10n.stockPutAwayCost, style: Theme.of(context).textTheme.labelLarge),
      if (foreign) Text(l10n.stockPutAwayCostForeign(order.currency, this.context.currency), key: ValueKey('putaway-$n-foreign')),
      SegmentedButton<PutAwayCostChoice>(
        key: ValueKey('putaway-$n-cost'),
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: PutAwayCostChoice.unknown, label: Text(l10n.stockPutAwayCostUnknown)),
          ButtonSegment(value: PutAwayCostChoice.entered, label: Text(l10n.stockPutAwayCostEntered)),
          ButtonSegment(value: PutAwayCostChoice.order, label: Text(l10n.stockPutAwayCostOrder)),
        ],
        selected: {p.cost},
        onSelectionChanged: (s) {
          p.cost = s.first;
          refresh();
        },
      ),
      if (p.cost == PutAwayCostChoice.entered)
        AppAmountField(
          key: ValueKey('putaway-$n-total'),
          controller: p.total,
          fieldKey: 'putaway-$n-total',
          label: l10n.stockPutAwayCostTotal,
          currency: this.context.currency,
          allowNegative: false,
        ),
      if (p.cost == PutAwayCostChoice.order && foreign)
        AppTextField(
          key: ValueKey('putaway-$n-rate'),
          controller: p.rate,
          fieldKey: 'putaway-$n-rate',
          label: l10n.stockPutAwayCostRate(this.context.currency),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          // typed with the member's decimal separator; sent as the dot text the server reads (0840)
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        ),
    ];
  }

  /// A line counted in pieces shows what is read of what remains; otherwise of what its quantity needs.
  List<Widget> _tagFields(BuildContext context, AppLocalizations l10n, PutAwayLine p) {
    final item = this.context.items[p.line.lineNo]!;
    return pieceTagFields(
      context,
      lineNo: p.line.lineNo,
      tags: p.tags,
      needed: countsInPieces(item, p.line.unit) ? piecesOf(item, p.line.unit, p.line.remaining) : neededTags(p, null),
      onRead: (v) => readTag(p, v, l10n),
      onDrop: (t) => dropTag(p, t),
    );
  }
}

/// Leaves the form for the items of the stock.
void _openItems(BuildContext context) {
  final router = GoRouter.of(context);
  Navigator.of(context).pop();
  router.go('/stock/items');
}
