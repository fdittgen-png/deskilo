// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/billing_rules.dart';
import '../domain/invoice_balance.dart';

// #4892 — the lifecycle and the balance live in the domain, where the printed
// documents read them too; every screen keeps importing them from here.
export '../domain/invoice_balance.dart';

/// The words of [status], as the chip and an export say them.
String invoiceLifecycleLabel(AppLocalizations l10n, InvoiceLifecycle status) =>
    switch (status) {
      InvoiceLifecycle.open => l10n.invoiceStatusOpen,
      InvoiceLifecycle.awaitingValidation => l10n.invoiceMatchPendingBadge,
      InvoiceLifecycle.paid => l10n.invoiceMatchedBadge,
      InvoiceLifecycle.partiallyPaid => l10n.invoiceStatusPartiallyPaid,
      InvoiceLifecycle.remainderCancelled =>
        l10n.invoiceStatusRemainderCancelled,
      InvoiceLifecycle.refunded => l10n.refStatusRefunded,
      InvoiceLifecycle.erroneous => l10n.invoiceVoidedChip,
      InvoiceLifecycle.unverified => l10n.invoiceStatusUnverified, // #4959
      InvoiceLifecycle.settledWithCredit => l10n.invoiceStatusSettledWithCredit,
      InvoiceLifecycle.credited => l10n.invoicingStatusCredited,
      InvoiceLifecycle.takenOffInvoice => l10n.invoicingStatusTakenOff,
    };

/// #3999 — the kit's tone of [status]: open says nothing to act on, waiting
/// for validation is information, paid or refunded is done, a part paid or a
/// remainder cancelled is a warning, an erroneous document is due.
StatusTone _lifecycleTone(InvoiceLifecycle status) => switch (status) {
  InvoiceLifecycle.open => StatusTone.neutral,
  InvoiceLifecycle.awaitingValidation || InvoiceLifecycle.unverified => StatusTone.info,
  InvoiceLifecycle.paid || InvoiceLifecycle.settledWithCredit || InvoiceLifecycle.refunded => StatusTone.ok,
  InvoiceLifecycle.credited || InvoiceLifecycle.takenOffInvoice => StatusTone.neutral,
  InvoiceLifecycle.partiallyPaid ||
  InvoiceLifecycle.remainderCancelled => StatusTone.warn,
  InvoiceLifecycle.erroneous => StatusTone.due,
};

/// The status chip of an invoice in [status]: its word on its tone;
/// [whole] wraps a long status instead of cutting it (#4858).
StatusChip invoiceStatusChip(
  BuildContext context,
  InvoiceLifecycle status, {
  bool whole = false,
}) => StatusChip(
  label: invoiceLifecycleLabel(context.l10n, status),
  tone: _lifecycleTone(status),
  whole: whole,
);

/// #802/#804 — what a document CHARGES FOR, in the reader's language.
///
/// Shown wherever an invoice is named, because the kind is the thing that
/// makes an otherwise puzzling document make sense: a subscription
/// invoice is dated before the month it charges, and a settlement's
/// amount belongs to invoices that are not this one.
String invoiceKindLabel(AppLocalizations l10n, InvoiceKind kind) =>
    switch (kind) {
      InvoiceKind.subscription =>
        l10n.invoiceKindSubscription,
      InvoiceKind.usage => l10n.invoiceKindUsage,
      InvoiceKind.settlement =>
        l10n.invoiceKindSettlement,
      InvoiceKind.full => l10n.invoiceKindFull,
      InvoiceKind.unknown => l10n.unknownWireInvoiceKind,
    };

/// #831 — the number of the settlement [invoice] was regrouped into,
/// or '' when it was not (or the settlement is not in [all]).
String settledByNumberOf(Invoice invoice, Iterable<Invoice> all) {
  final id = invoice.settledByInvoiceId;
  if (id == null) return '';
  return all.where((i) => i.id == id).firstOrNull?.number ?? '';
}
