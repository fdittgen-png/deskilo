// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the words of the order screens that more than one of them
// says: a status, a kind, an order's title, the state of its payment and a server refusal. Dates, amounts and the
// customers' names are said as the quotes say them (quote_text.dart).
import 'package:flutter/material.dart';

import '../../../../core/failure/problem_report.dart' show causeUnknown;
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart' show InvoiceStatusKind;
import '../../domain/customer_order.dart';
import '../../domain/order_next_step.dart';
import '../invoicing/invoicing_words.dart' show statusToneOf;
import '../standalone/line_facts.dart';
import '../standalone/line_pricing.dart' show linePricesRefusalText;
import '../standalone/standalone_missing_text.dart' show salesDocumentMissingList;
import 'close_rest_sheet.dart';

/// How a stored state is said: the server's `draft` is an order still open (it
/// keeps its stored word in checks, exports and frozen rows).
String orderStatusLabel(AppLocalizations l10n, OrderStatus s) => switch (s) {
  OrderStatus.draft => l10n.orderStatusOpen,
  OrderStatus.confirmed => l10n.orderStatusConfirmed,
  OrderStatus.invoiced => l10n.orderStatusInvoiced,
  OrderStatus.cancelled => l10n.orderStatusCancelled,
};

/// The tone of an order's state: the invoice's tone for the same meaning, so
/// one meaning has one colour on every money page — a draft and a cancelled
/// order say nothing to act on, a confirmed one waits to be delivered and
/// invoiced, an invoiced one is done.
StatusTone _statusTone(OrderStatus s) => statusToneOf(switch (s) {
  OrderStatus.draft => InvoiceStatusKind.draft,
  OrderStatus.confirmed => InvoiceStatusKind.awaitingCustomer,
  OrderStatus.invoiced => InvoiceStatusKind.paid,
  OrderStatus.cancelled => InvoiceStatusKind.cancelled,
});

/// The state of [o] as the list and the order's own page say it: a confirmed
/// order whose amendment is open says so, its confirmed revision still holding.
StatusChip orderStatusChip(AppLocalizations l10n, CustomerOrder o, {required AppFormat format, Key? key}) =>
    _storedStateChip(l10n, o.status, format: format, closed: o.closed, changeOpen: o.hasOpenChange, key: key);

/// The chip of a stored state: of a confirmed order, whether a change of it is open or its rest was closed.
StatusChip _storedStateChip(
  AppLocalizations l10n,
  OrderStatus status, {
  required AppFormat format,
  required OrderClosedRest? closed,
  bool changeOpen = false,
  Key? key,
}) => StatusChip(
  key: key,
  label: switch (status) {
    OrderStatus.confirmed when changeOpen => l10n.orderStatusChangeOpen,
    // a closed rest says how much came of the order, until its invoice stands
    OrderStatus.confirmed when closed != null => salesRestClosedText(l10n, format, closed.count),
    _ => orderStatusLabel(l10n, status),
  },
  tone: _statusTone(status),
);

