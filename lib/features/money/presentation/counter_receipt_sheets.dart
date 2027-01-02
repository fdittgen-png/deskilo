// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 (CS2) -- the acts on a counter receipt, each its own form: a correction (a new receipt that credits the sale),
// money given back against a correction, goods taken back into stock against a correction, and the terminal's answer to
// a card authorization that was left open. Each sends under one request id per content, so a retry after a lost answer
// is answered by the act already made and never makes a second one; every bound the form checks is checked again by
// the server.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_book.dart';
import '../domain/till_quantity.dart';
import 'till_text.dart';
import 'widgets/purchase_labels.dart';

/// One request id per content of a form: the same content again (a retry) goes under the same id.
class _RequestIds {
  final Map<String, String> _ids = {};

  String of(String content) => _ids[content] ??= newRequestId();
}

/// Runs [act]; null when it went through, the refusal in words otherwise.
Future<String?> _run(AppLocalizations l10n, String what, Future<void> Function() act) async {
  try {
    await act();
    return null;
  } on Object catch (e, st) {
    TraceLogger.instance.error('money', 'counter $what refused', error: e, stackTrace: st);
    return tillProblemText(l10n, e);
  }
}

const _reasonField = 'reason';
const _amountField = 'amount';
const _refField = 'ref';

final _quantityChars = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];

String? _quantityError(AppLocalizations l10n, String typed, String left) => switch (counterQuantityCheck(typed, left)) {
  CounterQuantityCheck.invalid => l10n.counterSaleQuantityInvalid,
  CounterQuantityCheck.beyond => l10n.counterSaleAtMost(left),
  _ => null,
};

/// The lines of a correction or a return as typed: the ones with a quantity, each exact.
List<CounterBookQuantity> _typed(FormControllers fields, Iterable<CounterBookLine> lines) => [
  for (final l in lines)
    if (fields[l.id].text.trim().isNotEmpty) CounterBookQuantity(lineId: l.id, quantity: tillQuantityOf(fields[l.id].text) ?? fields[l.id].text.trim()),
];

/// A correction of [sale]: per line, the quantity to credit (never above what is left of it), and the reason. Answers
/// the number of the correction issued, or null when the sheet was closed.
Future<String?> showCounterCorrectSheet(
  BuildContext context, {
  required CounterBook book,
  required CounterBookReceipt sale,
  required Future<String> Function(String requestId, List<CounterBookQuantity> lines, String reason) correct,
}) async {
  final l10n = context.l10n;
  final open = [for (final l in sale.lines) if (counterQuantityUnits(book.leftOf(l)) > 0) l];
  final fields = FormControllers({for (final l in open) l.id: '', _reasonField: ''});
  final ids = _RequestIds();
  String? number;
  final done = await showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.counterSaleCorrectTitle(sale.number),
      submitLabel: l10n.counterSaleCorrectSubmit,
      submitKey: const ValueKey('counter-correct-submit'),
      onDispose: fields.dispose,
      validate: () => {
        for (final l in open)
          l.id: ?_quantityError(l10n, fields[l.id].text, book.leftOf(l)),
      },
      onSubmit: () async {
        final lines = _typed(fields, open);
        if (lines.isEmpty) return l10n.counterSaleCorrectNothing;
        final reason = fields[_reasonField].text.trim();
        final content = '${[for (final l in lines) '${l.lineId}:${l.quantity}'].join(',')}|$reason';
        return _run(l10n, 'correction', () async => number = await correct(ids.of(content), lines, reason));
      },
      builder: (context, refresh) => [
        Text(l10n.counterSaleCorrectHint),
        const FormGap(),
        for (final l in open) ...[
          AppTextField(
            key: ValueKey('counter-correct-qty-${l.id}'),
            controller: fields[l.id],
            fieldKey: l.id,
            label: l10n.counterSaleCorrectLineLabel(l.label, quantityTextInUnit(l10n, appFormatOf(context), book.leftOf(l), l.unit)),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: _quantityChars,
          ),
          const FormGap(),
        ],
        AppTextField(key: const ValueKey('counter-correct-reason'), controller: fields[_reasonField], label: l10n.counterSaleCorrectReason, maxLength: counterReasonMaxLength),
      ],
    ),
  );
  return done ? number : null;
}

