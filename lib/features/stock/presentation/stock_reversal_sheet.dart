// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4172 (B) -- a return or a correction of ONE movement, as a small form: the
// source is shown first (what moved, between which places, how much), then how
// much of it can still be reversed and what was reversed already, so the person
// decides with the figures in front of them. A customer return names the real
// place the goods come back to, a supplier return the real place they leave
// from, a correction nothing. Nothing is paid, refunded or credited by it: the
// sheet says so. A refusal says why under the sheet and moves nothing; one set
// of identities per form (the return, its line and the request) makes a retry
// answer once. The quantity is read exactly, as it was typed.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Consumer;

import '../../../core/help/help_anchors_money.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/stock_quantity_text.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/help_row.dart';
import '../../../l10n/app_localizations.dart';
import '../application/goods_again_refusal.dart';
import '../domain/stock_config.dart';
import '../domain/stock_page.dart';
import '../domain/stock_reversals.dart';
import '../domain/stock_sites.dart';
import '../domain/stock_vocabularies.dart';
import 'stock_config_text.dart';
import 'stock_day.dart';
import 'stock_move_sheets.dart' show StockPickField;
import 'stock_place_text.dart';
import 'stock_quantity_field.dart';

/// What a person can do with [source]: a sale comes back from a customer, a
/// receipt goes back to its supplier, any other movement (but an opening or a
/// leg of a transfer through the road) is corrected.
StockReturnKind? stockReturnKindOf(StockMovementRow source) => switch (StockMoveReason.of(source.reason)) {
  StockMoveReason.sale => StockReturnKind.customer,
  StockMoveReason.receipt => StockReturnKind.supplier,
  StockMoveReason.opening => null,
  _ => StockReturnKind.correction,
};

/// What a return can choose from: the places of the business and the days the goods can have come back on.
typedef StockReturnOptions = ({List<StockPlaceConfig> places, StockReturnDays days});

/// Opens the form for [kind] over [source]; true when the return was made.
Future<bool> showStockReversalSheet(
  BuildContext context,
  StockReversals reversals, {
  required StockMovementRow source,
  required StockReversible allows,
  required StockReturnKind kind,
  required StockReturnOptions options,
}) {
  final l10n = context.l10n;
  final draft = _ReversalDraft(
    source: source,
    allows: allows,
    kind: kind,
    places: stockRealPlaces(options.places),
    days: options.days,
    format: appFormatOf(context),
  );
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: switch (kind) {
        StockReturnKind.customer => l10n.stockReversalCustomerTitle,
        StockReturnKind.supplier => l10n.stockReversalSupplierTitle,
        StockReturnKind.correction => l10n.stockReversalCorrectionTitle,
      },
      submitLabel: l10n.stockReversalSubmit,
      submitKey: const ValueKey('stock-reversal-submit'),
      onDispose: draft.fields.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.submit(l10n, reversals, source.workspaceId),
      builder: draft.build,
    ),
  );
}

class _ReversalDraft {
  _ReversalDraft({
    required this.source,
    required this.allows,
    required this.kind,
    required this.places,
    required this.days,
    required this.format,
  }) : day = days.today,
       fields = FormControllers({'quantity': format.quantity(allows.remaining, grouped: false), 'note': ''});

  /// The question whether the goods are sent again, as the form's problems name it.
  static const _answer = 'again';

  final StockMovementRow source;
  final StockReversible allows;
  final StockReturnKind kind;
  final List<StockPlaceConfig> places;

  /// The days the goods can have come back on.
  final StockReturnDays days;

  /// The day the customer's goods came back: today until another is chosen; null while none can be read.
  DateTime? day;

  /// Why the typed day cannot be read or is not among [days].
  DateInputProblem? dayProblem;

  /// The member's format: what the quantity field is written and read in.
  final AppFormat format;
  String get locale => format.locale;
  final FormControllers fields;

  /// [quantity] of the goods with their unit.
  String _shown(AppLocalizations l10n, ExactQuantity quantity) =>
      stockQuantityText(l10n, quantity, format.shownQuantity(quantity), source.unit, word: stockUnitWord(l10n, source.unit));

  /// The quantity as it is typed.
  TextEditingController get _typed => fields['quantity'];

  /// One identity of each per form: the return, its line and the request, so a
  /// retry of the same submit answers once.
  final String returnId = newRequestId();
  final String lineId = newRequestId();
  final String requestId = newRequestId();
  String? place;

