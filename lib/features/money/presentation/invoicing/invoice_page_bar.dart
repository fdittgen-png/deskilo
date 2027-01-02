// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-d -- the invoice page's bottom bar: the one main action under
// the thumb (Payment received, Confirm / Not received, Match the payment,
// Pay back, the e-invoice to fix) and what may follow it (Share reminder n
// once it is late). While one action runs, every
// action of the bar waits: a second tap never sends a second call.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../../../../core/ui/kit/kit_action_button.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/domain/left_out_invoice.dart';
import '../../../events/presentation/left_out_words.dart';
import '../../application/confirmed_payment.dart';
import '../../application/receivables.dart';
import '../../application/unassigned_money.dart';
import '../../providers/credit_move_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show WorkspacePermission, joinedRecordsProvider, myPermissionsProvider;
import '../../providers/pay_back_providers.dart';
import '../../providers/payments_left_open_provider.dart';
import '../invoice_actions.dart';
import '../widgets/invoice_detail_sheet.dart' as sheet show InvoiceAction;
import '../widgets/invoice_journey_view.dart';
import 'invoice_page_parts.dart';
import 'invoice_payment_sheet.dart';
import 'invoicing_reads.dart' show paymentFormWaysProvider;
import 'pay_back_sheet.dart';

class InvoicePageBar extends ConsumerStatefulWidget {
  const InvoicePageBar({
    super.key,
    required this.invoice,
    required this.receivable,
    required this.today,
    required this.mode,
  });

  final Invoice invoice;
  final Receivable receivable;

  /// The business's calendar day.
  final DateTime today;
  final ReminderMode mode;

  @override
  ConsumerState<InvoicePageBar> createState() => _InvoicePageBarState();
}

class _InvoicePageBarState extends ConsumerState<InvoicePageBar> {
  /// True while an action of the bar runs: every action waits for it.
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Confirm or Not received on the customer's declared payment. A yes
  /// that leaves the payment waiting for other approvers says so and
  /// matches nothing; only an approved payment is matched.
  Future<void> _decide(
    Invoice invoice,
    Receivable r, {
    required bool accept,
  }) async {
    final l = context.l10n;
    final decision = ref.read(declaredPaymentDecisionProvider);
    final before = {...?ref.read(paymentsLeftOpenProvider(invoice.workspaceId)).value?.map((left) => left.key)};
    var decided = DeclaredPaymentDecided.ended;
    final done = await runGuarded(
      context,
      domain: 'money',
      message: 'declared payment decision failed',
      errorText: l.invoicePageDecisionRefused,
      action: () async {
        decided = await decision(ref, r.declaredEventId!, accept: accept);
      },
    );
    if (!done || !mounted) return;
    if (!accept) {
      AppSnack.info(
        context,
        decided == DeclaredPaymentDecided.waitsForOthers
            ? l.invoicePageDecisionRecorded
            : l.invoicePageMarkedNotReceived,
      );
      return;
    }
    switch (decided) {
      case DeclaredPaymentDecided.waitsForOthers:
        AppSnack.info(context, l.invoicePageApprovalRecorded);
        return;
      case DeclaredPaymentDecided.ended:
        AppSnack.info(context, l.invoicePageConfirmed);
        return;
      case DeclaredPaymentDecided.approved:
        break;
    }
    // Approved: when it pays the open amount exactly, it settles this
    // invoice in the same gesture; otherwise the bar now offers "Match the
    // payment" and the person chooses.
    final outcome = await _matchConfirmed(invoice, r);
    if (!mounted) return;
    switch (outcome) {
      case ConfirmOutcome.matched:
        AppSnack.success(context, l.invoicePageConfirmedMatched);
      case ConfirmOutcome.awaitsApproval:
        AppSnack.info(context, l.invoicePageConfirmedAwaitsApproval);
      case ConfirmOutcome.confirmedOnly:
        final open = await _leftOpen(invoice, before);
        if (mounted) AppSnack.info(context, [l.invoicePageConfirmed, ?open].join('\n'));
    }
  }

