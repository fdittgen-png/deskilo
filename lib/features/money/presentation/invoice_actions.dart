// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../events/providers/event_providers.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/invoice_action.dart';
import '../domain/invoice_balance.dart';
import '../domain/money_face.dart';
import '../providers/money_face_controller.dart';
import '../providers/money_providers.dart';
import 'dunning_hold_actions.dart';
import 'invoice_einvoice_actions.dart';
import 'invoice_followup_actions.dart';
import 'invoice_pdf_actions.dart';
import 'widgets/invoice_detail_sheet.dart';
import 'widgets/invoice_form_sheet.dart';
import 'widgets/invoice_receipt_action_runner.dart';

export '../../workspace/providers/workspace_tax_reference.dart';
export 'invoice_einvoice_actions.dart';
export 'invoice_followup_actions.dart';
export 'invoice_pdf_actions.dart';

/// Everything an issued invoice can be PUT THROUGH, extracted out of the
/// screen (0069): the archive rows, the open cards and the detail sheet all
/// drive the same code, so an action cannot behave differently depending on
/// where it was tapped.

/// #508 — records the REFUND the workspace paid on a NEGATIVE invoice
/// (a credit note / avoir): books the payout charge and closes the
/// document — through the invoice_payment validation policy when one
/// is configured. The amount named is what is still to be paid back: what the
/// credit note took off an invoice still owed is not paid out.
Future<void> settleCreditInvoiceDialog(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice,
) async {
  final l10n = context.l10n;
  final currency = appFormatOf(context).moneyIn(invoice.currency);
  final due = creditNoteRefundDueCents(
    invoice,
    all: ref.read(invoicesProvider).settled ?? const [], // empty-ok: unread, the whole credit note is named; the server decides what is paid
    matches: ref.read(invoiceMatchesProvider).settled ?? const {}, // empty-ok: as the documents
  );
  final noteController = TextEditingController();
  final confirmed = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(scrollable: true,
      title: Text(l10n.invoiceRefundButton),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.invoiceRefundExplain(
                  currency.formatMinor(due),
                ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            key: const ValueKey('invoice-refund-note'),
            controller: noteController,
            label: l10n.reservationDeleteReasonLabel,
            maxLength: TextLimits.refundNote,
            maxLines: 2,
            counter: false,
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('invoice-actions-cancel'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('invoice-refund-submit'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.invoiceRefundButton),
        ),
      ],
    ),
  );
  final note = noteController.text;
  if (confirmed != true || !context.mounted) return;
  if (!await runInvoiceReceiptAction(
    context,
    ref.read(invoiceReceiptActionsProvider),
    InvoiceActionAttempt(
      workspaceId: invoice.workspaceId,
      invoiceId: invoice.id,
      kind: InvoiceActionKind.refundCreditNote,
      requestId: newRequestId(),
      note: note,
    ),
    successText: l10n.invoiceRefunded,
    failureText: l10n.workspaceGenericError,
  )) {
    return;
  }
  ref
    ..invalidate(invoiceMatchesProvider)
    ..invalidate(myAccountProvider)
    ..invalidate(invoicesProvider);
  invalidateBookingData(ref);
}

/// The current workspace when it issues in sales-tax mode (#2362): the
/// feature is on and its seller country's gate row says so; else null.
///
/// #2561 L4 -- the gate row is read from the tax reference the selected
/// workspace's context captured from its own installation; while none is
/// ready the answer is null, never another workspace's data.
({String id, String currency})? salesTaxWorkspace(WidgetRef ref) {
  final workspace = ref.watch(currentWorkspaceProvider).value;
  final captured = ref.watch(readyWorkspaceContextProvider);
  if (workspace == null ||
      captured == null ||
      captured.target.workspaceId != workspace.id ||
      !ref
          .watch(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.salesTax) ||
      !(captured.taxReference.set
              .gateOf(workspace.countryCode)
              ?.salesTaxMode ??
          false)) {
    return null;
  }
  return (id: workspace.id, currency: workspace.currencyCode);
}

bool salesTaxModeOn(WidgetRef ref) => salesTaxWorkspace(ref) != null;

/// Runs what the detail sheet decided on, with the SCREEN's context — the
/// sheet is already gone by then.
Future<void> runInvoiceAction(
  BuildContext context,
  WidgetRef ref,
  InvoiceAction action,
  Invoice invoice, {
  required String countryCode,
}) {
  final reading = action == InvoiceAction.quickView ||
      action == InvoiceAction.downloadPdf ||
      action == InvoiceAction.sharePdf;
  // #3730 — an invoice of a kind this app does not know is read and
  // printed; nothing is done to it on a guess.
  if (invoice.kind == InvoiceKind.unknown && !reading) {
    AppSnack.info(context, context.l10n.unknownWireReadOnly, replace: true);
    return Future.value();
  }
  // #831 — a regrouped source is documentation: reading and the
  // stamped PDF stay, every operation happens on the settlement.
  if (invoice.isFolded && !reading) {
    final l10n = context.l10n;
    AppSnack.info(
      context,
      l10n.settlementDocumentationOnly,
      replace: true,
    );
    return Future.value();
  }
  return switch (action) {
    InvoiceAction.quickView => quickViewInvoice(context, ref, invoice),
    InvoiceAction.downloadPdf => downloadInvoicePdf(context, ref, invoice),
    InvoiceAction.sharePdf => shareInvoicePdf(context, ref, invoice),
    InvoiceAction.eInvoice => exportEInvoice(
      context,
      ref,
      invoice,
      countryCode: countryCode,
    ),
    InvoiceAction.remind => remindInvoice(context, ref, invoice),
    InvoiceAction.dunningHold => toggleDunningHold(context, ref, invoice),
    InvoiceAction.markPaid => matchInvoiceToPayment(context, ref, invoice),
    InvoiceAction.markErroneous => voidInvoiceWithConfirm(
      context,
      ref,
      invoice,
    ),
    InvoiceAction.replace => showInvoiceIssueSheet(
      context,
      ref,
      replaces: invoice,
    ),
    InvoiceAction.pay => Future(() => ref
        .read(moneyFaceControllerProvider.notifier)
        .show(MoneyFace.payments)),
  };
}
