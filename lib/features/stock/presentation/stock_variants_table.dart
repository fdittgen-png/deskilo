// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "In sizes or colours" in the form for goods: the values to choose, and the list of their combinations. Where there is
// room a line holds everything beside each other, else the name stands above the price and the code.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/lines_pasted.dart';
import '../../../l10n/app_localizations.dart';
import 'stock_dimensions_sheet.dart';
import 'stock_place_text.dart' show stockUnitWord;
import 'stock_variants_draft.dart';

/// The values and the combinations of [draft].
class StockVariantsTable extends StatefulWidget {
  const StockVariantsTable({super.key, required this.draft, required this.refresh});

  final VariantsDraft draft;

  /// Draws the form again after a change.
  final VoidCallback refresh;

  @override
  State<StockVariantsTable> createState() => _StockVariantsTableState();
}

/// Holds what the last filling or pasting did.
class _StockVariantsTableState extends State<StockVariantsTable> {
  String? _said;

  VariantsDraft get _draft => widget.draft;

  /// Says [text] under the buttons and draws the form again.
  void _say(String? text) {
    setState(() => _said = text);
    widget.refresh();
  }

  /// Pastes what was copied into [column].
  Future<void> _paste(VariantColumn column) async {
    final l10n = context.l10n;
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    if (text.trim().isEmpty) return _say(l10n.stockVariantsPasteEmpty);
    _tell(_draft.paste(text, column));
  }

  /// Several lines pasted into the field of [row] in [column] go into the lines from there on, as the button does it.
  void _pasteFrom(VariantRow row, VariantColumn column, String text) {
    if (mounted) _tell(_draft.paste(text, column, from: row));
  }

  /// Says what became of a pasted text.
  void _tell(VariantsPasted done) {
    final l10n = context.l10n;
    const named = 3;
    _say([
      l10n.stockVariantsPasted(done.taken),
      if (done.left.isNotEmpty)
        l10n.stockVariantsPasteLeft(done.left.length, [...done.left.take(named).map((l) => l.replaceAll('\t', ' ')), if (done.left.length > named) '…'].join(', ')),
      if (done.without > 0) l10n.stockVariantsPasteShort(done.without),
      if (done.wider) l10n.stockVariantsPasteWide,
    ].join(' '));
  }

