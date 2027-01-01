// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- "To deliver" on an issued invoice or an accepted quote, with goods deliveries on: each goods line with what is
// left of it, the deliveries made so far, and Deliver, which opens the sheet (goods_delivery_sheet.dart).
// What is left is the domain's rule (goods_delivery.dart); whether a line of an order may leave in parts is the server's
// word (order_delivery.dart).
import 'dart:async' show unawaited;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/async_read_body.dart' show ReadFailureBanner;
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/document_handover.dart' show HandoverAddress;
import '../domain/order_delivery.dart';
import '../providers/goods_delivery_providers.dart';
import 'delivered_goods_words.dart';
import 'delivered_unit_codes.dart';
import 'delivery_note_print.dart';
import 'delivery_tracking_sheet.dart';
import 'goods_back_seam.dart';
import 'goods_delivery_row.dart';
import 'goods_delivery_sheet.dart';
import 'orders/partial_delivery_field.dart' show partialDeliverySourceText;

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
    this.customer = _nobody,
    this.delivery,
    this.destinations = const {},
    this.customerCodes = const {},
    this.canTrack = false,
    this.rows,
  });

  /// Where the page finds the row of a delivery that something else on it names; null on a page that names none.
  final DeliveryRows? rows;

  final String workspaceId;
  final GoodsDeliverySource source;
  final String sourceId;

  /// The document's goods lines (`goodsLinesOf`, `goodsLinesOfQuote`).
  final List<GoodsLine> lines;
  final bool canDeliver;

  /// The document's number or reference, and whom its goods go to: what a delivery note prints.
  final String sourceNumber;

  /// Asked when a note is printed, so that it names the true customer whatever the page shows; null prints nothing.
  final Future<({String name, String address})?> Function() customer;

  /// Whom the goods go to where the document names nobody.
  static Future<({String name, String address})?> _nobody() async => (name: '', address: '');

  /// What the server says of an order's delivery: which lines may leave in parts. Null for an invoice and a quote, whose
  /// lines always may.
  final OrderDelivery? delivery;

  /// The address each line goes to (`lineDestinations`); empty where the document says none or does not know them.
  final Map<String, HandoverAddress> destinations;

  /// What the customer calls the articles of the lines, by line id, for the printed note; empty where the document names no
  /// such codes.
  final Map<String, String> customerCodes;

  /// Whether the person may say who carries a delivery: the order's right.
  final bool canTrack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goods = lines;
    if (goods.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final key = (workspaceId: workspaceId, source: source, sourceId: sourceId);
    final deliveries = ref.watch(goodsDeliveriesProvider(key));
    // what was credited before it left is not left to deliver: read beside the deliveries
    final credited = ref.watch(goodsDeliveryFactsProvider(key)).settled?.credited ?? const {};
    final title = _title(l10n, deliveries.value, credited);
    return Column(
      key: const ValueKey('goods-delivery'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.titleMedium,
              ),
            ),
            HelpDot(
              title,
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
            final rows = deliverableLines(goods, made, credited);
            return [
              if (deliveries.isLoading) const LinearProgressIndicator(key: ValueKey('goods-delivery-refreshing')),
              for (final line in rows)
                ListTile(
                  key: ValueKey('goods-line-${line.lineId}'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(line.label),
                  subtitle: Text(_standing(l10n, line)),
                ),
              // a state this app does not know may forbid a delivery: it is said, and Deliver is not offered
              if (_stateUnknown)
                Text(
                  l10n.orderDeliveryUnknown(delivery?.stateWord ?? ''),
                  key: const ValueKey('goods-delivery-state-unknown'),
                ),
              if (canDeliver && !_stateUnknown && rows.any((l) => !l.done))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.tonalIcon(
                    key: const ValueKey('goods-deliver'),
                    icon: const Icon(Icons.local_shipping_outlined),
                    label: Text(l10n.goodsDeliverAction),
                    // rests while the deliveries are read again: what is left may have changed
                    onPressed: deliveries.isCurrent ? () => _deliver(context, rows) : null,
                  ),
                ),
              if (made.isNotEmpty) ..._deliveryRows(context, ref, made),
            ];
          },
        ),
      ],
    );
  }

  /// The deliveries [made], the last one first: each with what left on it, its note and who carries it.
  List<Widget> _deliveryRows(BuildContext context, WidgetRef ref, List<GoodsDelivery> made) {
    final l10n = context.l10n;
    final key = (workspaceId: workspaceId, source: source, sourceId: sourceId);
    final facts = ref.watch(goodsDeliveryFactsProvider(key));
    return [
      const FormGap.small(),
      Text(
        l10n.goodsDeliveriesTitle,
        style: Theme.of(context).textTheme.titleSmall,
      ),
      // a record that cannot say which lots left says that, not that there were none
      if (facts case AsyncValue(hasError: true, :final error?))
        ReadFailureBanner(
          error: error,
          refusal: knownRefusalText(l10n, error),
          onRetry: () => ref.invalidate(goodsDeliveryFactsProvider(key)),
        ),
      for (final d in made.reversed)
        GoodsDeliveryRow(
          key: ValueKey('goods-delivery-${d.id}'),
          delivery: d,
          tracked: _trackedOf(context, l10n, facts.value, d.id),
          below: [
            ...deliveredUnitCodes(facts.value, d.id, lines),
            if (d.movements.isNotEmpty)
              if (ref.watch(goodsBackSeamProvider) case final seam? when seam.offered(ref))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: ValueKey('goods-delivery-back-${d.id}'),
                    icon: const Icon(Icons.assignment_return_outlined),
                    label: Text(l10n.goodsBackAction),
                    onPressed: () => _takeBack(context, ref, seam, d),
                  ),
                ),
          ],
          focusNode: rows?.nodeOf(d.id),
          onTrack: canTrack ? () => _track(context, d) : null,
          // #4561 C3 — the note that goes with these goods
          onPrint: () async {
            final to = await customer();
            if (to == null || !context.mounted) return;
            await DeliveryNotePrint(context, ref).show(
              delivery: d,
              goods: (lines: lines, customerCodes: customerCodes),
              deliveries: made,
              source: sourceNumber,
              customer: to,
              facts: () => ref.read(goodsDeliveryPortProvider).facts(workspaceId, source, sourceId),
            );
          },
        ),
    ];
  }

  /// What [facts] say left on the delivery [deliveryId], each line by its name; nothing while they are not read.
  List<String> _trackedOf(BuildContext context, AppLocalizations l10n, DeliveryFacts? facts, String deliveryId) {
    if (facts == null) return const [];
    final format = appFormatOf(context);
    final words = deliveredGoodsWords(l10n, (
      date: format.dates(DateShape.date).format,
      quantity: format.quantity,
    ), facts, deliveryId);
    return [
      for (final line in lines)
        if (words[line.lineId] case final left?) '${line.label} · $left',
    ];
  }

  /// What the section is called: "Delivered" once the deliveries [made] took everything, else "To deliver", also while they
  /// are not read.
  String _title(AppLocalizations l10n, List<GoodsDelivery>? made, Map<String, ExactQuantity> credited) =>
      made != null && deliverableLines(lines, made, credited).every((l) => l.done) ? l10n.goodsDeliveredTitle : l10n.goodsToDeliverTitle;

  /// Whether the server says a state of the delivery that this app does not know.
  bool get _stateUnknown => delivery?.state == OrderDeliveryState.unknown;

  /// What is left of [line], and, while something is, that no part of it leaves and which level says so; on a line of its
  /// own how much was credited before it left, and how much came back and is sent again.
  String _standing(AppLocalizations l10n, DeliverableLine line) {
    final credited = line.credited > ExactQuantity.zero;
    if (line.done && !credited) return l10n.goodsLineDone;
    final left = l10n.goodsLineLeft(line.left.text, line.ordered.text);
    final standing = switch (delivery?.line(line.lineId)?.partial) {
      final partial? when !partial.allowed =>
        '$left · ${l10n.goodsLineWhole(partialDeliverySourceText(l10n, partial))}',
      _ => left,
    };
    return [
      standing,
      if (credited) l10n.goodsLineCredited(line.credited.text),
      if (line.openAgain > ExactQuantity.zero) l10n.goodsLineAgain(line.openAgain.text),
    ].join('\n');
  }

  /// Opens the delivery sheet over the lines still to deliver.
  Future<void> _deliver(BuildContext context, List<DeliverableLine> rows) async {
    await showGoodsDeliverySheet(
      context,
      document: (workspaceId: workspaceId, source: source, sourceId: sourceId),
      open: [
        for (final r in rows)
          if (!r.done) r,
      ],
      delivery: delivery,
      destinations: destinations,
    );
  }

  /// Takes goods of [made] back; what is open is read again once some came back.
  Future<void> _takeBack(BuildContext context, WidgetRef ref, GoodsBackSeam seam, GoodsDelivery made) async {
    if (!await seam.takeBack(context, ref, workspaceId: workspaceId, movementIds: made.movements) || !context.mounted) return;
    unawaited(savedTo(ref, const ['goods_deliveries', 'stock_movements']));
  }

  /// Opens the sheet that says who carries [made] and its code.
  Future<void> _track(BuildContext context, GoodsDelivery made) async {
    await showDeliveryTrackingSheet(
      context,
      document: (workspaceId: workspaceId, source: source, sourceId: sourceId),
      delivery: made,
    );
  }
}
