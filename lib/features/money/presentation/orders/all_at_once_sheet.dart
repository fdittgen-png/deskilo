// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet of the one press: it says which documents will be made and makes them. When a step does not go through, it says
// what stands, what is missing and why, and its button makes the rest.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart' show causeUnknown;
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/deliver_and_invoice.dart';
import '../../domain/customer_order.dart';
import '../../domain/customer_quote.dart';
import '../../domain/payment_term_profile.dart';
import '../../providers/all_at_once_providers.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/goods_delivery_providers.dart';
import '../../providers/payment_term_profile_providers.dart';
import '../../providers/standalone_invoice_providers.dart';
import '../quotes/quote_text.dart' show quoteAmount;
import '../standalone/standalone_missing_text.dart';
import '../widgets/linked_delivery.dart';
import 'order_delivery_sheet.dart';
import 'order_invoice_sheet.dart';
import 'order_text.dart';

/// Opens the sheet over [offer] of the accepted quote [quoteId] or the confirmed order [orderId], and answers how far the
/// run came; null when nothing was pressed. An invoice of another total than the one said is then checked in its own sheet.
Future<AtOnceAnswer?> showAllAtOnce(
  BuildContext context, {
  required InvoiceTermsKey terms,
  required AllAtOnceOffer offer,
  String? quoteId,
  String? orderId,
}) async {
  AtOnceAnswer? answer;
  await showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => _AllAtOnceSheet(
      terms: terms,
      offer: offer,
      quoteId: quoteId,
      orderId: orderId,
      onAnswer: (now) => answer = now,
    ),
  );
  if (!context.mounted) return answer;
  final l10n = context.l10n;
  switch (answer) {
    case AtOnceDone():
      AppSnack.success(context, l10n.salesAtOnceDone);
    case AtOnceDiffers(:final order, :final prep):
      final totals = offer.plan.totals;
      await OrderInvoicing.show(
        context,
        workspaceId: terms.workspaceId,
        order: order,
        deliveriesOn: true,
        said: l10n.salesAtOnceDiffers(
          quoteAmount(context, QuoteTotals(totalCents: prep.wouldBeTotalCents ?? 0, currency: prep.currency)),
          quoteAmount(context, totals),
        ),
      );
    case AtOnceStopped() || null:
  }
  return answer;
}

/// What stands, what is missing and why, in the words of the server's answer.
String atOnceSaid(BuildContext context, AtOnceStopped stopped) {
  final l10n = context.l10n;
  String missing(String why) => switch (stopped.missing) {
    AtOnceStep.order => l10n.salesAtOnceOrderMissing(why),
    AtOnceStep.confirm => l10n.salesAtOnceConfirmMissing(why),
    AtOnceStep.deliver => l10n.salesAtOnceDeliveryMissing(why),
    AtOnceStep.invoice => l10n.salesAtOnceInvoiceMissing(why),
  }.trim();
  final why = switch (stopped) {
    AtOnceNamesPieces(unitCodes: true) => l10n.salesAtOnceUnitCodes,
    AtOnceNamesPieces() => l10n.salesAtOncePieces,
    AtOnceStopped(rest: true) => l10n.salesAtOnceRest,
    AtOnceStopped(later: true) => l10n.salesAtOnceLater,
    AtOnceStopped(changed: true) => l10n.refusalChangedMeanwhile,
    AtOnceStopped(:final facts) when facts.isNotEmpty => l10n.quoteConvertMissing(standaloneMissingList(l10n, facts)),
    AtOnceStopped(outcome: CommandHeld()) => l10n.validationSentForApproval,
    AtOnceStopped(outcome: CommandRefused(refusal: Refusal(cause: final OrderRefusal cause))) =>
      orderRefusalText(l10n, cause, format: appFormatOf(context)),
    AtOnceStopped(outcome: CommandRefused(:final refusal)) =>
      knownRefusalText(l10n, refusal.cause ?? refusal),
    AtOnceStopped(outcome: null || CommandUnreached()) => l10n.orderUnreached,
    _ => null,
  };
  return why == null ? causeUnknown(l10n, missing('')) : missing(why);
}

/// The sheet, and the one run it keeps for every press.
class _AllAtOnceSheet extends ConsumerStatefulWidget {
  const _AllAtOnceSheet({
    required this.terms,
    required this.offer,
    required this.quoteId,
    required this.orderId,
    required this.onAnswer,
  });

