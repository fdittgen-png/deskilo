// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the parts of an order's page, on the quote page's anatomy:
// who and how much with the state said once (the summary), what is ordered (the
// lines) and the revisions. A confirmed revision is shown as it was frozen; a
// draft shows no amount, they are worked out when it is confirmed.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/customer_order.dart';
import '../../domain/order_next_step.dart';
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import '../order_print.dart';
import '../payment_method_labels.dart';
import '../quotes/document_vat_lines.dart';
import '../quotes/quote_text.dart';
import '../standalone/line_facts.dart';
import '../standalone/line_pricing.dart' show savedLinePriceFacts;
import '../widgets/document_handover_lines.dart';
import '../widgets/goods_abroad_notice.dart';
import 'close_rest_sheet.dart';
import 'order_contact_field.dart' show orderContactLine, shownOrderContact;
import 'order_dates_parts.dart';
import 'order_text.dart';

/// Who ordered, how much it comes to once confirmed, and where it stands: the
/// state is said here and nowhere else on the page.
class OrderSummaryCard extends ConsumerWidget {
  const OrderSummaryCard({
    super.key,
    required this.workspaceId,
    required this.order,
    required this.deliveriesOn,
    required this.mayAct,
    this.customer,
  });

  /// The business whose document it is.
  final String workspaceId;

  /// Whether goods leave on deliveries, so that the card says how much left.
  final bool deliveriesOn;

  /// Whether the person finds the next step as a button; else the card says it and who may take it.
  final bool mayAct;

  final CustomerOrder order;

  /// The customer's name, once the customers are read.
  final String? customer;

  /// The amounts: the shown revision's, or, while an amendment is written, those of the revision in force by its name.
  List<Widget> _total(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final shown = order.shown;
    return [
      if (order.amendment != null && shown!.missing.isNotEmpty)
        Text(l10n.draftTotalOpen, key: const ValueKey('order-total-open')),
      if (order.saidTotals case final totals?)
        Text(
          order.amendment == null
              ? quoteAmount(context, totals)
              : revisionTotalText(context, order.current!.revision, totals),
          key: const ValueKey('order-total'),
          style: theme.textTheme.headlineMedium?.emphasised.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        )
      else if (shown?.missing.isNotEmpty ?? false)
        Text(l10n.draftTotalOpen, key: const ValueKey('order-total-open')),
    ];
  }

  /// Which revision is a draft and which is in force, and what the draft comes to (before VAT where the business
  /// [chargesVat]); nothing while no amendment is written.
  List<Widget> _amended(BuildContext context, TextStyle quiet, {required bool chargesVat}) {
    final l10n = context.l10n;
    return [
      if (order.amendment case final next?) ...[
        Text(
          l10n.salesAmendedOrder('${next.revision}', '${order.current!.revision}'),
          key: const ValueKey('order-amendment'),
        ),
        if (next.missing.isEmpty)
          Text(
            draftNetText(context, next.lines, chargesVat: chargesVat),
            key: const ValueKey('order-amendment-net'),
            style: quiet,
          ),
      ],
    ];
  }

