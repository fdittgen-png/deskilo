// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One line of "Enter what is on your shelves": the item, where it stands, how many there are and what one cost. On a
// phone a card, with the quantity and the cost side by side where their names have room; on a wider page a row of the
// table.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../money/presentation/standalone/line_unit_text.dart';
import '../domain/stock_opening.dart';
import 'put_away_tags.dart';
import 'stock_quantity_field.dart';

/// The fields of one line, kept while the page is open.
class StockOpeningDraft {
  StockOpeningDraft(this.item, {required this.placeId, required this._onEdit}) {
    for (final c in [count, cost, lot]) {
      c.addListener(_changed);
    }
  }

  final StockOpeningItem item;
  final VoidCallback _onEdit;
  final count = TextEditingController();
  final cost = TextEditingController();
  final lot = TextEditingController();
  final focus = FocusNode();

  /// The tags read, for an item whose pieces carry one each.
  final pieces = PieceTags();
  String? placeId;
  DateRead expiry = (date: null, problem: null);

  /// Why this line was not sent or not booked, in words; null when nothing is wrong with it.
  String? problem;

  /// The field [problem] stands at; null: at the quantity, where a person looks first.
  StockOpeningProblem? problemAt;

  /// The text the fields held last: a listener also hears the cursor move, which changes nothing.
  String _last = '';

  /// Tells the page that a field changed, and takes the problem away.
  void _changed() {
    final now = '${count.text}|${cost.text}|${lot.text}';
    if (now == _last) return;
    _last = now;
    touched();
  }

  /// Something of the line changed: what was wrong with it is asked again.
  void touched() {
    say(null);
    _onEdit();
  }

  /// Puts [words] at the field of [at].
  void say(String? words, {StockOpeningProblem? at}) {
    problem = words;
    problemAt = at;
  }

  /// Whether a person typed something here that leaving would lose.
  bool get isDirty => _last.replaceAll('|', '').isNotEmpty || pieces.codes.isNotEmpty || expiry.date != null;

  /// What stands in the fields.
  StockOpeningTyped get typed => StockOpeningTyped(
    quantity: count.text,
    unitCost: cost.text,
    placeId: placeId,
    lotCode: lot.text,
    expiresOn: expiry.date?.toIso8601String().substring(0, 10),
    pieces: pieces.codes,
  );

  /// Lets go of the fields.
  void dispose() {
    for (final c in [count, cost, lot]) {
      c.dispose();
    }
    pieces.dispose();
    focus.dispose();
  }
}

/// What the quantity and the cost need so that their names stand whole in every language.
const _quantityWidth = 140.0;
const _costWidth = 188.0;

/// The widgets of [draft].
class StockOpeningLineTile extends StatelessWidget {
  const StockOpeningLineTile({
    super.key,
    required this.draft,
    required this.no,
    required this.places,
    required this.currency,
    required this.asTable,
    required this.enabled,
    required this.onNext,
    required this.onPiece,
  });

  /// The width of a page from which a line is a row of the table: the item and its place keep room beside the fields.
  static const tableFrom = 744.0;

  final StockOpeningDraft draft;

  /// The place of the line on the page, from 1.
  final int no;

  /// The places to choose from, by id and in words.
  final List<(String, String)> places;
  final String currency;
  final bool asTable;

  /// Off while the line is on its way, or while nobody knows whether it arrived: it must stay what was sent.
  final bool enabled;

  /// Enter in the quantity or the cost: on to the next line.
  final VoidCallback onNext;

  /// A tag was read for this line.
  final ValueChanged<String> onPiece;

  String? _problemAt(StockOpeningProblem at) =>
      draft.problem != null && (draft.problemAt ?? StockOpeningProblem.quantity) == at ? draft.problem : null;