/// Where [o] stands in words: "12 of 20 delivered · not invoiced", "Delivered · INV-0098, 288.00 to pay", "Done". Null
/// when there is nothing to say of it. The page's first line and the list's State column both say this.
String? orderStandingText(BuildContext context, CustomerOrderRow o, {required bool deliveriesOn}) {
  final l10n = context.l10n;
  final s = orderRowStanding(o, deliveriesOn: deliveriesOn);
  if (s == null) return null;
  if (s.done) return l10n.orderStandDone;
  final goods = switch (s) {
    OrderStanding(movesGoods: false) => null,
    _ when o.closed != null => salesRestClosedText(l10n, appFormatOf(context), o.closed!.count),
    OrderStanding(allDelivered: true) => l10n.orderStandAllDelivered,
    OrderStanding(countsLines: true) => l10n.orderStandLinesDelivered(s.delivered!, s.ordered!),
    _ => l10n.orderStandDelivered(s.delivered!, s.ordered!),
  };
  // the money is asked on the collective invoice, once the order's own was taken into it
  final number = s.payment.collective?.number ?? s.invoice?.number ?? l10n.orderStatusInvoiced;
  final money = switch (s.payment.state) {
    _ when s.invoice == null => goods == null ? l10n.orderStandNotInvoicedAlone : l10n.orderStandNotInvoiced,
    OrderPaymentState.partly when !s.payment.amountsKnown => '$number · ${l10n.orderPaymentPartly}',
    OrderPaymentState.unpaid || OrderPaymentState.partly => l10n.orderStandToPay(number, _openAmount(context, o)),
    OrderPaymentState.paid => '$number · ${l10n.invoicingStatusPaidUndated}',
    OrderPaymentState.voided => '$number · ${l10n.orderPaymentVoid}',
    OrderPaymentState.credited => '$number · ${l10n.invoicingStatusCredited}',
    OrderPaymentState.givenUp => '$number · ${_paidAndGivenUp(context, o)}',
    OrderPaymentState.none => number,
  };
  return [?goods, money].join(' · ');
}

/// What of [order]'s goods its invoice is issued before, as a line of the invoice's check; null when nothing is left to
/// deliver or nothing is said of its goods.
String? orderStillToDeliver(AppLocalizations l10n, CustomerOrder order, {required bool deliveriesOn}) =>
    switch (orderStanding(order, deliveriesOn: deliveriesOn)) {
      OrderStanding(allDelivered: false, :final delivered?, :final ordered?, :final left?, :final countsLines) =>
        stillToDeliverText(l10n, (delivered: delivered, ordered: ordered, left: left, countsLines: countsLines)),
      _ => null,
    };

/// How much of the goods in [count] is still to deliver.
String stillToDeliverText(AppLocalizations l10n, GoodsCount count) => count.countsLines
    ? l10n.salesLinesStillToDeliver(count.left, count.ordered)
    : l10n.salesStillToDeliver(count.left, count.ordered);

/// The state of [o] in the table of the orders, in one short word: what is delivered and what is to pay have their own
/// columns there. An order of which nothing is left to do is done; a closed rest is said until the invoice stands.
StatusChip orderStateChip(AppLocalizations l10n, CustomerOrderRow o, {required bool deliveriesOn}) {
  if (o.amendment case final next?) {
    return StatusChip(
      label: l10n.salesRevisionInDraft('$next'),
      tone: statusToneOf(InvoiceStatusKind.draft),
    );
  }
  final done = orderRowStanding(o, deliveriesOn: deliveriesOn)?.done ?? false;
  return StatusChip(
    label: done
        ? l10n.orderStandDone
        : o.status == OrderStatus.confirmed && o.closed != null
        ? l10n.orderRestClosed
        : orderStatusLabel(l10n, o.status),
    tone: _statusTone(o.status),
  );
}

/// The state of [o] on its card, as its page says it: the draft of an amended order, else where the order stands, else its stored state.
StatusChip orderRowChip(BuildContext context, CustomerOrderRow o, {required bool deliveriesOn}) {
  final l10n = context.l10n;
  final standing = orderStandingText(context, o, deliveriesOn: deliveriesOn);
  return switch (o.amendment) {
    final next? => StatusChip(
      label: l10n.salesRevisionInDraft('$next'),
      tone: statusToneOf(InvoiceStatusKind.draft),
    ),
    null when standing != null => StatusChip(label: standing, tone: _statusTone(o.status), whole: true),
    null => _storedStateChip(l10n, o.status, format: appFormatOf(context), closed: o.closed),
  };
}