  final InvoiceTermsKey terms;
  final AllAtOnceOffer offer;
  final String? quoteId;
  final String? orderId;

  /// Told how far each press came.
  final ValueChanged<AtOnceAnswer> onAnswer;

  @override
  ConsumerState<_AllAtOnceSheet> createState() => _AllAtOnceSheetState();
}

class _AllAtOnceSheetState extends ConsumerState<_AllAtOnceSheet> {
  /// The day the documents are dated and the day the invoice falls due, as last read: a run outlives its sheet.
  late DateTime _today;
  late DateTime _due;

  /// Whether a press was answered: what stands by then is no longer done differently from here.
  bool _pressed = false;

  /// Whether the invoice goes straight to a linked customer.
  late final _straight = LinkedDeliveryChoice.of(ref, widget.orderId ?? widget.quoteId);

  late final _run = DeliverAndInvoice(
    workspaceId: widget.terms.workspaceId,
    orders: ref.read(customerOrderCommandProvider),
    deliveries: ref.read(goodsDeliveryPortProvider),
    today: () => _today,
    dueOn: () => _due,
    saidTotalCents: widget.offer.plan.totals.totalCents,
    quoteId: widget.quoteId,
    orderId: widget.orderId,
  );

  /// Goes on with the run. Where it stops for pieces a person has to name, the delivery sheet of the order opens; once that
  /// delivery is made, the same run goes on to the invoice.
  Future<AtOnceAnswer> _go() async {
    final answer = await _run.go();
    if (answer is! AtOnceNamesPieces || !mounted) return answer;
    final delivered = await showOrderDeliverySheet(context, workspaceId: widget.terms.workspaceId, order: answer.order);
    return delivered ? _run.go(delivers: false) : answer;
  }

  /// Makes what is missing and reads everything it touched again; the sentence to show when something still is.
  Future<String?> _press() async {
    final saves = SavedTables(ref, const ['customer_quotes', 'customer_orders', 'goods_deliveries', 'invoices']);
    final memberId = widget.terms.memberId;
    final delivery = LinkedDeliveryRun(ref, context, _straight, widget.terms.workspaceId, customer: memberId);
    final answer = await _go();
    if (memberId != null) {
      // what is still missing may be invoiced from the order's own page: a tick taken away here is away there too
      if (_run.orderId case final order?) _straight.sent(memberId, document: order);
      if (answer case AtOnceDone(invoice: QuoteConverted(:final invoiceId))) {
        _straight.answered(memberId, document: _run.orderId);
        unawaited(delivery.deliver({memberId: invoiceId}));
      }
    }
    widget.onAnswer(answer);
    await saves.readAgain();
    if (!mounted) return null;
    setState(() => _pressed = true);
    return answer is AtOnceStopped ? atOnceSaid(context, answer) : null;
  }

  /// The documents the press makes, in one sentence.
  String _said(BuildContext context) {
    final l10n = context.l10n;
    final (:plan, :place) = widget.offer;
    final amount = quoteAmount(context, plan.totals);
    final total = plan.totals.hasVat ? l10n.salesAtOnceWithVat(amount) : amount;
    return widget.quoteId == null
        ? l10n.salesAtOnceOfOrder(plan.goods.length, place, total)
        : l10n.salesAtOnceOfQuote(plan.goods.length, place, total);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    _today = ref.watch(businessDayProvider);
    _due = offeredDueOn(
      _today,
      ref.watch(invoiceTermsInForceProvider(widget.terms)),
      days: ref.watch(invoiceDueDaysProvider),
    );
    return AppFormSheet(
      title: l10n.salesAtOnce,
      submitLabel: _run.next == AtOnceStep.invoice ? l10n.orderInvoice : l10n.salesAtOnce,
      submitKey: const ValueKey('at-once-submit'),
      onSubmit: _press,
      builder: (context, _) => [
        Text(_said(context), key: const ValueKey('at-once-said')),
        LinkedDeliveryLine(
          workspaceId: widget.terms.workspaceId,
          memberId: widget.terms.memberId,
          choice: _straight,
        ),
        const FormGap(),
        if (!_pressed)
          TextButton(
            key: const ValueKey('at-once-different'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.salesAtOnceDifferent),
          ),
      ],
    );
  }
}
