// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 / #5136 -- what a person decides for one movement, asked in the
// dialog or task its state calls for, and the write it comes to: a review;
// money in matched to an invoice or (L3) taken as a customer's payment with
// no invoice yet; a customer's payment assigned in Invoices, matched here or
// taken back; money out reconciled with a payment reported as made or (L5)
// paying an open bill; money in the arrival of a provider's payout (L6); any
// movement set aside (L8); BK1 money in attached to a payment a customer
// declared (#5213) and money out the refund paid on a credit note (#5204); and
// each undone with a reason, a bill's payment reversed with it when the person
// says so. One request id per decision: a
// retry of the send never acts on a later decision of the same movement.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../providers/money_workspace_seam.dart';
import 'bank_line_close_dialogs.dart';
import 'bank_line_dialogs.dart';
import 'bank_match_task.dart';

/// The write the person decided for [item], or null when they decided
/// nothing (or went to Invoices). [others]: the open invoices of its
/// currency it is not suggested for; [proposed]: the invoice chosen beside it
/// at the desk; [names]: the members' names, for a payment that names none.
Future<Future<void> Function()?> askBankLineDecision(
  BuildContext context, {
  required BankImportCommands commands,
  required BankWorkItem item,
  required List<OpenInvoice> others,
  String? proposed,
  Map<String, String> names = const {},
}) async {
  final line = item.line;
  Future<Future<void> Function()?> match({required bool offerPayment}) async {
    final choice = await showBankMatchTask(
      context,
      line: line,
      suggestions: item.suggestions,
      others: others,
      proposed: proposed,
      offerPayment: offerPayment,
    );
    if (choice == null || !context.mounted) return null;
    return _matchChosen(context, commands, line, choice);
  }

  Future<Future<void> Function()?> undoIn({required bool takeBack}) async {
    // BK1 (#5213) -- a line attached to a declared payment is detached: the invoices stay settled.
    final detach = line.declaredPayment != null;
    final undo = await showBankUndoDialog(
      context,
      ofMatch: !takeBack && !detach,
      takeBack: takeBack,
      link: detach ? BankLinkUndo.detach : null,
    );
    if (undo == null) return null;
    final requestId = newRequestId();
    return () => commands.unmatchIn(line, reason: undo.reason, requestId: requestId);
  }

  switch (line.status) {
    case BankLineStatus.review:
      final duplicate = await showBankReviewDialog(context);
      if (duplicate == null) return null;
      return () => commands.review(line, duplicate: duplicate);
    // BK1 (#5213) -- a line attached to a declared payment is detached, whatever the payment settled.
    case BankLineStatus.recorded || BankLineStatus.matched when line.isMoneyIn && line.declaredPayment != null:
      return undoIn(takeBack: false);
    case BankLineStatus.recorded when line.isCustomerPayment:
      final name = line.paymentMemberName.isEmpty ? (names[line.paymentMemberId] ?? '') : line.paymentMemberName;
      return switch (await showBankRecordedDialog(context, line: line, name: name)) {
        BankRecordedNext.match when context.mounted => match(offerPayment: false),
        BankRecordedNext.takeBack when context.mounted => undoIn(takeBack: true),
        BankRecordedNext.openInvoices when context.mounted => _goToInvoices(context),
        _ => null,
      };
    case BankLineStatus.open || BankLineStatus.recorded when line.isMoneyIn:
      return match(offerPayment: line.status == BankLineStatus.open);
    case BankLineStatus.open:
      return _askOut(context, commands, line);
    case BankLineStatus.reconciled:
      return _askUndoOut(context, commands, line);
    // #5136 L9 -- a payout's arrival or a movement set aside is reopened with a reason.
    case BankLineStatus.payout || BankLineStatus.setAside:
      final undo = await showBankUndoDialog(context, reopen: true);
      if (undo == null) return null;
      final requestId = newRequestId();
      return () => commands.reopen(line, reason: undo.reason, requestId: requestId);
    case BankLineStatus.matched when line.isMoneyIn:
      return undoIn(takeBack: false);
    case BankLineStatus.duplicate || BankLineStatus.recorded || BankLineStatus.pending || BankLineStatus.matched:
      return null;
  }
}

