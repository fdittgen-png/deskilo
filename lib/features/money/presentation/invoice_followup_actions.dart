// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — the follow-up actions of an issued invoice: write-off request, void,
// reminder and matching a payment. Split out of invoice_actions.dart (was
// invoice_actions_part1/2); same behaviour.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/open_requests_provider.dart';
import '../../../core/failure/outcome_or_throw.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/share/file_sharer.dart';
import '../../../core/state/policy_read.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/task_choice.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../events/providers/event_providers.dart';
import '../application/credit_move_commands.dart';
import '../application/invoice_action.dart';
import '../application/payment_candidates.dart';
import '../application/send_reminder.dart';
import '../application/unassigned_money.dart';
import '../domain/dunning.dart';
import '../domain/invoice_balance.dart' show invoiceBalanceOf;
import '../providers/credit_move_providers.dart';
import '../providers/money_providers.dart';
import '../providers/money_workspace_seam.dart';
import '../providers/rental_charge_providers.dart' show rentalsToInvoiceProvider;
import 'invoice_actions.dart' show requireWorkspaceTaxReference;
import 'invoice_documents.dart';
import 'invoice_journey.dart' show invoiceRemainingCents;
import 'invoicing/credit_note_words.dart';
import 'invoicing/invoice_payment_sheet.dart';
import 'invoicing/invoice_void_dialog.dart';
import 'reminder_email_actions.dart';
import 'sent_invoice.dart';
import 'widgets/invoice_receipt_action_runner.dart';
import 'widgets/invoicing_dashboard.dart';

/// What is still due on [invoice] after its payments and credit notes, as the
/// write-off question names it and the server requests it; null, and said,
/// when it could not be read.
Future<String?> _writeoffAmount(WidgetRef ref, Invoice invoice) async {
  final context = ref.context;
  final money = appFormatOf(context).moneyIn(invoice.currency);
  int? due;
  await runGuarded(
    context,
    domain: 'money',
    message: 'amount to write off unreadable',
    errorText: context.l10n.writeoffAmountUnread,
    action: () async {
      final all = await ref.read(invoicesProvider.future);
      final matches = await ref.read(invoiceMatchesProvider.future);
      due = invoiceBalanceOf(invoice, matches[invoice.id], all: all, matches: matches).remainingCents;
    },
  );
  return switch (due) {
    final cents? => money.formatMinor(cents),
    null => null,
  };
}

/// #504 — asks the validators to CANCEL the outstanding remainder of a
/// partially paid invoice. Explains that this is a request, takes an
/// optional reason, files the pending 'invoice_writeoff' event.
Future<void> requestInvoiceWriteoffDialog(
  BuildContext context,
  WidgetRef ref,
  Invoice shown,
) async {
  final invoice = await SentInvoice(context, ref).of(shown);
  if (invoice == null || !context.mounted) return;
  final l10n = context.l10n;
  final due = await _writeoffAmount(ref, invoice);
  if (due == null || !context.mounted) return;
  final reasonController = TextEditingController();
  // #3614 — a short task: a sheet on a phone, a dialog at the desk.
  final confirmed = await showTask<bool>(
    context,
    size: TaskSize.short,
    builder: (dialogContext) => TaskChoice(
      title: l10n.invoiceWriteoffButton,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.writeoffAmountDue(due),
            key: const ValueKey('invoice-writeoff-amount'),
          ),
          const FormGap.small(),
          Text(
            l10n.invoiceWriteoffExplain,
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            key: const ValueKey('invoice-writeoff-reason'),
            controller: reasonController,
            label: l10n.reservationDeleteReasonLabel,
            maxLength: TextLimits.writeOffReason,
            maxLines: 2,
            counter: false,
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('invoice-actions-cancel-2'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('invoice-writeoff-submit'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.reservationDeleteSubmit),
        ),
      ],
    ),
  );
  final reason = reasonController.text;
  if (confirmed != true || !context.mounted) return;
  if (!await runGuarded(
    context,
    domain: 'money',
    message: 'invoice writeoff request failed',
    errorText:
        l10n.workspaceGenericError,
    action: () => ref
        .read(eventRepositoryProvider)
        .requestInvoiceWriteoff(invoice.id, reason: reason),
  )) {
    return;
  }
  ref.invalidate(eventsProvider);
  invalidateBookingData(ref);
  if (!context.mounted) return;
  AppSnack.success(
    context,
    l10n.invoiceWriteoffRequested,
  );
}


