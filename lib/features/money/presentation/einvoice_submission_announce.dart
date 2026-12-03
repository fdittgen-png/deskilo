// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the owner is told about an e-invoice submission, kept apart from
// `invoice_einvoice_actions.dart` (the sending) so neither outgrows its
// length budget.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/app_snack.dart';
import '../domain/einvoice_gateway.dart';

/// What the owner is told about a submission (#3335: an unsettled one sends
/// nothing again and points at the platform's record).
void announceEInvoiceSubmission(
  BuildContext context,
  EInvoiceSubmission submission,
  String environment,
  String destination,
) {
  final l10n = context.l10n;
  // Another content than the one already submitted: nothing was sent again,
  // and the first submission stands as it is.
  if (submission.conflict) {
    AppSnack.error(context, l10n.invoiceSendBindingChanged);
    return;
  }
  if (submission.accepted) {
    AppSnack.success(
      context,
      EInvoiceEnvironment.fromWire(environment) != EInvoiceEnvironment.prod
          ? (l10n.invoiceSendAcceptedTest(environment.toUpperCase()))
          : EInvoiceRecipient.values.asNameMap()[destination] ==
                EInvoiceRecipient.customer
          ? (l10n.invoiceSendCustomerAccepted)
          : (l10n.invoiceSendAccepted),
    );
    return;
  }
  if (submission.status.isUnresolved) {
    AppSnack.error(context, l10n.invoiceSendUnresolved);
    return;
  }
  // The platform's own words beat a generic failure: they are what the
  // owner has to act on.
  AppSnack.error(
    context,
    submission.detail.isEmpty
        ? (l10n.invoiceSendRejected)
        : l10n.invoiceSendRejectedDetail(submission.detail),
  );
}