  /// The answer to whether the goods are sent again; null until one is chosen, for nothing is chosen in advance.
  bool? again;

  /// Whether the form asks what happens with the goods: their order still takes a delivery.
  bool get asksAgain => kind == StockReturnKind.customer && allows.mayGoAgain;

  /// Whether only a part of a line comes back whose pieces the order names, so that it cannot be sent again.
  bool get partOfWhole => allows.againWhole && (quantity ?? ExactQuantity.zero) < allows.quantity;

  /// Whether the buyer accepted some of what is left: only the others are sent again.
  bool get someAccepted => allows.againMost != null && allows.againMost! < allows.remaining;

  /// Whether more is to be sent again than the buyer left open.
  bool get tooMuchAgain => asksAgain && (again ?? false) && someAccepted && (quantity ?? ExactQuantity.zero) > allows.againMost!;

  /// How much of the goods may be sent again, because the buyer accepted the others. Of a line that is delivered whole only
  /// nothing goes again once the buyer accepted any of it.
  String _acceptedText(AppLocalizations l10n, ExactQuantity most) => switch (most > ExactQuantity.zero) {
    true => l10n.stockReversalAgainAccepted(_shown(l10n, most)),
    false when allows.againWhole => l10n.stockReversalAgainWholeAccepted,
    false => l10n.stockReversalAgainAllAccepted,
  };

  bool get needsPlace => kind != StockReturnKind.correction;

  ExactQuantity? get quantity => stockQuantityOrNull(fields.text('quantity'), locale: locale);

  FieldErrors validate(AppLocalizations l10n) {
    final q = quantity;
    return {
      if (needsPlace && place == null) 'place': l10n.stockRequiredPlace,
      if (day == null) 'day': _dayText(l10n),
      if (q == null || q <= ExactQuantity.zero) 'quantity': stockRefusalText(l10n, StockRefusal.quantityInvalid),
      if (q != null && q > allows.remaining) 'quantity': l10n.stockReversalMoreThanRemains(_shown(l10n, allows.remaining)),
      if (asksAgain && again == null) _answer: l10n.stockReversalAgainMissing,
      if (tooMuchAgain) _answer: _acceptedText(l10n, allows.againMost!),
    };
  }

  /// What is wrong with the day that was typed.
  String _dayText(AppLocalizations l10n) => switch (dayProblem) {
    DateInputProblem.outOfRange || null => l10n.stockReversalDayRange(format.date(days.first)),
    final problem => dateInputProblemText(l10n, problem),
  };

  Future<String?> submit(AppLocalizations l10n, StockReversals reversals, String workspaceId) async {
    return guardSave(
      domain: 'stock',
      message: 'goods were not reversed',
      requestId: requestId,
      action: () async {
        await reversals.makeReturn(
          workspaceId,
          returnId,
          kind,
          [
            (
              lineId: lineId,
              sourceMovementId: source.id,
              quantity: quantity!.text,
              locationId: needsPlace ? place : null,
              note: fields.text('note').trim(),
              again: again,
            ),
          ],
          requestId,
          occurredAt: kind == StockReturnKind.customer ? days.at(day!) : null,
        );
      },
      problem: (e) => _againRefusal(l10n, e) ?? stockProblemText(l10n, e),
    );
  }

  /// The words for a refusal that concerns sending the goods again; null for any other.
  String? _againRefusal(AppLocalizations l10n, Object error) => switch (GoodsAgainRefusal.of(error)) {
    GoodsAgainRefusal.closed when kind == StockReturnKind.correction => l10n.stockReversalAgainNotCorrected,
    GoodsAgainRefusal.closed => l10n.stockReversalAgainClosed,
    GoodsAgainRefusal.accepted => _acceptedText(l10n, GoodsAgainRefusal.mostOf(error)!),
    GoodsAgainRefusal.whole => l10n.stockReversalAgainWhole,
    GoodsAgainRefusal.noDelivery when again ?? false => l10n.stockReversalAgainNoDelivery,
    GoodsAgainRefusal.noDelivery || null => null,
  };