  /// Which invoices the payment confirmed a moment ago did not reach, and why: what the list holds beyond [before]. Null
  /// when it reached them all; said as not known when the list cannot be read.
  Future<String?> _leftOpen(Invoice invoice, Set<String> before) async {
    final l = context.l10n;
    try {
      final now = await ref.refresh(paymentsLeftOpenProvider(invoice.workspaceId).future);
      return leftOutAfterApproval(l, [
        for (final left in now)
          if (!before.contains(left.key))
            LeftOutInvoice(invoiceId: left.invoiceId, number: left.number, reason: left.reason),
      ]);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'what a confirmed payment left open was not read', error: e, stackTrace: st);
      return leftOutAfterApproval(l, null);
    }
  }

  /// After a confirmation, matches the confirmed payment to [invoice] when
  /// it pays the open amount exactly: what came of it, read back from the
  /// server. A refusal is said in the server's words and the bar keeps
  /// "Match the payment".
  Future<ConfirmOutcome> _matchConfirmed(Invoice invoice, Receivable r) async {
    final matches = await ref.read(invoiceMatchesProvider.future);
    if (!mounted) return ConfirmOutcome.confirmedOnly;
    final declared = ref
        .read(invoiceEventFactsProvider)(invoice, matches[invoice.id])
        .declaration;
    final amount = declared?.amountCents ?? 0;
    if (amount != r.openMinor) return ConfirmOutcome.confirmedOnly;
    final business = ref.read(invoicingBusinessProvider);
    var outcome = ConfirmOutcome.confirmedOnly;
    final done = await runGuarded(
      context,
      domain: 'money',
      message: 'match after confirmation failed',
      errorText: context.l10n.invoicePageMatchRefused,
      action: () async {
        final accounts = ref.read(memberAccountQueriesProvider);
        final joined = await ref.read(joinedRecordsProvider.future);
        final ledger = await accounts.fetchLedger(
          invoice.memberId,
          joined: joined.recordsOf(joined.keptOf(invoice.memberId)),
        );
        // One definition of what is left of a payment, moved credits included.
        final use = await readPaymentUse(
          invoices: ref.read(invoiceQueriesProvider),
          moves: ref.read(creditMoveCommandsProvider),
          workspaceId: business.id,
        );
        final payment = confirmedPaymentFor(
          ledger,
          records: joined.recordsOf(joined.keptOf(invoice.memberId)),
          amountCents: amount,
          invoiceCurrency: invoice.currency,
          accountCurrency: business.currency,
          use: use,
        );
        if (payment == null) return;
        await ref
            .read(invoiceCommandsProvider)
            .matchInvoice(
              invoiceId: invoice.id,
              paymentLedgerId: payment,
              resolution: MatchResolution.exact,
            );
        outcome = ConfirmOutcome.matched;
      },
    );
    ref
      ..invalidate(invoiceMatchesProvider)
      ..invalidate(invoicesProvider);
    if (!done || outcome == ConfirmOutcome.confirmedOnly) {
      return ConfirmOutcome.confirmedOnly;
    }
    // The match as the server now has it: settled, or waiting for its
    // second approval (0067).
    final now = await ref.read(invoiceMatchesProvider.future);
    return outcomeOfMatch(now[invoice.id]);
  }

  /// Paying [invoice], a credit note, back: at rest while what is due is read
  /// again, and offered only once it is known that no other payout waits.
  Widget? _payBack(AppLocalizations l, Invoice invoice) {
    final read = ref.watch(payBackReadProvider);
    if (read.waitOf(invoice.id) != PayBackWait.none) return null;
    final rests = _busy || read.isRefreshing || ref.watch(shownInvoicesProvider).isLoading;
    return KitActionButton(
      key: const ValueKey('invoice-page-refund'),
      label: l.payBackAction,
      showProgress: false,
      onPressed: rests ? null : () => _run(() => payBackCreditNote(context, ref, invoice)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final invoice = widget.invoice;
    final r = widget.receivable;
    // While an action runs, every action of the bar is off.
    VoidCallback? guard(Future<void> Function() action) =>
        _busy ? null : () => _run(action);
    // The kit button holds itself busy while its action runs (#3679); the
    // bar's own flag keeps the OTHER actions off meanwhile.
    Widget filled(String key, String label, Future<void> Function() action) =>
        KitActionButton(
          key: ValueKey(key),
          label: label,
          showProgress: false,
          onPressed: _busy ? null : () => _run(action),
        );
    if (r.paymentDeclared && r.declaredEventId != null) {
      return BottomActionBar(
        actions: [
          OutlinedButton(
            key: const ValueKey('invoice-page-not-received'),
            onPressed: guard(() => _decide(invoice, r, accept: false)),
            child: Text(l.invoicePageNotReceived, textAlign: TextAlign.center),
          ),
          filled(
            'invoice-page-confirm',
            l.invoicePageConfirm,
            () => _decide(invoice, r, accept: true),
          ),
        ],
      );
    }
    // One main button; what comes after it is outlined.
    Widget button(String key, String label, Future<void> Function() action, {required bool main}) => main
        ? filled(key, label, action)
        : OutlinedButton(
            key: ValueKey(key),
            onPressed: guard(action),
            child: Text(label, textAlign: TextAlign.center),
          );
    final actions = pageActionsOf(
      r,
      widget.today,
      widget.mode,
      mayIssue: ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices),
    );
    // Read here, so that the form can propose the way used last when it opens.
    if (actions.contains(InvoiceAction.receivePayment)) ref.watch(paymentFormWaysProvider);
    Widget? shown(InvoiceAction action, {required bool main}) => switch (action) {
      InvoiceAction.receivePayment => button(
        'invoice-page-receive',
        l.invoicePaymentReceived,
        () => InvoicePaymentForm.open(context, ref, invoice),
        main: main,
      ),
      InvoiceAction.shareReminder => button(
        'invoice-page-remind',
        l.invoicePageShareReminder(r.reminderDueLevel ?? 1),
        () => remindInvoice(context, ref, invoice),
        main: main,
      ),
      InvoiceAction.match => filled(
        'invoice-page-match',
        l.invoicePageMatch,
        () => matchInvoiceToPayment(context, ref, invoice),
      ),
      InvoiceAction.payOutRefund => _payBack(l, invoice),
      InvoiceAction.fix => filled(
        'invoice-page-einvoice',
        l.invoicePageMoreEInvoice,
        () => InvoicePageActions.run(
          context,
          ref,
          sheet.InvoiceAction.eInvoice,
          invoice,
        ),
      ),
      _ => null,
    };
    final buttons = [
      for (final (i, action) in actions.indexed) ?shown(action, main: i == 0),
    ];
    // The bar has its main button last, under the thumb.
    return buttons.isEmpty
        ? const SizedBox.shrink()
        : BottomActionBar(actions: buttons.reversed.toList());
  }
}
