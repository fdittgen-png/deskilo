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
// says so; #5285 the two sides of a transfer between own accounts paired,
// proposed first; #5286 money in that brought back a payment out, proposed
// first when the bank says so. One request id per decision: a
// retry of the send never acts on a later decision of the same movement.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart' show BankLineKind;
import '../../providers/money_workspace_seam.dart';
import '../bank_labels.dart' show bankPayerName;
import '../customer_name_text.dart';
import 'bank_allocations_dialog.dart';
import 'bank_line_close_dialogs.dart';
import 'bank_line_dialogs.dart';
import 'bank_line_return_dialog.dart';
import 'bank_match_task.dart';
import 'bank_out_expected.dart' show recordExpectedBill;
import 'purchase_dialogs.dart' show showPurchaseBillDialog;
import 'purchases_sheet.dart' show showPurchaseDetail;

/// What a decision on a line reads: the [item], the [commands] that write it,
/// [others] the open invoices of its currency it is not suggested for,
/// [proposed] the invoice chosen beside it at the desk, [names] the members'
/// names for a payment that names none, and #5201 [bills] the space and
/// whether the person records supplier bills.
class BankLineAsk {
  const BankLineAsk({
    required this.commands,
    required this.item,
    required this.others,
    this.proposed,
    this.names = const {},
    this.bills,
  });

  final BankImportCommands commands;
  final BankWorkItem item;
  final List<OpenInvoice> others;
  final String? proposed;
  final Map<String, String> names;
  final ({String workspaceId, bool canRecordBill})? bills;

  StoredBankLine get line => item.line;
}

/// The write the person decided for the line of [ask], or null when they
/// decided nothing (or went to Invoices).
Future<Future<void> Function()?> askBankLineDecision(BuildContext context, BankLineAsk ask) async {
  final line = ask.line;
  final proposed = await _askProposals(context, ask);
  if (proposed.decided || !context.mounted) return proposed.write;
  // An invoice chosen beside the movement at the desk is matched at once.
  if (_showsAllocations(line) && ask.proposed == null) return _askAllocated(context, ask);
  switch (line.status) {
    case BankLineStatus.review:
      final duplicate = await showBankReviewDialog(context);
      if (duplicate == null) return null;
      return () => ask.commands.review(line, duplicate: duplicate);
    // BK1 (#5213) -- a line attached to a declared payment is detached, whatever the payment settled.
    case BankLineStatus.recorded || BankLineStatus.matched when line.isMoneyIn && line.declaredPayment != null:
      return _undoIn(context, ask, takeBack: false);
    case BankLineStatus.recorded when line.isCustomerPayment:
      return _askRecorded(context, ask);
    case BankLineStatus.open || BankLineStatus.recorded when line.isMoneyIn:
      return _match(context, ask, offerPayment: line.status == BankLineStatus.open);
    case BankLineStatus.open:
      return _askOut(context, ask.commands, ask.item, bills: ask.bills);
    case BankLineStatus.reconciled:
      return _askUndoOut(context, ask.commands, line);
    case BankLineStatus.payout || BankLineStatus.setAside:
      return _askReopen(context, ask);
    case BankLineStatus.matched when line.isMoneyIn:
      return _undoIn(context, ask, takeBack: false);
    case BankLineStatus.duplicate || BankLineStatus.recorded || BankLineStatus.pending || BankLineStatus.matched:
      return null;
  }
}

/// Whether opening [line] shows where its money went first: money in that paid an invoice, once the server says its
/// parts. From there a payment still partly free goes on to the match.
bool _showsAllocations(StoredBankLine line) =>
    line.isMoneyIn &&
    line.allocations.isNotEmpty &&
    (line.status == BankLineStatus.matched ||
        line.status == BankLineStatus.pending ||
        line.status == BankLineStatus.recorded);

