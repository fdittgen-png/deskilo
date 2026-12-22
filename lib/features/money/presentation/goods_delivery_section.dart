// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- "To deliver" on an issued invoice or an accepted quote, with goods deliveries on: each goods line with what is
// left of it, the deliveries made so far, and Deliver, which opens a sheet with a quantity per line still to deliver.
// The rules (what is left, what a typed delivery may send) are the domain's (goods_delivery.dart); the server decides
// again and its refusal is worded by the goods delivery's table (goods_delivery_refusal_words.dart).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart' show SameIntent;
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart' show ReadFailureBanner;
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../providers/goods_delivery_providers.dart';
import 'delivery_note_print.dart';

/// The goods of one document and its deliveries. Shown only when the document has goods lines; [canDeliver] offers
/// Deliver while something is left.
class GoodsDeliverySection extends ConsumerWidget {
  const GoodsDeliverySection({
    super.key,
    required this.workspaceId,
    required this.source,
    required this.sourceId,
    required this.lines,
    required this.canDeliver,
    this.sourceNumber = '',
    this.customer = (name: '', address: ''),
  });

  final String workspaceId;
  final GoodsDeliverySource source;
  final String sourceId;

  /// The document's goods lines (`goodsLinesOf`, `goodsLinesOfQuote`).
  final List<GoodsLine> lines;
  final bool canDeliver;

  /// The document's number or reference, and whom its goods go to: what a delivery note prints.
  final String sourceNumber;
  final ({String name, String address}) customer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goods = lines;
    if (goods.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final key = (workspaceId: workspaceId, source: source, sourceId: sourceId);
    final deliveries = ref.watch(goodsDeliveriesProvider(key));
    return Column(
      key: const ValueKey('goods-delivery'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.goodsToDeliverTitle,
                style: theme.textTheme.titleMedium,
              ),
            ),
            HelpDot(
              l10n.goodsToDeliverTitle,
              anchor: MoneyHelpAnchor.moneyGoodsDelivery,
            ),
          ],
        ),
        ...deliveries.when(
          loading: () => const [LinearProgressIndicator()],
          error: (e, _) => [
            ReadFailureBanner(
              error: e,
              refusal: knownRefusalText(l10n, e),
              onRetry: () => ref.invalidate(goodsDeliveriesProvider(key)),
            ),
          ],
          data: (made) {
            final rows = deliverableLines(goods, made);
            return [
              for (final line in rows)
                ListTile(
                  key: ValueKey('goods-line-${line.lineId}'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(line.label),
                  subtitle: Text(
                    line.done
                        ? l10n.goodsLineDone
                        : l10n.goodsLineLeft(line.left.text, line.ordered.text),
                  ),
                ),
              if (canDeliver && rows.any((l) => !l.done))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.tonalIcon(
                    key: const ValueKey('goods-deliver'),
                    icon: const Icon(Icons.local_shipping_outlined),
                    label: Text(l10n.goodsDeliverAction),
                    onPressed: () => _openSheet(context, ref, rows),
                  ),
                ),
              if (made.isNotEmpty) ...[
                const FormGap.small(),
                Text(
                  l10n.goodsDeliveriesTitle,
                  style: theme.textTheme.titleSmall,
                ),
                for (final d in made.reversed)
                  ListTile(
                    key: ValueKey('goods-delivery-${d.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.goodsDeliveryRow(
                        appFormatOf(context)
                            .dates(DateShape.date)
                            .format(d.deliveredAt),
                        d.lines.length,
                      ),
                    ),
                    // #4561 C3 — the note that goes with these goods
                    trailing: IconButton(
                      key: ValueKey('goods-delivery-note-${d.id}'),
                      tooltip: l10n.reportDocDeliveryNote,
                      icon: const Icon(Icons.print_outlined),
                      onPressed: () => DeliveryNotePrint(context, ref).show(
                        delivery: d,
                        goods: lines,
                        deliveries: made,
                        source: sourceNumber,
                        customer: customer,
                      ),
                    ),
                  ),
              ],
            ];
          },
        ),
      ],
    );
  }

  Future<void> _openSheet(
    BuildContext context,
    WidgetRef ref,
    List<DeliverableLine> rows,
  ) async {
    final open = [
      for (final r in rows)
        if (!r.done) r,
    ];
    final fields = FormControllers();
    // each field starts with what is left, selected so that typing replaces it; a line that stays is cleared
    for (final r in open) {
      fields[r.lineId].text = r.left.text;
      _selectAll(fields[r.lineId]);
    }
    final reached = <String>{};
    final intent = SameIntent();
    final key = (workspaceId: workspaceId, source: source, sourceId: sourceId);
    final l10n = context.l10n;
    Map<String, String> typed() => {
      for (final r in open) r.lineId: fields[r.lineId].text,
    };
    final done = await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.goodsDeliverSheetTitle,
        submitLabel: l10n.goodsDeliverAction,
        submitKey: const ValueKey('goods-deliver-submit'),
        onDispose: fields.dispose,
        validate: () =>
            _deliveryFieldErrors(l10n, open, checkDelivery(open, typed())),
        onSubmit: () async {
          final outcome = checkDelivery(open, typed());
          if (outcome.empty) return l10n.goodsDeliverNothing;
          if (!outcome.ok) return null; // the fields say it
          try {
            await ref
                .read(goodsDeliveryPortProvider)
                .deliver(
                  workspaceId,
                  source,
                  sourceId,
                  lines: outcome.lines,
                  requestId: intent.idFor(
                    deliveryLinesJson(outcome.lines).toString(),
                  ),
                );
            ref.invalidate(goodsDeliveriesProvider(key));
            return null;
          } on Object catch (e, st) {
            TraceLogger.instance.warn(
              'money',
              'a delivery was not made',
              error: e,
              stackTrace: st,
            );
            return knownRefusalText(l10n, e) ??
                l10n.goodsDeliveryRefusalNotDeliverable;
          }
        },
        builder: (context, refresh) => [
          for (final r in open) ...[
            AppTextField(
              key: ValueKey('goods-deliver-${r.lineId}'),
              controller: fields[r.lineId],
              fieldKey: r.lineId,
              label: '${r.label} · ${l10n.goodsDeliverQuantity}',
              helper: l10n.goodsLineLeft(r.left.text, r.ordered.text),
              // a tap places the cursor and so drops the selection: the first one into a field selects it again
              onTap: () {
                if (reached.add(r.lineId)) _selectAll(fields[r.lineId]);
              },
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
              ],
            ),
            const FormGap(),
          ],
        ],
      ),
    );
    if (done && context.mounted) {
      AppSnack.success(context, l10n.goodsDeliverDone);
    }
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