  /// The names of the fields stand above what is typed, also while a field is empty: inside it they are cut on a phone.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(floatingLabelBehavior: FloatingLabelBehavior.always),
      ),
      child: Builder(builder: _line),
    );
  }

  /// The line as a row of the table or as a card.
  Widget _line(BuildContext context) {
    const gap = SizedBox(width: AppSpacing.md, height: AppSpacing.sm);
    final more = _moreFields(context);
    final text = MediaQuery.textScalerOf(context);
    if (asTable) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // level with what stands in the fields beside it
                Expanded(
                  flex: 4,
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: _name(context),
                  ),
                ),
                gap,
                Expanded(flex: 3, child: _place(context)),
                gap,
                SizedBox(width: text.scale(_quantityWidth), child: _quantity(context)),
                gap,
                SizedBox(width: text.scale(_costWidth), child: _cost(context)),
              ],
            ),
            for (final field in more)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: field,
              ),
            const Divider(),
          ],
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _name(context),
            gap,
            _place(context),
            gap,
            LayoutBuilder(
              builder: (context, room) {
                // content-fit: the two stand side by side only where both names stand whole
                final beside = room.maxWidth >= text.scale(_quantityWidth + AppSpacing.md + _costWidth);
                return Flex(
                  direction: beside ? Axis.horizontal : Axis.vertical,
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: beside ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
                  children: [
                    if (beside) Expanded(flex: 3, child: _quantity(context)) else _quantity(context),
                    gap,
                    if (beside) Expanded(flex: 4, child: _cost(context)) else _cost(context),
                  ],
                );
              },
            ),
            for (final field in more)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: field,
              ),
          ],
        ),
      ),
    );
  }

  /// The item, its variant and its number.
  Widget _name(BuildContext context) {
    final theme = Theme.of(context);
    final item = draft.item;
    final under = [?item.variantLabel, ?item.code].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(item.name, style: theme.textTheme.titleSmall),
        if (under.isNotEmpty)
          Text(under, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }

  /// Where the goods stand; with a single place there is nothing to choose.
  Widget _place(BuildContext context) {
    final only = places.length == 1 ? places.single : null;
    if (only != null && draft.placeId == only.$1) {
      return Padding(
        padding: asTable ? const EdgeInsets.only(top: AppSpacing.md) : EdgeInsets.zero,
        child: Text(only.$2, key: ValueKey('stock-opening-$no-place-only')),
      );
    }
    return AppDropdownField<String?>(
      key: ValueKey('stock-opening-$no-place'),
      fieldKey: 'stock-opening-$no-place',
      label: context.l10n.stockPutAwayPlace,
      value: draft.placeId,
      error: _problemAt(StockOpeningProblem.place),
      items: places,
      onChanged: enabled
          ? (v) {
              draft.placeId = v;
              draft.touched();
            }
          : null,
    );
  }

  /// How many there are: typed, or as many as tags were read.
  Widget _quantity(BuildContext context) {
    final l10n = context.l10n;
    if (draft.item.perPiece) {
      final problem = _problemAt(StockOpeningProblem.quantity);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.stockOpeningPieces(draft.pieces.codes.length), key: ValueKey('stock-opening-$no-pieces')),
          if (problem != null) Text(problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      );
    }
    return StockQuantityField(
      key: ValueKey('stock-opening-$no-quantity'),
      controller: draft.count,
      focusNode: draft.focus,
      fieldKey: 'stock-opening-$no-quantity',
      label: l10n.stockOpeningQuantity(lineUnitName(l10n, code: draft.item.unit)),
      error: _problemAt(StockOpeningProblem.quantity),
      enabled: enabled,
      textInputAction: TextInputAction.next,
      onSubmitted: (_) => onNext(),
    );
  }

  /// What one unit cost, and under it what the line is worth or that nobody knows it.
  Widget _cost(BuildContext context) {
    final l10n = context.l10n;
    final fmt = appFormatOf(context);
    return StockQuantityField(
      key: ValueKey('stock-opening-$no-cost'),
      controller: draft.cost,
      fieldKey: 'stock-opening-$no-cost',
      label: l10n.stockOpeningUnitCost,
      suffixText: currency,
      helper: _worth(context, fmt),
      error: _problemAt(StockOpeningProblem.unitCost),
      enabled: enabled,
      textInputAction: TextInputAction.next,
      onSubmitted: (_) => onNext(),
    );
  }

  /// "Together 1,680.00", or "Cost not known" once there is a quantity; null while there is nothing to say.
  String? _worth(BuildContext context, AppFormat fmt) {
    final l10n = context.l10n;
    final worth = stockOpeningWorth(draft.item, draft.typed, locale: fmt.locale, currency: currency);
    if (!worth.entered) return null;
    final total = worth.totalMinor;
    return total == null
        ? l10n.stockOpeningCostUnknown
        : l10n.stockOpeningLineValue(fmt.moneyIn(currency).formatMinor(total));
  }

  /// The lot, the date and the tags, for goods that are tracked by them.
  List<Widget> _moreFields(BuildContext context) {
    final l10n = context.l10n;
    final item = draft.item;
    return [
      if (item.tracking.asksLot)
        AppTextField(
          key: ValueKey('stock-opening-$no-lot'),
          controller: draft.lot,
          fieldKey: 'stock-opening-$no-lot',
          label: l10n.stockPutAwayLot,
          maxLength: TextLimits.lotCode,
          error: _problemAt(StockOpeningProblem.lotCode),
          enabled: enabled,
        ),
      if (item.tracking.asksExpiry)
        AppDateField(
          key: ValueKey('stock-opening-$no-expiry'),
          fieldKey: 'stock-opening-$no-expiry',
          label: l10n.stockPutAwayExpiry,
          value: draft.expiry.date,
          first: DateTime(2000),
          last: DateTime(2100),
          error: _problemAt(StockOpeningProblem.expiry),
          onChanged: (read) {
            draft.expiry = read;
            draft.touched();
          },
        ),
      if (item.perPiece && enabled)
        ...pieceTagFields(
          context,
          lineNo: no,
          tags: draft.pieces,
          needed: null,
          onRead: onPiece,
          onDrop: (t) {
            draft.pieces.drop(t);
            draft.touched();
          },
        ),
    ];
  }
}