/// Where the money of the line of [ask] went, then what the person chose: an invoice opened over the statement, an
/// undo, which asks its reason, or the match of what is still free.
Future<Future<void> Function()?> _askAllocated(BuildContext context, BankLineAsk ask) async {
  final next = await showBankAllocationsDialog(
    context,
    ask.line,
    canUndo: ask.line.status != BankLineStatus.pending,
  );
  if (next == null || !context.mounted) return null;
  switch (next) {
    case (step: BankAllocationsStep.openInvoice, invoiceId: final id?):
      openRecordOver(context, Routes.invoice(id));
      return null;
    case (step: BankAllocationsStep.undoPart, invoiceId: final id?):
      return _undoPart(context, ask, id);
    case (step: BankAllocationsStep.matchRest, invoiceId: _):
      return _match(context, ask, offerPayment: false);
    case (step: _, invoiceId: _):
      return _undoIn(context, ask, takeBack: false);
  }
}

/// What the line of [ask] paid on [invoiceId] undone alone, once the person said why.
Future<Future<void> Function()?> _undoPart(BuildContext context, BankLineAsk ask, String invoiceId) async {
  final line = ask.line;
  final parts = line.allocations.where((a) => a.invoiceId == invoiceId);
  final cents = parts.fold(0, (sum, a) => sum + a.amountCents);
  final undo = await showBankUndoDialog(
    context,
    ask: BankUndoAsk(
      ofMatch: true,
      part: (number: parts.first.number, amount: appFormatOf(context).moneyIn(line.currency).formatMinor(cents)),
    ),
  );
  if (undo == null) return null;
  return () => ask.commands.unallocate(line, invoiceId: invoiceId, reason: undo.reason);
}

/// What the proposals of a line decided: [decided] when the person confirmed one ([write]) or cancelled; not when
/// they decide otherwise, or nothing was proposed.
typedef _Proposed = ({bool decided, Future<void> Function()? write});

/// The other side proposed for the line of [ask]: #5286 the payment out it brought back, first when the bank's label
/// says a direct debit was returned; #5285 the other side of a transfer between own accounts; else the return.
Future<_Proposed> _askProposals(BuildContext context, BankLineAsk ask) async {
  final line = ask.line;
  final comesBack = line.returnCandidates.isNotEmpty;
  final returnFirst = comesBack && line.kind == BankLineKind.returnedDirectDebit;
  if (returnFirst) {
    final back = await _askReturn(context, ask);
    if (back.decided || !context.mounted) return back;
  }
  if (line.pairCandidates.isNotEmpty && line.pairedLine == null) {
    final pair = await showBankPairDialog(context, line);
    if (pair == null || !context.mounted) return (decided: true, write: null);
    if (pair.other case final other?) {
      final requestId = newRequestId();
      return (decided: true, write: () => ask.commands.pair(line, other: other, requestId: requestId));
    }
  }
  if (comesBack && !returnFirst && context.mounted) return _askReturn(context, ask);
  return (decided: false, write: null);
}

/// #5286 -- the payment out the line of [ask] brought back: [decided] when the person confirmed one ([write]) or
/// cancelled; not when they decide otherwise.
Future<_Proposed> _askReturn(BuildContext context, BankLineAsk ask) async {
  final choice = await showBankReturnDialog(context, ask.line);
  if (choice == null) return (decided: true, write: null);
  final original = choice.original;
  if (original == null) return (decided: false, write: null);
  final requestId = newRequestId();
  return (
    decided: true,
    write: () => ask.commands.returnPayment(ask.line, original: original, reason: choice.reason, requestId: requestId),
  );
}

/// Money in, matched to an invoice through the match task.
Future<Future<void> Function()?> _match(BuildContext context, BankLineAsk ask, {required bool offerPayment}) async {
  final choice = await showBankMatchTask(
    context,
    line: ask.line,
    suggestions: ask.item.suggestions,
    others: ask.others,
    proposed: ask.proposed,
    offerPayment: offerPayment,
  );
  if (choice == null || !context.mounted) return null;
  return _matchChosen(context, ask.commands, ask.line, choice);
}