/// Money given back against [correction]: an amount (never above what it still credits), in cash or another way.
/// #4820 -- [paidByCard]: the sale was paid by card, so the money goes back on the terminal and is recorded as Other.
/// [vouchers]: a meal voucher paid a part of the sale, so each way gets back at most what it paid; the amount is filled in.
Future<bool> showCounterRefundSheet(
  BuildContext context, {
  required CounterBookReceipt correction,
  required Future<void> Function(String requestId, CounterRefundPart part) refund,
  String? tillId,
  bool paidByCard = false,
  ({int voucher, int otherwise})? vouchers,
}) {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final money = format.moneyIn(correction.currency);
  final ids = _RequestIds();
  var kind = (vouchers?.voucher ?? 0) > 0
      ? TenderKind.mealVoucher
      : paidByCard
      ? TenderKind.other
      : TenderKind.cash;
  int left() => switch (vouchers) {
    null => correction.refundLeftMinor,
    final v => kind == TenderKind.mealVoucher ? v.voucher : v.otherwise,
  };
  String proposed() => vouchers == null || left() == 0 ? '' : amountInputText(left(), currency: correction.currency, locale: format.locale);
  final fields = FormControllers({_amountField: proposed()});
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.counterSaleRefundTitle(correction.number),
      submitLabel: l10n.counterSaleRefundSubmit,
      submitKey: const ValueKey('counter-refund-submit'),
      onDispose: fields.dispose,
      validate: () => switch (counterRefundCheck(format.parseMinor(fields[_amountField].text), left())) {
        CounterRefundCheck.invalid => {_amountField: l10n.counterSaleRefundInvalid},
        CounterRefundCheck.beyond => {_amountField: l10n.counterSaleAtMost(money.formatMinor(left()))},
        CounterRefundCheck.ok => const {},
      },
      onSubmit: () {
        final part = CounterRefundPart(kind: kind.wire, amountMinor: format.parseMinor(fields[_amountField].text)!, tillId: kind == TenderKind.cash ? tillId : null);
        return _run(l10n, 'refund', () => refund(ids.of('${part.kind}:${part.amountMinor}'), part));
      },
      builder: (context, refresh) => [
        Text(l10n.counterSaleRefunded(money.formatMinor(correction.refundedMinor), money.formatMinor(correction.totalMinor))),
        if (vouchers case final v?) ...[
          const FormGap.small(),
          Text(l10n.counterSaleRefundVoucherHint(money.formatMinor(v.voucher), money.formatMinor(v.otherwise)), key: const ValueKey('counter-refund-voucher-hint')),
        ],
        if (paidByCard) ...[
          const FormGap.small(),
          Text(l10n.counterSaleRefundCardHint, key: const ValueKey('counter-refund-card-hint')),
        ],
        const FormGap(),
        AppChoiceChips<TenderKind>(
          key: const ValueKey('counter-refund-kind'),
          choices: [
            if (vouchers != null)
              AppChoice(value: TenderKind.mealVoucher, label: l10n.counterSaleTenderMealVoucher, key: const ValueKey('counter-refund-kind-voucher')),
            AppChoice(value: TenderKind.cash, label: l10n.counterSaleTenderCash, key: const ValueKey('counter-refund-kind-cash')),
            AppChoice(value: TenderKind.other, label: l10n.counterSaleTenderOther, key: const ValueKey('counter-refund-kind-other')),
          ],
          selected: kind,
          onSelected: (v) {
            kind = v;
            if (vouchers != null) fields[_amountField].text = proposed();
            refresh();
          },
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('counter-refund-amount'),
          controller: fields[_amountField],
          fieldKey: _amountField,
          label: l10n.counterSaleRefundAmount(money.formatMinor(left())),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: _quantityChars,
        ),
      ],
    ),
  );
}

/// Goods of [correction] taken back into stock: per goods line, the quantity (never above what it still credits). A line
/// of [sale] that sold pieces (#4372) is taken back by the tags of the pieces that came back: one chip per piece sold.
Future<bool> showCounterReturnSheet(
  BuildContext context, {
  required CounterBookReceipt correction,
  CounterBookReceipt? sale,
  required Future<void> Function(String requestId, List<CounterBookQuantity> lines) takeBack,
}) {
  final l10n = context.l10n;
  final open = [for (final l in correction.lines) if (l.goods && counterQuantityUnits(correction.returnLeft(l)) > 0) l];
  final pieces = {for (final l in open) l.id: _soldPieces(sale, l)};
  final typed = [for (final l in open) if (pieces[l.id]!.isEmpty) l];
  final ticked = {for (final l in open) if (pieces[l.id]!.isNotEmpty) l.id: <String>{}};
  final fields = FormControllers({for (final l in typed) l.id: ''});
  final ids = _RequestIds();
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.counterSaleReturnTitle(correction.number),
      submitLabel: l10n.counterSaleReturnSubmit,
      submitKey: const ValueKey('counter-return-submit'),
      onDispose: fields.dispose,
      validate: () => {
        for (final l in typed)
          l.id: ?_quantityError(l10n, fields[l.id].text, correction.returnLeft(l)),
      },
      onSubmit: () {
        final lines = [..._typed(fields, typed), ..._tickedLines(ticked)];
        if (lines.isEmpty) return Future.value(l10n.counterSaleCorrectNothing);
        return _run(l10n, 'return', () => takeBack(ids.of([for (final l in lines) '${l.lineId}:${l.quantity}:${l.pieces.join('+')}'].join(',')), lines));
      },
      builder: (context, refresh) => [
        for (final l in open) ...[
          if (ticked[l.id] case final chosen?)
            _ReturnPieces(
              key: ValueKey('counter-return-line-${l.id}'),
              line: l,
              left: correction.returnLeft(l),
              pieces: pieces[l.id]!,
              chosen: chosen,
              onChanged: refresh,
            )
          else
            AppTextField(
              key: ValueKey('counter-return-qty-${l.id}'),
              controller: fields[l.id],
              fieldKey: l.id,
              label: l10n.counterSaleReturnLineLabel(l.label, quantityTextInUnit(l10n, appFormatOf(context), correction.returnLeft(l), l.unit)),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: _quantityChars,
            ),
          const FormGap(),
        ],
      ],
    ),
  );
}