/// Tags [invoice] erroneous (0061) after an explicit confirm — the stamp is
/// one-way, so the dialog says so.
Future<void> voidInvoiceWithConfirm(
  BuildContext context,
  WidgetRef ref,
  Invoice shown,
) async {
  final invoice = await SentInvoice(context, ref).of(shown);
  if (invoice == null || !context.mounted) return;
  final l10n = context.l10n;
  final choice = await showAppDialog<InvoiceVoidChoice>(
    context: context,
    builder: (_) => InvoiceVoidDialog(invoice: invoice),
  );
  if (choice == null || !context.mounted) return;
  final done = await runInvoiceReceiptAction(
    context,
    ref.read(invoiceReceiptActionsProvider),
    InvoiceActionAttempt(
      workspaceId: invoice.workspaceId,
      invoiceId: invoice.id,
      kind: InvoiceActionKind.voidInvoice,
      requestId: newRequestId(),
      goods: choice.goods,
      creditGoods: choice.creditGoods,
    ),
    successText: invoice.creditOfInvoiceId == null ? l10n.invoiceVoided : l10n.creditVoided,
    failureText: l10n.workspaceGenericError,
    refusalText: (r) => invoiceVoidRefusalText(l10n, r, invoice),
  );
  // the goods that came back are in the stock again; a refusal too may mean that they moved meanwhile
  if (choice.goods != null) unawaited(savedTo(ref, const ['invoices', 'stock_movements', 'goods_deliveries']));
  // of a credit note they are open on their order again, or with the customer, and a closed order may be open again
  if (choice.creditGoods != null) {
    unawaited(savedTo(ref, const ['invoices', 'stock_movements', 'goods_deliveries', 'customer_orders']));
  }
  if (!done) return;
  // the rentals the invoice billed wait for another one
  ref
    ..invalidate(invoicesProvider)
    ..invalidate(rentalsToInvoiceProvider);
}


Future<void> remindInvoice(
  BuildContext context,
  WidgetRef ref,
  Invoice shown,
) async {
  final invoice = await SentInvoice(context, ref).of(shown);
  if (invoice == null || !context.mounted) return;
  final l10n = context.l10n;
  final currency = appFormatOf(context).moneyIn(invoice.currency);
  // #472: the level of THIS send — one past what was already sent,
  // capped at the configured maximum (extra sends reuse the last
  // letter).
  // #3742 — the level comes from the business's own rules, read now; when
  // they cannot be read, nothing is sent and the reader is told.
  final DunningRules rules;
  try {
    // #3742 — a remembered failure is asked again: the next tap can send.
    await readPolicy(ref, invoicePdfTemplateProvider, invoicePdfTemplateProvider.future);
    rules = await readPolicy(ref, dunningRulesProvider, dunningRulesProvider.future);
    // #4892 — the archive the credit notes are read from, read too.
    await readPolicy(ref, invoicesProvider, invoicesProvider.future);
    // And what was paid: unread, the message would ask for the whole amount.
    await readPolicy(ref, invoiceMatchesProvider, invoiceMatchesProvider.future);
  } on Object catch (e, st) {
    TraceLogger.instance.error('money', 'reminder rules read failed',
        error: e, stackTrace: st);
    if (context.mounted) {
      AppSnack.error(context, context.l10n.readStateFailed);
    }
    return;
  }
  if (!context.mounted) return;
  // #1913 — the message states what is still owed, never the total of a
  // half-paid invoice; the server records the same remainder.
  final owed = invoiceRemainingCents(
    invoice,
    ref.read(invoiceMatchesProvider).settled?[invoice.id],
    // #4892 — less what its credit notes took off, from the archive as read.
    all: ref.read(invoicesProvider).requireValue,
    matches: ref.read(invoiceMatchesProvider).settled ?? const {}, // empty-ok: no match read, nothing paid back
  );
  final message =
      l10n.invoiceReminderMessage(
        invoice.number,
        currency.formatMinor(owed),
      );
  final sent =
      ref.read(invoiceRemindersProvider).value?[invoice.id]?.count ?? 0;
  final level = (sent + 1).clamp(1, rules.levels);
  // #3673 — by e-mail or shared: asked only while reminders by e-mail are on.
  final flow = ReminderEmailFlow(context, ref);
  final channel = await flow.choose(invoice);
  if (channel == null || !context.mounted) return;
  if (channel == ReminderChannel.email) {
    return flow.build(
      invoice,
      level: level,
      owedCents: owed,
      letter: () => buildReminderPdfFile(
        context,
        ref,
        invoice,
        level: level,
        reference: requireWorkspaceTaxReference(ref),
      ),
    );
  }
  var notSent = false;
  if (!await runGuarded(
    context,
    domain: 'money',
    message: 'invoice reminder failed',
    errorText:
        l10n.workspaceGenericError,
    action: () async {
      // PDF first — it captures its context-derived values before any
      // await (use_build_context_synchronously).
      final pdf = await buildReminderPdfFile(
        context,
        ref,
        invoice,
        level: level,
        reference: requireWorkspaceTaxReference(ref),
      );
      // The ORDER is the decision, so it lives in the command (#1532):
      // the letter goes out, and the level is recorded only if it did.
      final outcome = await sendReminder(
        record: () => recordReminder(
          repository: ref.read(invoiceCommandsProvider),
          requests: ref.read(openRequestsProvider),
          invoiceId: invoice.id,
          already: sent,
        ),
        share: ref.read(fileSharerProvider),
        level: level,
        bytes: Uint8List.fromList(pdf.bytes),
        fileName: pdf.fileName,
        message: message,
      );
      notSent = isReminderNotSent(outcome);
      // Anything but done or "not sent" is said by the guarded path.
      if (!notSent) valueOrThrow(outcome);
    },
  )) {
    return;
  }
  // Nothing left the device and nothing was recorded. "Reminder
  // recorded." would be false, and an error would be false too.
  if (notSent) {
    if (!context.mounted) return;
    AppSnack.info(
        context,
        l10n.invoiceReminderNotSent);
    return;
  }
  ref.invalidate(invoiceRemindersProvider);
  if (!context.mounted) return;
  AppSnack.success(context, l10n.invoiceReminded);
}