/// What the match task's [choice] sends for money in.
Future<Future<void> Function()?> _matchChosen(
  BuildContext context,
  BankImportCommands commands,
  StoredBankLine line,
  BankMatchChoice choice,
) async {
  final other = choice.other;
  if (other != null) return _askOther(context, commands, line, other);
  // BK1 (#5213) -- the payment the customer declared: the line is attached to it.
  final declared = choice.declared;
  if (declared != null) {
    final requestId = newRequestId();
    return () => commands.attachDeclared(line, payment: declared, requestId: requestId);
  }
  final invoice = choice.invoice;
  if (invoice == null) return null;
  return () => commands.confirm(
    line,
    invoiceId: invoice.id,
    dueCents: invoice.dueCents,
    overResolution: choice.overResolution,
    note: choice.note,
  );
}

Future<void> Function()? _goToInvoices(BuildContext context) {
  context.go(Routes.invoices);
  return null;
}

/// Money out: reconciled with a payment reported as made, or (L5) paying an open bill.
Future<Future<void> Function()?> _askOut(BuildContext context, BankImportCommands commands, StoredBankLine line) async {
  final choice = await showBankOutDialog(context, line);
  if (choice == null || !context.mounted) return null;
  if (choice.setAside) return _askSetAside(context, commands, line);
  // BK1 (#5204) -- the refund paid on a credit note.
  final refund = choice.refund;
  if (refund != null) {
    final requestId = newRequestId();
    return () => commands.reconcileRefund(line, refund: refund, requestId: requestId);
  }
  final bill = choice.bill;
  if (bill != null) {
    final requestId = newRequestId();
    return () => commands.payBill(line, bill: bill, requestId: requestId);
  }
  return () => commands.reconcileOut(line, outgoingPaymentId: choice.paymentId!);
}

/// #5136 -- money in that settles no invoice: a customer's payment (L3), a payout's arrival (L6) or set aside (L8).
Future<Future<void> Function()?> _askOther(
  BuildContext context,
  BankImportCommands commands,
  StoredBankLine line,
  BankOtherEnd other,
) async {
  switch (other) {
    case BankOtherEnd.payment:
      final memberId = await showBankPayerDialog(context);
      if (memberId == null) return null;
      final requestId = newRequestId();
      return () => commands.takeAsPayment(line, memberId: memberId, requestId: requestId);
    case BankOtherEnd.payout:
      final payout = await showBankPayoutDialog(context, line);
      if (payout == null) return null;
      final requestId = newRequestId();
      return () => commands.linkPayout(line, payout: payout, requestId: requestId);
    case BankOtherEnd.setAside:
      return _askSetAside(context, commands, line);
  }
}

/// #5136 L8 -- any open movement set aside, with its kind and note.
Future<Future<void> Function()?> _askSetAside(
  BuildContext context,
  BankImportCommands commands,
  StoredBankLine line,
) async {
  final aside = await showBankSetAsideDialog(context);
  if (aside == null) return null;
  final requestId = newRequestId();
  return () => commands.setAside(line, kind: aside.kind, note: aside.note, requestId: requestId);
}

/// A reconciled movement out undone: the link alone, or with the bill's payment it made.
Future<Future<void> Function()?> _askUndoOut(
  BuildContext context,
  BankImportCommands commands,
  StoredBankLine line,
) async {
  final undo = await showBankUndoDialog(
    context,
    offerBillReversal: line.billPayment,
    link: line.isRefund ? BankLinkUndo.refund : null,
  );
  if (undo == null) return null;
  final requestId = newRequestId();
  // BK1 (#5204) -- a refund's movement is opened again; the refund stays recorded.
  if (line.isRefund) return () => commands.unreconcileRefund(line, reason: undo.reason, requestId: requestId);
  return undo.reverseBill
      ? () => commands.reverseBillPayment(line, reason: undo.reason, requestId: requestId)
      : () => commands.unreconcileOut(line, reason: undo.reason, requestId: requestId);
}