/// The words of the button that does [step] on [order]: the delivery says how much is left, an amended order names the
/// revision that is confirmed.
String orderStepLabel(AppLocalizations l10n, CustomerOrder order, SalesStep step, {required bool deliveriesOn}) =>
    switch ((step, order.amendment)) {
      (SalesStep.edit, null) => l10n.quoteEditDraft,
      (SalesStep.edit, _) => l10n.salesGoOnEditing,
      (SalesStep.confirm, final next?) => l10n.orderConfirmRevision('${next.revision}'),
      (SalesStep.confirm, null) => l10n.orderConfirm,
      (SalesStep.allAtOnce, _) => l10n.salesAtOnce,
      (SalesStep.deliver, _) => switch (orderStanding(order, deliveriesOn: deliveriesOn)) {
        OrderStanding(countsLines: true, :final left?, :final ordered?) => l10n.orderDeliverLinesLeft(left, ordered),
        OrderStanding(:final left?, :final ordered?) => l10n.orderDeliverLeft(left, ordered),
        _ => l10n.goodsDeliverAction,
      },
      (SalesStep.openInvoice, _) => l10n.quoteConvertOpenInvoice,
      _ => order.deposit == null ? l10n.orderInvoice : l10n.quoteDepositInvoiceRest,
    };

/// What is open on the invoice of [o], in the order's currency, which is its invoice's.
String _openAmount(BuildContext context, CustomerOrderRow o) => _amountOf(context, o, o.payment.openMinor);

/// [minor] as money of the order [o], in the format of the person who reads.
String _amountOf(BuildContext context, CustomerOrderRow o, int minor) => personalFormatOf(context)
    .moneyNamed(o.currency ?? appFormatOf(context).currencyCode)
    .formatMinor(minor);

/// What of the invoice of [o] was paid and what was given up, side by side: one of them alone would read as the whole.
String _paidAndGivenUp(BuildContext context, CustomerOrderRow o) => o.payment.amountsKnown
    ? context.l10n.orderPaymentGivenUp(
        _amountOf(context, o, o.payment.paidMinor),
        _amountOf(context, o, o.payment.givenUpMinor),
      )
    : context.l10n.orderPaymentPartlyGivenUp;

/// The state of the payment of [o]'s invoice as a chip, in the words and tones
/// the invoices use for the same meaning; null while the order has no invoice:
/// an order is never shown as paid, or as owing, before it is invoiced.
StatusChip? orderPaymentChip(BuildContext context, CustomerOrderRow o, {Key? key}) {
  final l10n = context.l10n;
  String open() => _openAmount(context, o);
  final (label, kind) = switch (o.payment.state) {
    OrderPaymentState.none => (null, InvoiceStatusKind.draft),
    OrderPaymentState.unpaid => (l10n.orderPaymentUnpaid(open()), InvoiceStatusKind.dueIn),
    OrderPaymentState.partly when !o.payment.amountsKnown => (l10n.orderPaymentPartly, InvoiceStatusKind.partlyPaid),
    OrderPaymentState.partly => (l10n.invoicingStatusPartlyPaid(open()), InvoiceStatusKind.partlyPaid),
    OrderPaymentState.paid => (l10n.invoicingStatusPaidUndated, InvoiceStatusKind.paid),
    OrderPaymentState.voided => (l10n.orderPaymentVoid, InvoiceStatusKind.cancelled),
    OrderPaymentState.credited => (l10n.invoicingStatusCredited, InvoiceStatusKind.credited),
    OrderPaymentState.givenUp => (_paidAndGivenUp(context, o), InvoiceStatusKind.settledWithCredit),
  };
  return label == null ? null : StatusChip(key: key, label: label, tone: statusToneOf(kind));
}