/// Matches an open invoice to its payment (0067) — the only way an invoice
/// closes and archives. Over/under payments resolve in the dialog; the
/// server re-validates and files the invoice_payment event (pending when a
/// validation rule exists). [paymentId] opens the dialog on that payment
/// (Payments to match passes the one of the card that was tapped).
Future<void> matchInvoiceToPayment(
  BuildContext context,
  WidgetRef ref,
  Invoice shown, {
  String? paymentId,
}) async {
  final invoice = await SentInvoice(context, ref).of(shown);
  if (invoice == null || !context.mounted) return;
  final l10n = context.l10n;
  final currency = appFormatOf(context).moneyIn(invoice.currency);
  // 0068 — the candidates: the member's registered payments (incl. settled
  // online payments) not yet consumed by another match.
  final invoiceQueries = ref.read(invoiceQueriesProvider);
  // A payment of either record of the customer settles it.
  final joined = await ref.read(joinedRecordsProvider.future);
  if (!context.mounted) return;
  final ledger = await ref
      .read(memberAccountQueriesProvider)
      .fetchLedger(invoice.memberId, joined: joined.recordsOf(joined.keptOf(invoice.memberId)));
  final matches = await ref.read(invoiceMatchesProvider.future);
  // #506/#3671 — the junction knows what EVERY match used of each payment.
  // #3349 — a credit moved to another member is no longer this member's
  // money: neither the original nor its reversal is offered. The one
  // definition of what is left (`paymentUseOf`).
  final workspace = ref.read(currentWorkspaceProvider).value;
  final use = workspace == null
      ? PaymentUse.none
      : await readPaymentUse(
          invoices: invoiceQueries,
          moves: ref.read(creditMoveCommandsProvider),
          workspaceId: workspace.id,
        );
  // #512 — a credit BAKED into an issued invoice was spent there, and
  // account credits (avoir excess) settle too; newest payment first by the
  // day the money moved (0070): `unmatchedPaymentsOf`, as Payments to match.
  final memberInvoices = await ref.read(invoicesProvider.future);
  // A payment is measured against what is STILL DUE: less the standing payments and the credit notes, as the server.
  final dueCents = invoiceBalanceOf(
    invoice,
    matches[invoice.id],
    all: memberInvoices,
    matches: matches,
  ).stillDueCents;
  // A credit that waits for an approval is on the account, and the server refuses it here: it is not offered.
  final payments = [
    for (final p in unmatchedPaymentsOf(
      memberId: invoice.memberId,
      ledger: ledger,
      use: use,
      invoices: memberInvoices,
      joined: joined,
    ))
      if (!p.waits) p,
  ];
  if (!context.mounted) return;
  // With nothing to match, the dialog leads to the form that records the payment on the invoice.
  final mayReceive = dueCents > 0 && ref.read(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);
  var receives = false;
  final choice = await showAppDialog<MatchChoice>(
    context: context,
    builder: (context) => MatchInvoiceDialog(
      dueCents: dueCents,
      currency: currency,
      payments: payments,
      selected: paymentId,
      onReceive: mayReceive ? () => receives = true : null,
    ),
  );
  if (!context.mounted) return;
  if (receives) {
    await InvoicePaymentForm.open(context, ref, invoice);
    return;
  }
  if (choice == null) return;
  var movedMeanwhile = false;
  if (!await runGuarded(
    context,
    domain: 'money',
    message: 'invoice match failed',
    errorText:
        l10n.workspaceGenericError,
    action: () async {
      try {
        await ref
            .read(invoiceCommandsProvider)
            .matchInvoice(
              invoiceId: invoice.id,
              paymentLedgerId: choice.paymentLedgerId,
              resolution: choice.resolution,
              note: choice.note,
            );
      } catch (e, st) {
        // #3349 — a stale screen: the credit was moved after the list was
        // read. Said in its own words, not as a generic failure.
        if (!CreditMoveCommands.refusedAsMoved(e)) {
          // trace-exempt: rethrown for the caller's runGuarded to trace.
          Error.throwWithStackTrace(e, st);
        }
        movedMeanwhile = true;
      }
    },
  )) {
    return;
  }
  if (movedMeanwhile) {
    if (context.mounted) AppSnack.error(context, l10n.invoiceMatchCreditMoved);
    return;
  }
  ref
    ..invalidate(invoiceMatchesProvider)
    ..invalidate(myAccountProvider)
    ..invalidate(invoicesProvider);
  invalidateBookingData(ref);
  if (!context.mounted) return;
  AppSnack.success(context, l10n.invoiceMatched);
}