  /// Fills [column] down.
  void _fill(VariantColumn column) {
    final filled = _draft.fill(column);
    _say(filled == 0 ? context.l10n.stockVariantsNothingToFill : context.l10n.stockVariantsFilled(filled));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    final red = TextStyle(color: Theme.of(context).colorScheme.error);
    final shown = _draft.rows.length < _draft.shown ? _draft.rows.length : _draft.shown;
    final wrong = FormErrorsScope.maybeOf(context)?.errors[VariantsDraft.field];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.stockVariantsHint, style: small)),
            HelpDot(l10n.stockItemUseVariants, anchor: MoneyHelpAnchor.moneyStockSizes),
          ],
        ),
        const FormGap.small(),
        if (_draft.active.isEmpty) Text(l10n.stockVariantsNoDimensions, key: const ValueKey('stock-variants-no-dimensions')),
        for (final d in _draft.active) ...[
          Text(d.name, style: Theme.of(context).textTheme.titleSmall),
          AppFilterChips<String>(
            choices: [for (final v in _draft.valuesOf(d)) AppChoice(value: v.id!, label: v.label, key: ValueKey('stock-variants-value-${v.id}'))],
            selected: {for (final v in d.values) if (_draft.isChosen(d.id, v.id ?? '')) v.id!},
            onToggled: (v) {
              _draft.choose(d.id, v, on: !_draft.isChosen(d.id, v));
              _say(null);
            },
          ),
          const FormGap.small(),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('stock-dimensions-manage'),
            onPressed: () async {
              await showStockDimensions(context, _draft.commands, workspaceId: _draft.workspaceId);
              await _draft.readDimensions();
              if (mounted) _say(null);
            },
            child: Text(l10n.stockDimensionsManage),
          ),
        ),
        if (_draft.tooMany case final count?)
          Text(l10n.stockVariantsTooMany(_draft.format.number(count), _draft.format.number(VariantsDraft.max)), key: const ValueKey('stock-variants-too-many'), style: red)
        else if (wrong != null)
          Text(wrong, key: const ValueKey('stock-variants-error'), style: red),
        if (_draft.rows.isNotEmpty) ...[
          Semantics(
            liveRegion: true,
            child: Text(l10n.stockVariantsTicked(_draft.format.number(_draft.ticked), _draft.format.number(_draft.rows.length)), key: const ValueKey('stock-variants-count')),
          ),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              TextButton(key: const ValueKey('stock-variants-fill-price'), onPressed: () => _fill(VariantColumn.price), child: Text(l10n.stockVariantsFillPrices)),
              TextButton(key: const ValueKey('stock-variants-paste-price'), onPressed: () => _paste(VariantColumn.price), child: Text(l10n.stockVariantsPastePrices)),
              TextButton(key: const ValueKey('stock-variants-fill-code'), onPressed: () => _fill(VariantColumn.code), child: Text(l10n.stockVariantsFillCodes)),
              TextButton(key: const ValueKey('stock-variants-paste-code'), onPressed: () => _paste(VariantColumn.code), child: Text(l10n.stockVariantsPasteCodes)),
            ],
          ),
          if (_said case final said?) Semantics(liveRegion: true, child: Text(said, key: const ValueKey('stock-variants-said'), style: small)),
          const FormGap.small(),
          for (var i = 0; i < shown; i++) _line(context, l10n, i),
          if (shown < _draft.rows.length)
            TextButton(
              key: const ValueKey('stock-variants-more'),
              onPressed: () => setState(() => _draft.shown += VariantsDraft.step),
              child: Text(l10n.stockVariantsMore(_draft.rows.length - shown < VariantsDraft.step ? _draft.rows.length - shown : VariantsDraft.step)),
            ),
        ],
      ],
    );
  }

  /// The line [i]: tick and name, price, code, and what becomes of a stored one that is not ticked.
  Widget _line(BuildContext context, AppLocalizations l10n, int i) {
    final r = _draft.rows[i];
    final small = Theme.of(context).textTheme.bodySmall;
    final tick = AppCheckbox(
      key: ValueKey('stock-variant-$i-ticked'),
      title: _draft.nameOf(r),
      value: r.active,
      onChanged: (v) {
        r.active = v;
        widget.refresh();
        setState(() {});
      },
    );
    final own = _draft.itemPrice?.call().trim() ?? '';
    final price = AppAmountField(
      key: ValueKey('stock-variant-$i-price'),
      controller: r.price,
      fieldKey: 'variants[$i].price_cents',
      label: l10n.stockVariantPrice,
      hint: own.isEmpty ? null : own,
      currency: r.format.currencyCode,
      allowNegative: false,
      onLines: (text) => _pasteFrom(r, VariantColumn.price, text),
    );
    final code = AppTextField(
      key: ValueKey('stock-variant-$i-code'),
      controller: r.code,
      fieldKey: 'variants[$i].code',
      label: l10n.stockItemNewBarcode,
      autocorrect: false,
      // for several lines, so that a pasted column arrives with its line ends; it never keeps one
      maxLines: null,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.next,
      inputFormatters: [LinesPasted((text) => _pasteFrom(r, VariantColumn.code, text))],
    );
    return Padding(
      key: ObjectKey(r),
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, room) {
              // three beside each other need room for their words, and larger words need more of it
              if (room.maxWidth >= MediaQuery.textScalerOf(context).scale(480)) {
                return Row(children: [Expanded(flex: 2, child: tick), Expanded(child: price), const SizedBox(width: AppSpacing.sm), Expanded(child: code)]);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  tick,
                  if (r.active || r.id != null)
                    if (room.maxWidth >= MediaQuery.textScalerOf(context).scale(280))
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Expanded(child: price), const SizedBox(width: AppSpacing.sm), Expanded(child: code)],
                      )
                    else ...[price, const FormGap.small(), code],
                ],
              );
            },
          ),
          FieldProblem(fieldKey: 'variants[$i].values'),
          if (r.stored case final stored? when !r.active)
            Text(stored.active ? l10n.stockVariantsGoesOff : l10n.stockVariantsOff, key: ValueKey('stock-variant-$i-off'), style: small),
          if (r.further.isNotEmpty)
            Wrap(
              spacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l10n.stockVariantsFurther, style: small),
                for (final c in r.further)
                  InputChip(
                    key: ValueKey('stock-variant-$i-further-${c.code}'),
                    label: Text(c.unit == null ? c.code : '${c.code} (${stockUnitWord(l10n, c.unit!)})'),
                    deleteButtonTooltipMessage: l10n.stockEditRemove,
                    onDeleted: () {
                      setState(() => r.further.remove(c));
                      widget.refresh();
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
