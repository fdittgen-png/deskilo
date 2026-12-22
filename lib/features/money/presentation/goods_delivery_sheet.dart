// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery sheet: a quantity per goods line still to deliver, each starting with what is left. A line of an order that
// may not leave in parts is filled and locked, and says why; when only that line is stopped, and not the whole order, it
// may be left for a later delivery. The rules of a typed quantity are the domain's (goods_delivery.dart); the server
// decides again and its refusal is worded by the goods delivery's table (goods_delivery_refusal_words.dart).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ids/request_id.dart' show SameIntent;
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/order_delivery.dart';
import '../providers/goods_delivery_providers.dart';
import 'orders/partial_delivery_field.dart' show partialDeliverySourceText;

/// The document goods are delivered from.
typedef DeliveredDocument = ({String workspaceId, GoodsDeliverySource source, String sourceId});

/// Opens the sheet over the lines [open] of [document]; [delivery] is what the server says of an order's lines (null for an
/// invoice and a quote).
Future<void> showGoodsDeliverySheet(
  BuildContext context, {
  required DeliveredDocument document,
  required List<DeliverableLine> open,
  required OrderDelivery? delivery,
}) async {
  final l10n = context.l10n;
  final form = _DeliveryForm(open, delivery);
  final done = await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.goodsDeliverSheetTitle,
      submitLabel: l10n.goodsDeliverAction,
      submitKey: const ValueKey('goods-deliver-submit'),
      onDispose: form.fields.dispose,
      validate: () => _deliveryFieldErrors(l10n, open, form.outcome),
      onSubmit: () => form.submit(ref, l10n, document),
      builder: (context, refresh) => [for (final line in open) ...form.lineFields(l10n, line, refresh)],
    ),
  );
  if (done && context.mounted) AppSnack.success(context, l10n.goodsDeliverDone);
}

/// The state of one open sheet: a quantity per line, and the stopped lines left for a later delivery.
class _DeliveryForm {
  _DeliveryForm(this.open, this.delivery) {
    // each field starts with what is left, selected so that typing replaces it; a line that stays is cleared
    for (final r in open) {
      fields[r.lineId].text = r.left.text;
      _selectAll(fields[r.lineId]);
    }
  }

  final List<DeliverableLine> open;
  final OrderDelivery? delivery;
  final fields = FormControllers();
  final _reached = <String>{};
  final _later = <String>{};
  final _intent = SameIntent();

  /// What the sheet would send, or each line's problem.
  DeliveryDraftOutcome get outcome => checkDelivery(open, {
    for (final r in open) r.lineId: _later.contains(r.lineId) ? '' : fields[r.lineId].text,
  });

  /// Sends the delivery; null when it was made, else the sentence to show.
  Future<String?> submit(WidgetRef ref, AppLocalizations l10n, DeliveredDocument document) async {
    final typed = outcome;
    if (typed.empty) return l10n.goodsDeliverNothing;
    if (!typed.ok) return null; // the fields say it
    try {
      await ref
          .read(goodsDeliveryPortProvider)
          .deliver(
            document.workspaceId,
            document.source,
            document.sourceId,
            lines: typed.lines,
            requestId: _intent.idFor(deliveryLinesJson(typed.lines).toString()),
          );
      ref.invalidate(goodsDeliveriesProvider(document));
      return null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'a delivery was not made', error: e, stackTrace: st);
      return knownRefusalText(l10n, e) ?? l10n.goodsDeliveryRefusalNotDeliverable;
    }
  }

  /// The quantity of [r], locked when no part of the line may leave, with the choice to leave it for later when the rest
  /// of the order may go without it.
  List<Widget> lineFields(AppLocalizations l10n, DeliverableLine r, VoidCallback refresh) {
    final stopped = switch (delivery?.line(r.lineId)) {
      final line? when !line.partial.allowed => line,
      _ => null,
    };
    final left = l10n.goodsLineLeft(r.left.text, r.ordered.text);
    return [
      if (stopped != null && !stopped.together && open.length > 1)
        AppCheckbox(
          key: ValueKey('goods-deliver-now-${r.lineId}'),
          title: l10n.goodsDeliverLineNow(r.label),
          value: !_later.contains(r.lineId),
          onChanged: (now) {
            now ? _later.remove(r.lineId) : _later.add(r.lineId);
            refresh();
          },
        ),
      if (!_later.contains(r.lineId)) ...[
        AppTextField(
          key: ValueKey('goods-deliver-${r.lineId}'),
          controller: fields[r.lineId],
          fieldKey: r.lineId,
          label: '${r.label} · ${l10n.goodsDeliverQuantity}',
          helper: stopped == null
              ? left
              : '$left · ${l10n.goodsLineWhole(partialDeliverySourceText(l10n, stopped.partial.source))}',
          readOnly: stopped != null,
          // a tap places the cursor and so drops the selection: the first one into a field selects it again
          onTap: () {
            if (_reached.add(r.lineId)) _selectAll(fields[r.lineId]);
          },
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        ),
        const FormGap(),
      ],
    ];
  }
}

/// Selects the whole text of [field].
void _selectAll(TextEditingController field) =>
    field.selection = TextSelection(baseOffset: 0, extentOffset: field.text.length);

/// Each line's problem as words under its own field.
Map<String, String> _deliveryFieldErrors(
  AppLocalizations l10n,
  List<DeliverableLine> lines,
  DeliveryDraftOutcome outcome,
) => {
  for (final MapEntry(:key, :value) in outcome.problems.entries)
    key: switch (value) {
      DeliveryLineProblem.malformed => l10n.goodsDeliverMalformed,
      DeliveryLineProblem.negative => l10n.goodsDeliverNegative,
      DeliveryLineProblem.moreThanLeft => l10n.goodsDeliverMoreThanLeft(
        lines.firstWhere((l) => l.lineId == key).left.text,
      ),
    },
};