/// #5136 L3 -- where a customer's payment with no invoice goes next.
@visibleForTesting
enum BankRecordedNext { openInvoices, match, takeBack }

/// #5136 L3 -- a customer's payment with no invoice: assigned in Invoices,
/// matched here, or taken back. Null when the person leaves it.
@visibleForTesting
Future<BankRecordedNext?> showBankRecordedDialog(
  BuildContext context, {
  required StoredBankLine line,
  required String name,
}) => showAppDialog<BankRecordedNext>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(line.currency);
    return AlertDialog(
      title: Text(l10n.bankLineCustomerPayment(name)),
      content: Text(l10n.bankRecordedBody(money.formatMinor(line.amountCents), name)),
      actions: [
        TextButton(
          key: const ValueKey('bank-recorded-take-back'),
          onPressed: () => Navigator.of(context).pop(BankRecordedNext.takeBack),
          child: Text(l10n.bankRecordedTakeBack),
        ),
        TextButton(
          key: const ValueKey('bank-recorded-match'),
          onPressed: () => Navigator.of(context).pop(BankRecordedNext.match),
          child: Text(l10n.bankRecordedMatch),
        ),
        FilledButton(
          key: const ValueKey('bank-recorded-invoices'),
          onPressed: () => Navigator.of(context).pop(BankRecordedNext.openInvoices),
          child: Text(l10n.bankRecordedOpenInvoices),
        ),
      ],
    );
  },
);

/// #5136 L3 -- the customer whose payment money in is; null when cancelled.
@visibleForTesting
Future<String?> showBankPayerDialog(BuildContext context) =>
    showAppDialog<String>(context: context, builder: (_) => const _BankPayerDialog());

class _BankPayerDialog extends ConsumerStatefulWidget {
  const _BankPayerDialog();

  @override
  ConsumerState<_BankPayerDialog> createState() => _BankPayerDialogState();
}

class _BankPayerDialogState extends ConsumerState<_BankPayerDialog> {
  String? _member;
  String? _error;

  void _submit() {
    final member = _member;
    if (member == null) {
      setState(() => _error = context.l10n.bankPayerRequired);
      return;
    }
    Navigator.of(context).pop(member);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final names =
        ref.watch(memberNamesProvider).value ??
        const <String, String>{}; // empty-ok: names are labels; an unread one is left blank, never a figure
    final membersRead = ref.watch(workspaceMembersProvider);
    // The choices are offered only from a list that was read.
    final standIn = ReadsAnswer.of([membersRead]).standIn(onRetry: () => ref.invalidate(workspaceMembersProvider));
    if (standIn != null) return AlertDialog(content: standIn);
    // Someone still in the space: the server refuses a member who left.
    final members = [
      for (final m in membersRead.requireValue)
        if (m.status != MemberStatus.exited && !m.isKiosk) m,
    ]..sort((a, b) => compareNames(names[a.id] ?? '', names[b.id] ?? ''));
    return AlertDialog(
      title: Text(l10n.bankPayerTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.bankPayerBody),
            const FormGap.small(),
            AppDropdownField<String>(
              key: const ValueKey('bank-payer-member'),
              label: l10n.invoicingColCustomer,
              error: _error,
              value: _member,
              items: [for (final m in members) (m.id, names[m.id] ?? m.id)],
              onChanged: (id) => setState(() {
                _member = id;
                _error = null;
              }),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-payer-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(key: const ValueKey('bank-payer-confirm'), onPressed: _submit, child: Text(l10n.bankPayerConfirm)),
      ],
    );
  }
}
