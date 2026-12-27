// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/issue_invoice.dart';
import '../../domain/invoice_missing.dart';
import 'invoice_unknown_outcome_dialog.dart';

/// Sends [attempt] once and tells the person what is true: issued, held for
/// validation, refused in the server's words, stopped by a server that was too
/// slow (nothing was issued), or UNKNOWN — in which case the dialog offers only
/// to look for the invoice, never to send it again.
/// Returns whether the invoice is known to exist (the caller refreshes).
/// #3853 — [afterIssue] runs once the invoice exists, in the same flow: it
/// keeps the invoice's original. [onAnswered] runs once the outcome is known, whatever it is.
/// [refusedText] is asked first for the words of a refusal; null from it leaves the words every issue has.
Future<bool> runInvoiceIssue(
  BuildContext context,
  InvoiceIssuance issuance,
  InvoiceIssueAttempt attempt, {
  Future<void> Function(String invoiceId)? afterIssue,
  VoidCallback? onAnswered,
  Future<String?> Function(Refusal refusal)? refusedText,
}) async {
  final l10n = context.l10n;
  var outcome = await issuance.issue(attempt);
  if (outcome is CommandUnreached<String> && !outcome.nothingDone) {
    if (!context.mounted) return false;
    final found = await showInvoiceUnknownOutcomeDialog(
      context,
      issuance: issuance,
      attempt: attempt,
      unknown: outcome,
    );
    if (found == null) return false;
    outcome = found;
  }
  onAnswered?.call();
  if (!context.mounted) return false;
  switch (outcome) {
    case CommandDone(value: final invoiceId):
      AppSnack.success(context, l10n.invoiceIssued);
      await afterIssue?.call(invoiceId);
      return true;
    case CommandHeld():
      AppSnack.info(context, l10n.validationSentForApproval);
    case CommandRefused(:final refusal):
      TraceLogger.instance.error(
        'money',
        'invoice issue refused',
        error: refusal,
      );
      final own = await refusedText?.call(refusal);
      if (!context.mounted) return false;
      AppSnack.error(context, own ?? invoiceRefusalText(l10n, refusal));
    case CommandUnreached():
      AppSnack.error(context, l10n.failureServerTooSlow);
  }
  return false;
}

/// The words of a refused issue, ONE helper for every surface that issues:
/// a request a validator declined, an already-invoiced month (0067, pinned
/// substring), the feature switched off, essentials missing, or [fallback]
/// (the generic sentence when none is given).
String invoiceRefusalText(
  AppLocalizations l10n,
  Object error, {
  String? fallback,
}) {
  if (error is InvoiceIssueDeclined ||
      (error is Refusal && isDeclined(error))) {
    return l10n.invoiceIssueDeclined;
  }
  // #3811 — read by the server's codes (0396, 0740), never its sentences.
  final refusal = refusalCodeOf(error);
  return switch (refusal.code) {
    DkCode.dki07 => l10n.invoiceAlreadyInvoiced,
    // #3994 — a correction is of the kind of the invoice it replaces.
    DkCode.dki08 => l10n.invoiceCorrectionKeepsKind,
    DkCode.dki01
        when InvoiceMissing.fromWire(refusal.details) ==
            InvoiceMissing.invoiceFeatureDisabled =>
      l10n.invoiceFeatureDisabled,
    DkCode.dki01 => l10n.invoiceEssentialsRefused,
    _ => fallback ?? l10n.workspaceGenericError,
  };
}