  /// The next step and who may take it, for a person who finds no button for it.
  Widget? _nextByOthers(BuildContext context, TextStyle quiet) {
    final step = orderSteps(order, deliveriesOn: deliveriesOn).where((s) => s.writes).firstOrNull;
    if (mayAct || step == null) return null;
    final l10n = context.l10n;
    return Text(
      l10n.salesNextStepByOthers(orderStepLabel(l10n, order, step, deliveriesOn: deliveriesOn)),
      key: const ValueKey('order-next-by-others'),
      style: quiet,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final quiet = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final shown = order.shown;
    return KitCard(
      key: const ValueKey('order-summary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          if (orderStandingText(context, order, deliveriesOn: deliveriesOn) case final standing?)
            Text(standing, key: const ValueKey('order-standing'), style: theme.textTheme.titleMedium),
          if (customer case final name?)
            Text(name, key: const ValueKey('order-customer'), style: theme.textTheme.titleSmall),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ..._total(context),
              orderStatusChip(l10n, order, format: appFormatOf(context), key: const ValueKey('order-status')),
              // whether its invoice was paid, read from the invoice; nothing before there is one
              ?orderPaymentChip(context, order, key: const ValueKey('order-payment')),
            ],
          ),
          if (order.saidTotals case final totals?) DocumentVatLines(totals: totals),
          ..._amended(context, quiet, chargesVat: ref.watch(businessChargesVatProvider)),
          ?_nextByOthers(context, quiet),
          if (shown != null) ...[
            Text(l10n.orderOrderedOnLine(quoteDate(context, shown.orderedOn)), style: quiet),
            if (shown.requestedOn case final day?)
              Text(l10n.orderWantedBy(quoteDate(context, day)), key: const ValueKey('order-wanted-by'), style: quiet),
            if (shown.buyerReference.isNotEmpty) Text(l10n.quoteReferenceLine(shown.buyerReference), style: quiet),
            // the currency every price of the order is in, as the server states it
            if (shown.currency case final currency?)
              Text(l10n.orderCurrencyLine(currency), key: const ValueKey('order-currency'), style: quiet),
            // how the order will be paid, as the revision shown says it
            if (shown.header.paymentMethod case final method?)
              Text(
                l10n.orderPaymentMethodLine(paymentMethodLabel(l10n, method)),
                key: const ValueKey('order-payment-method'),
                style: quiet,
              ),
            // the discount on the whole order, which its lines' prices already carry
            if (shown.header.discountRate case final percent?)
              Text(
                l10n.orderDiscountLine(appFormatOf(context).ratePercent(percent)),
                key: const ValueKey('order-discount'),
                style: quiet,
              ),
            // the person to talk to at the customer, as the revision shown copied them
            if (shownOrderContact(ref, shown.header.contact) case final contact?)
              Text(
                orderContactLine(l10n, contact),
                key: const ValueKey('order-contact'),
                style: quiet,
              ),
            // how the goods change hands and where they go, as the revision shown says it
            DocumentHandoverLines(
              subjectId: order.subjectId,
              handover: shown.header.handover,
              lines: shown.lines,
              style: quiet,
            ),
            GoodsAbroadNotice(
              document: (workspaceId: workspaceId, subjectId: order.subjectId, isOrder: true, id: order.id),
              answer: shown.goodsAbroad,
            ),
          ],
          // #4623 SO2 -- the quote it was made from, one tap away
          if ((order.originQuoteId, order.originQuoteReference) case (final quoteId?, final reference?))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('order-from-quote'),
                onPressed: () => context.go(Routes.moneyQuote(quoteId)),
                child: Text(l10n.orderFromQuote(reference)),
              ),
            ),
          // a return order names the order it takes goods back from, one tap away; a project order its project
          if ((order.returnsOrderId, order.returnsOrderReference) case (final returnedId?, final reference?))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('order-returns'),
                onPressed: () => context.go(Routes.moneyOrder(returnedId)),
                child: Text(l10n.orderReturnsLine(reference)),
              ),
            ),
          if (order.projectTitle case final title?)
            Text(l10n.orderProjectLine(title), key: const ValueKey('order-project'), style: quiet),
          if (order.status == OrderStatus.cancelled && order.cancelReason.isNotEmpty)
            Text(
              l10n.orderCancelledBecause(order.cancelReason),
              key: const ValueKey('order-cancel-reason'),
              style: quiet,
            ),
          // how the order ended, also once its invoice stands
          if (order.closed case final closed?) ...[
            if (order.status != OrderStatus.confirmed)
              Text(
                salesRestClosedText(l10n, appFormatOf(context), closed.count),
                key: const ValueKey('order-closed-count'),
                style: quiet,
              ),
            Text(l10n.orderRestClosedBecause(closed.reason), key: const ValueKey('order-closed-reason'), style: quiet),
          ],
          if (order.status == OrderStatus.confirmed && order.movesGoods)
            Text(l10n.orderNoInvoiceYet, key: const ValueKey('order-no-invoice-yet'), style: quiet),
        ],
      ),
    );
  }
}

/// What is ordered, line by line, and the notes for the customer.
class OrderLinesCard extends StatelessWidget {
  const OrderLinesCard({super.key, required this.shown});