/// #4372 -- the tags of the pieces the sale line [l] credits sold; empty for a line that sold none.
List<String> _soldPieces(CounterBookReceipt? sale, CounterBookLine l) =>
    [for (final o in sale?.lines ?? const <CounterBookLine>[]) if (o.id == l.correctsLineId) ...o.pieces];

/// #4372 -- the lines taken back by their ticked pieces: as many as ticked, each piece by its tag.
List<CounterBookQuantity> _tickedLines(Map<String, Set<String>> ticked) => [
  for (final e in ticked.entries)
    if (e.value.isNotEmpty) CounterBookQuantity(lineId: e.key, quantity: '${e.value.length}', pieces: [...e.value]),
];

/// #4372 -- a line of pieces in the return sheet: its words and a chip per piece sold, ticked when it came back.
class _ReturnPieces extends StatelessWidget {
  const _ReturnPieces({super.key, required this.line, required this.left, required this.pieces, required this.chosen, required this.onChanged});

  final CounterBookLine line;
  final String left;
  final List<String> pieces;
  final Set<String> chosen;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(context.l10n.counterSaleReturnPiecesLabel(line.label, left)),
      const SizedBox(height: AppSpacing.xs),
      AppFilterChips<String>(
        key: ValueKey('counter-return-pieces-${line.id}'),
        choices: [for (final t in pieces) AppChoice(value: t, label: t, key: ValueKey('counter-return-piece-$t'))],
        selected: chosen,
        onToggled: (t) {
          if (!chosen.remove(t)) chosen.add(t);
          onChanged();
        },
      ),
    ],
  );
}

/// The terminal's answer to [tender], read from its journal by the tender's reference: accepted or declined, and,
/// while no answer was recorded at all, none. The reference the terminal printed is kept beside it.
Future<bool> showCounterTenderAnswerSheet(
  BuildContext context, {
  required CounterBookTender tender,
  required String currency,
  required Future<void> Function(String requestId, String outcome, String providerRef) resolve,
}) {
  final l10n = context.l10n;
  final money = appFormatOf(context).moneyIn(currency);
  final fields = FormControllers({_refField: ''});
  final ids = _RequestIds();
  var outcome = 'accepted';
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.counterSaleRecordAnswer,
      submitLabel: l10n.counterSaleRecordAnswer,
      submitKey: const ValueKey('counter-answer-submit'),
      onDispose: fields.dispose,
      onSubmit: () {
        final reference = fields[_refField].text.trim();
        return _run(l10n, 'tender answer', () => resolve(ids.of('$outcome|$reference'), outcome, reference));
      },
      builder: (context, refresh) => [
        Text(l10n.counterSaleCardAskedTitle(money.formatMinor(tender.amountMinor))),
        Text(l10n.counterSaleReference(tender.providerKey)),
        const FormGap(),
        AppChoiceChips<String>(
          key: const ValueKey('counter-answer-outcome'),
          choices: [
            AppChoice(value: 'accepted', label: l10n.counterSaleCardAccepted, key: const ValueKey('counter-answer-accepted')),
            AppChoice(value: 'refused', label: l10n.counterSaleCardRefused, key: const ValueKey('counter-answer-refused')),
            if (tender.tenderState == TenderState.requested) AppChoice(value: TenderState.unknown.wire, label: l10n.counterSaleCardNoAnswer, key: const ValueKey('counter-answer-unknown')),
          ],
          selected: outcome,
          onSelected: (v) {
            outcome = v;
            refresh();
          },
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('counter-answer-ref'),
          controller: fields[_refField],
          label: l10n.counterSaleAnswerRefLabel,
          helper: l10n.counterSaleAnswerRefHint,
          maxLength: counterReasonMaxLength,
        ),
      ],
    ),
  );
}