/// Money in undone: a match, a customer's payment taken back, or BK1 (#5213) a line detached from a declared payment.
Future<Future<void> Function()?> _undoIn(BuildContext context, BankLineAsk ask, {required bool takeBack}) async {
  final line = ask.line;
  final detach = line.declaredPayment != null;
  final undo = await showBankUndoDialog(
    context,
    ask: BankUndoAsk(
      ofMatch: !takeBack && !detach,
      takeBack: takeBack,
      link: detach ? BankLinkUndo.detach : null,
    ),
  );
  if (undo == null) return null;
  final requestId = newRequestId();
  return () => ask.commands.unmatchIn(line, reason: undo.reason, requestId: requestId);
}

/// #5136 L3 -- a customer's payment with no invoice yet: matched here, taken back, or assigned in Invoices.
Future<Future<void> Function()?> _askRecorded(BuildContext context, BankLineAsk ask) async {
  final line = ask.line;
  final name = bankPayerName(context.l10n, line, ask.names);
  return switch (await showBankRecordedDialog(context, line: line, name: name)) {
    BankRecordedNext.match when context.mounted => _match(context, ask, offerPayment: false),
    BankRecordedNext.takeBack when context.mounted => _undoIn(context, ask, takeBack: true),
    BankRecordedNext.openInvoices when context.mounted => _goToInvoices(context),
    _ => null,
  };
}

/// #5136 L9 -- a payout's arrival or a movement set aside is reopened with a reason.
Future<Future<void> Function()?> _askReopen(BuildContext context, BankLineAsk ask) async {
  final undo = await showBankUndoDialog(context, ask: const BankUndoAsk(reopen: true));
  if (undo == null) return null;
  final requestId = newRequestId();
  return () => ask.commands.reopen(ask.line, reason: undo.reason, requestId: requestId);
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

/// Money out: reconciled with a payment reported as made, or (L5) paying an open bill; #5201 the supplier's bill
/// recorded from it or opened; #5202 one of its payments undone; #5203 the bill of what a contract expects.
Future<Future<void> Function()?> _askOut(
  BuildContext context,
  BankImportCommands commands,
  BankWorkItem item, {
  ({String workspaceId, bool canRecordBill})? bills,
}) async {
  final line = item.line;
  final workspaceId = bills?.workspaceId ?? '';
  final choice = await showBankOutDialog(
    context,
    line,
    canRecordBill: (bills?.canRecordBill ?? false) && workspaceId.isNotEmpty,
    suggested: item.suggestedBill,
  );
  if (choice == null || !context.mounted) return null;
  switch (choice.next) {
    case BankOutNext.recordBill:
      final saved = await showPurchaseBillDialog(context, workspaceId, proposal: item.billProposal);
      // The bill is saved by its own dialog: the list is read again.
      return saved == true ? () async {} : null;
    case BankOutNext.openBill:
      if (line.lineBill case final bill?) await showPurchaseDetail(context, workspaceId, bill.purchaseId);
      return null;
    case BankOutNext.undo:
      return _askUndoOut(context, commands, line);
    case null:
      break;
  }
  if (!context.mounted) return null;
  // #5203 -- what a contract expects: the supplier's bill recorded from the line, then matched to it.
  if (choice.expected case final expected?) return recordExpectedBill(context, workspaceId, line, expected);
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
    ask: BankUndoAsk(
      offerBillReversal: line.billPayment,
      link: line.isRefund ? BankLinkUndo.refund : null,
      // #5202 -- a movement that carries several payments asks which one.
      several: line.payments.length > 1 ? (payments: line.payments, currency: line.currency) : null,
    ),
  );
  if (undo == null) return null;
  final requestId = newRequestId();
  // BK1 (#5204) -- a refund's movement is opened again; the refund stays recorded.
  if (line.isRefund) return () => commands.unreconcileRefund(line, reason: undo.reason, requestId: requestId);
  final payment = undo.paymentId;
  return undo.reverseBill
      ? () => commands.reverseBillPayment(line, reason: undo.reason, requestId: requestId, paymentId: payment)
      : () => commands.unreconcileOut(line, reason: undo.reason, requestId: requestId, paymentId: payment);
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
              items: [for (final m in members) (m.id, customerNameText(context.l10n, names[m.id]))],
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