/// What one event of an order's history says happened; an event this app does
/// not know is said generically.
String orderEventText(AppLocalizations l10n, OrderEvent e) => switch (e.kind) {
  OrderEventKind.created => l10n.orderEventCreated,
  OrderEventKind.amended => l10n.orderEventAmended('${e.revision ?? ''}'),
  OrderEventKind.confirmed => l10n.orderEventConfirmed('${e.revision ?? ''}'),
  OrderEventKind.delivered => l10n.orderEventDelivered,
  OrderEventKind.tracked => l10n.orderEventTracked,
  OrderEventKind.invoiced => switch (e.invoiceNumber) {
    final number? => l10n.orderEventInvoiced(number),
    null => l10n.orderStatusInvoiced,
  },
  OrderEventKind.closed => l10n.orderEventClosed,
  OrderEventKind.reopened => switch (e.invoiceNumber) {
    final number? => l10n.orderEventReopenedBy(number),
    null => l10n.orderEventReopened,
  },
  OrderEventKind.cancelled => l10n.orderEventCancelled,
  OrderEventKind.unknown => l10n.orderEventOther,
};

/// How a kind of order is said.
String orderTypeLabel(AppLocalizations l10n, OrderType type) => switch (type) {
  OrderType.sales => l10n.orderTypeSales,
  OrderType.returnOrder => l10n.orderTypeReturn,
  OrderType.project => l10n.orderTypeProject,
  OrderType.retail => l10n.orderTypeRetail,
};

/// The name of [order]'s page: a sales order is "Order" and its number as
/// before; another kind is named by its kind ("Return order" and the number).
/// An order without a number (a server before numbering at creation) is the
/// word for an order, or its kind.
String orderPageTitle(AppLocalizations l10n, CustomerOrder order) => switch ((order.type, order.reference)) {
  (OrderType.sales, final reference?) => l10n.orderPageTitle(reference),
  (OrderType.sales, null) => l10n.orderDocName,
  (final type, final reference?) => l10n.orderTypedTitle(orderTypeLabel(l10n, type), reference),
  (final type, null) => orderTypeLabel(l10n, type),
};

/// What the paper is headed by, before the number: a sales order is an order confirmation; another kind is its kind.
String orderDocumentKind(AppLocalizations l10n, OrderType type) => switch (type) {
  OrderType.sales => l10n.reportDocOrder,
  _ => orderTypeLabel(l10n, type),
};

/// The title of [order]'s printed document: a sales order is an order
/// confirmation as before; another kind is named by its kind and its number.
String orderDocumentTitle(AppLocalizations l10n, CustomerOrder order) => switch (order.type) {
  OrderType.sales => l10n.reportDocOrderTitle(order.reference ?? ''),
  final type => l10n.orderTypedTitle(orderTypeLabel(l10n, type), order.reference ?? ''),
};

/// What the server names as missing about an order's kind, its currency, its method, its discount, its contact or its
/// one-time customer, worded; null for any other fact.
String? _typeFact(AppLocalizations l10n, String key) => switch (key) {
  OrderTypeKeys.type => l10n.orderTypeFactType,
  OrderTypeKeys.returnsOrder => l10n.orderTypeFactReturns,
  OrderTypeKeys.project => l10n.orderTypeFactProject,
  CustomerOrderHeader.currencyKey => l10n.orderCurrencyFact,
  CustomerOrderHeader.paymentMethodKey => l10n.orderPaymentMethodFact,
  CustomerOrderHeader.discountKey => l10n.orderDiscountFact,
  // the contact's shape, or a contact that is another customer's
  CustomerOrderHeader.contactKey || _contactIdKey => l10n.orderContactFact,
  // the customer met once the order carries
  oneTimePartyFact => l10n.orderOneTimeFact,
  _ => null,
};

/// The field the server names when an order's contact is a contact of another customer.
const _contactIdKey = 'contact_id';

/// What an incomplete order lacks, worded: the facts of its kind by their own
/// words, every other fact as any sales document says it.
String _missingText(AppLocalizations l10n, List<String> missing) {
  final others = [for (final key in missing) if (_typeFact(l10n, key) == null) key];
  return [
    for (final key in missing) ?_typeFact(l10n, key),
    if (others.isNotEmpty) salesDocumentMissingList(l10n, others),
  ].join('; ');
}

