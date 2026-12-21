// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the words of the order screens that more than one of them
// says: a status and a server refusal. Dates, amounts and the customers' names
// are said as the quotes say them (quote_text.dart).
import 'package:flutter/material.dart';

import '../../../../core/ui/kit/status_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart' show InvoiceStatusKind;
import '../../domain/customer_order.dart';
import '../invoicing/invoicing_words.dart' show statusToneOf;
import '../standalone/standalone_missing_text.dart' show salesDocumentMissingList;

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
StatusChip orderStatusChip(AppLocalizations l10n, CustomerOrder o, {Key? key}) => StatusChip(
  key: key,
  label: o.hasOpenChange && o.status == OrderStatus.confirmed ? l10n.orderStatusChangeOpen : orderStatusLabel(l10n, o.status),
  tone: _statusTone(o.status),
);

/// What one event of an order's history says happened; an event this app does
/// not know is said generically.
String orderEventText(AppLocalizations l10n, OrderEvent e) => switch (e.kind) {
  OrderEventKind.created => l10n.orderEventCreated,
  OrderEventKind.amended => l10n.orderEventAmended('${e.revision ?? ''}'),
  OrderEventKind.confirmed => l10n.orderEventConfirmed('${e.revision ?? ''}'),
  OrderEventKind.delivered => l10n.orderEventDelivered,
  OrderEventKind.invoiced => switch (e.invoiceNumber) {
    final number? => l10n.orderEventInvoiced(number),
    null => l10n.orderStatusInvoiced,
  },
  OrderEventKind.cancelled => l10n.orderEventCancelled,
  OrderEventKind.unknown => l10n.orderEventOther,
};

/// What to say for a refusal of the server; nothing was written.
String orderRefusalText(AppLocalizations l10n, OrderRefusal refusal) => switch (refusal.kind) {
  OrderRefusalKind.stale => l10n.orderStale,
  OrderRefusalKind.needsReview => l10n.orderInvoiceNeedsReview,
  OrderRefusalKind.state => l10n.orderStateRefused,
  OrderRefusalKind.incomplete =>
    l10n.orderIncomplete(refusal.missing.isEmpty ? '-' : salesDocumentMissingList(l10n, refusal.missing)),
  OrderRefusalKind.featureOff => l10n.orderFeatureOff,
  OrderRefusalKind.notAllowed => l10n.orderNotAllowedAction,
};