  final OrderRevision shown;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final quiet = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return KitCard(
      key: const ValueKey('order-lines'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          KitLabel(l10n.standaloneInvoiceLines),
          for (final (i, line) in shown.lines.indexed)
            Column(
              key: ValueKey('order-line-$i'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(numberedLineText(line)),
                // #5002 -- as a quote words its line: the quantity with its unit, the price as money
                Text(
                  quoteLineText(l10n, appFormatOf(context), line, shown.currency ?? appFormatOf(context).currencyCode),
                  style: quiet,
                ),
                // where the line came from, by its identity: the quote's own line number, whatever the order's is
                // and its days: wanted by, and ships on (said late when after the day wanted)
                LineFactsArea(facts: _lineFacts(context, line, i)),
              ],
            ),
          if (shown.totals == null)
            Text(l10n.orderAmountsOnConfirm, key: const ValueKey('order-amounts-on-confirm'), style: quiet),
          if (shown.notes.isNotEmpty) ...[KitLabel(l10n.quoteFieldNotes), Text(shown.notes)],
        ],
      ),
    );
  }

  /// What line [i] of [line]s shows under its text: what the customer calls its article, the quote line it came from, by
  /// its identity, its days and where its price comes from.
  List<LineFact> _lineFacts(BuildContext context, StandaloneLine line, int i) => [
    if (shown.lineCustomerCodes[line.lineId] case final named?)
      LineFact(
        key: 'order-line-$i-your-article',
        icon: Icons.sell_outlined,
        text: context.l10n.orderLineYourArticle(named.code),
      ),
    if (shown.lineOrigins[line.lineId] case final origin?)
      orderLineOriginFact(context.l10n, origin, key: 'order-line-$i-from-quote'),
    ...orderLineDateFacts(context, shown.lineDates[line.lineId], keyPrefix: 'order-line-$i'),
    ...savedLinePriceFacts(
      context.l10n,
      appFormatOf(context),
      line,
      currency: shown.currency ?? appFormatOf(context).currencyCode,
      key: 'order-line-$i-price-source',
    ),
  ];
}

/// The revisions of an order that has more than one: a confirmed one never
/// changes, an amendment is another revision.
class OrderRevisionsCard extends StatelessWidget {
  const OrderRevisionsCard({super.key, required this.order});

  final CustomerOrder order;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return KitCard(
      key: const ValueKey('order-revisions'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          KitLabel(l10n.quoteRevisionsTitle),
          for (final r in order.revisions)
            Text(
              l10n.quoteRevisionLine(
                '${r.revision}',
                r.confirmed ? l10n.orderStatusConfirmed : l10n.invoicingStatusDraft,
              ),
              key: ValueKey('order-revision-${r.revision}'),
            ),
        ],
      ),
    );
  }
}

/// Asks for the cancellation and its reason; the reason, or null when the
/// issuer kept the order.
Future<String?> askOrderCancel(BuildContext context, {Widget? reader}) => showAppDialog<String>(
  context: context,
  builder: (context) => _CancelDialog(reader: reader),
);

/// The question for the reason; [reader] says who else reads it.
class _CancelDialog extends StatefulWidget {
  const _CancelDialog({this.reader});

  final Widget? reader;

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.orderCancelAction),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?widget.reader,
          AppTextField(
            key: const ValueKey('order-cancel-reason-field'),
            controller: _reason,
            maxLength: TextLimits.salesOrderCancelReason,
            label: l10n.orderCancelReason,
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('order-cancel-keep'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.orderCancelKeep),
        ),
        FilledButton(
          key: const ValueKey('order-cancel-confirm'),
          onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
          child: Text(l10n.orderCancelAction),
        ),
      ],
    );
  }
}

/// #4623 — the order confirmation: the confirmed order as the customer receives it, opened, saved or shared.
class OrderDocumentCard extends ConsumerWidget {
  const OrderDocumentCard({super.key, required this.order, required this.workspaceId});

  final CustomerOrder order;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return KitCard(
      key: const ValueKey('order-document'),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Icon(Icons.description_outlined, color: theme.colorScheme.primary),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.reportDocOrder, style: theme.textTheme.titleSmall),
                Text(l10n.invoicePagePdfHint, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          TextButton(
            key: const ValueKey('order-print'),
            onPressed: () => OrderPrint(context, ref).show(workspaceId: workspaceId, order: order),
            child: Text(l10n.invoicePageView),
          ),
        ],
      ),
    );
  }
}