/// What to say for a refusal of the server; nothing was written.
/// [format] writes the prices a refused confirmation names and the largest discount allowed; every other refusal needs
/// none.
String orderRefusalText(AppLocalizations l10n, OrderRefusal refusal, {AppFormat format = AppFormat.fallback}) => switch (refusal.kind) {
  OrderRefusalKind.stale => l10n.orderStale,
  OrderRefusalKind.needsReview => l10n.orderInvoiceNeedsReview,
  OrderRefusalKind.state => l10n.orderStateRefused,
  OrderRefusalKind.collected => switch (refusal.missing.firstOrNull) {
    final number? => l10n.orderPaymentCollected(number),
    null => l10n.orderPaymentCollectedUnnamed,
  },
  OrderRefusalKind.buyerDone => l10n.orderCancelBuyerDone,
  OrderRefusalKind.incomplete => l10n.orderIncomplete(refusal.missing.isEmpty ? '-' : _missingText(l10n, refusal.missing)),
  OrderRefusalKind.pricesChanged => linePricesRefusalText(l10n, refusal.missing, format),
  OrderRefusalKind.discountTooHigh => switch (orderDiscountMostRefused(refusal.missing)) {
    final most? => l10n.orderDiscountTooHigh(format.ratePercent(most)),
    // a server that does not name the maximum still refused the discount
    null => l10n.orderIncomplete(l10n.orderDiscountFact),
  },
  OrderRefusalKind.advanceTooHigh ||
  OrderRefusalKind.depositUnpaid ||
  OrderRefusalKind.depositVatChanged ||
  OrderRefusalKind.belowDeposits => _prepaidRefusalText(l10n, refusal, format),
  OrderRefusalKind.addressMissing => l10n.orderAddressRefused,
  OrderRefusalKind.restKept => restRefusalWords(
      l10n,
      refusal.missing.firstOrNull,
      // the server names what was paid above the delivered goods
      amount: format.money(int.tryParse(refusal.missing.elementAtOrNull(1) ?? '') ?? 0),
    ) ?? l10n.orderRestStale,
  OrderRefusalKind.featureOff => l10n.orderFeatureOff,
  OrderRefusalKind.notAllowed => l10n.orderNotAllowedAction,
  OrderRefusalKind.returnNotMoved => l10n.orderReturnNotMoved,
  OrderRefusalKind.returnExceeds => l10n.orderReturnExceeds,
};

/// The words for a [refusal] about money paid or asked before the invoice, with the figures the server named last.
String _prepaidRefusalText(AppLocalizations l10n, OrderRefusal refusal, AppFormat format) {
  final amount = format.money(int.tryParse(refusal.missing.lastOrNull ?? '') ?? 0);
  return switch (refusal.kind) {
    OrderRefusalKind.depositUnpaid => l10n.orderDepositUnpaidNamed(refusal.missing.firstOrNull ?? '', amount),
    OrderRefusalKind.depositVatChanged => l10n.orderDepositVatChanged,
    OrderRefusalKind.belowDeposits => l10n.orderBelowDeposits(amount),
    OrderRefusalKind.advanceTooHigh => l10n.orderAdvanceTooHigh(amount),
    _ => causeUnknown(l10n, l10n.orderDepositNotMade),
  };
}

/// The fact of an order line made from a quote: the quote's number and the quote line's own number, which stay
/// whatever number the order line takes; [key] is the one a test finds it by.
LineFact orderLineOriginFact(AppLocalizations l10n, OrderLineOrigin origin, {required String key}) {
  // a quote has its number from its creation on; one from before numbers at creation is named without it
  final quote = origin.quoteReference ?? '-';
  return LineFact(
    key: key,
    icon: Icons.request_quote_outlined,
    text: switch (origin.quoteLineNo) {
      final no? => l10n.lineFromQuote(quote, no),
      null => l10n.lineFromQuoteOnly(quote),
    },
  );
}