  /// The question whether the goods are sent again, with its two answers and what each means for the order.
  /// [onAnswered] follows each choice.
  List<Widget> _askAgain(BuildContext context, VoidCallback onAnswered) {
    final l10n = context.l10n;
    return [
      HelpRow(
        title: l10n.stockReversalAgainQuestion,
        topic: l10n.stockReversalAgainQuestion,
        anchor: MoneyHelpAnchor.moneyStockReversals,
        contentPadding: EdgeInsets.zero,
      ),
      AppRadioRows<bool?>(
        key: const ValueKey('stock-reversal-again'),
        selected: again,
        onSelected: (answer) {
          again = answer;
          onAnswered();
        },
        rows: [
          AppRadioRow(
            value: true,
            key: const ValueKey('stock-reversal-again-yes'),
            title: Text(l10n.stockReversalAgainYes),
            subtitle: Text(l10n.stockReversalAgainYesHint),
          ),
          AppRadioRow(
            value: false,
            key: const ValueKey('stock-reversal-again-no'),
            title: Text(l10n.stockReversalAgainNo),
            subtitle: Text(l10n.stockReversalAgainNoHint),
          ),
        ],
      ),
      // the problem of the answer says the same: then it stands there alone
      if (someAccepted && FormErrorsScope.maybeOf(context)?.errors[_answer] != _acceptedText(l10n, allows.againMost!))
        Text(_acceptedText(l10n, allows.againMost!), key: const ValueKey('stock-reversal-again-accepted')),
      // the quantity is typed above: what it means for the answer follows it
      ListenableBuilder(
        listenable: _typed,
        builder: (context, _) => partOfWhole
            ? Text(l10n.stockReversalAgainWhole, key: const ValueKey('stock-reversal-again-whole'))
            : const SizedBox.shrink(),
      ),
      const FieldProblem(fieldKey: _answer),
      const FormGap(),
    ];
  }

  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    final theme = Theme.of(context).textTheme.bodyMedium;
    final options = [for (final p in places) (p.id, stockPlaceCodeTitle(p))];
    return [
      Consumer(
        builder: (context, ref, _) {
          final words = stockPlaceWords(ref, l10n, source.workspaceId);
          return Text(
            key: const ValueKey('stock-reversal-source'),
            l10n.stockReversalSource(
              source.itemLabel,
              _shown(l10n, source.quantity),
              words[source.fromLocationId] ?? source.fromLocationCode,
              stockMovementTo(l10n, source, words),
            ),
            style: theme,
          );
        },
      ),
      const FormGap(),
      Text(
        key: const ValueKey('stock-reversal-remaining'),
        allows.fullyReversed
            ? l10n.stockReversalFully
            : l10n.stockReversalRemaining(_shown(l10n, allows.remaining), appFormatOf(context).shownQuantity(allows.reversed)),
        style: theme,
      ),
      const FormGap(),
      if (needsPlace) ...[
        StockPickField(
          keyName: 'place',
          label: kind == StockReturnKind.customer ? l10n.stockReversalBackTo : l10n.stockReversalLeavesFrom,
          value: place,
          options: options,
          onPicked: (v) {
            place = v;
            refresh();
          },
        ),
        const FormGap(),
      ],
      if (kind == StockReturnKind.customer) ...[
        AppDateField(
          key: const ValueKey('stock-reversal-day'),
          fieldKey: 'day',
          label: l10n.stockReversalDay,
          value: day,
          first: days.first,
          last: days.today,
          isRequired: true,
          onChanged: (read) {
            day = read.date;
            dayProblem = read.problem;
            refresh();
          },
        ),
        const FormGap(),
      ],
      StockQuantityField(
        key: const ValueKey('stock-reversal-quantity'),
        controller: _typed,
        fieldKey: 'quantity',
        label: l10n.stockMoveQuantity(stockUnitWord(l10n, source.unit)),
      ),
      const FormGap(),
      if (asksAgain)
        Builder(
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _askAgain(context, () {
              FormErrorsScope.maybeOf(context)?.onEdit(_answer);
              refresh();
            }),
          ),
        ),
      if (kind == StockReturnKind.customer && allows.acceptedByBuyer) ...[
        Text(_acceptedText(l10n, ExactQuantity.zero), key: const ValueKey('stock-reversal-again-accepted'), style: theme),
        const FormGap(),
      ],
      AppTextField(
        key: const ValueKey('stock-reversal-note'),
        controller: fields['note'],
        fieldKey: 'note',
        label: kind == StockReturnKind.customer ? l10n.stockReversalCondition : l10n.stockReversalNote,
      ),
      const FormGap(),
      Text(
        key: const ValueKey('stock-reversal-no-money'),
        l10n.stockReversalNoMoney,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ];
  }
}
