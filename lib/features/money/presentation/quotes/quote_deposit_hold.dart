// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the rest of a quote cannot be invoiced yet because of its deposit: the deposit invoice named, how its payment
// stands, and for who may issue invoices the ways out.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart' show visitRecordOver;
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/quote_deposit.dart';
import '../../providers/bank_statement_providers.dart' show WorkspaceFeature, enabledFeaturesSyncProvider;
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show WorkspacePermission, myPermissionsProvider;
import '../invoicing/credit_notes_off_seam.dart';
import '../invoicing/invoice_credit_note_sheet.dart';
import '../invoicing/invoice_payment_sheet.dart';
import '../invoicing/invoicing_reads.dart' show paymentFormWaysProvider;
import '../widgets/collective_invoice_line.dart';

/// What [deposit] holds up on the sheet that invoices the rest, with the ways out.
class QuoteDepositHold extends ConsumerWidget {
  const QuoteDepositHold({
    super.key,
    required this.hold,
    required this.deposit,
    required this.keys,
    required this.enabled,
    required this.onReturned,
  });

  final DepositHold hold;
  final QuoteDeposit deposit;

  /// The sheet the words stand on, before each of its keys (`quote-convert`, `order-invoice`).
  final String keys;

  /// Whether a way may be taken now; not while the sheet waits for an answer.
  final bool enabled;

  /// Called when the person comes back from a way, whatever they did there.
  final Future<void> Function() onReturned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final invoices = ref.watch(shownInvoicesProvider).settled;
    final invoice = invoices?.where((i) => i.id == deposit.invoiceId).firstOrNull;
    final mayIssue = ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);
    // Read here, so that the form can propose what is due and the way of paying used last when it opens.
    ref
      ..watch(invoiceMatchesProvider)
      ..watch(paymentFormWaysProvider);
    return Column(
      key: ValueKey('$keys-deposit-hold'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Text(_words(context, l10n)),
        if (deposit.collective case final collective? when hold == DepositHold.unpaid)
          CollectiveInvoiceLine(
            collective: collective,
            said: (number) => number == null ? l10n.depositInCollectiveUnnamed : l10n.depositInCollective(number),
            keys: '$keys-deposit',
            onOpen: enabled ? (page) => unawaited(_take(ref, () => visitRecordOver(context, page))) : null,
          ),
        if (mayIssue && invoice != null && invoices != null) ...[
          if (_paymentMissing)
            OutlinedButton(
              key: ValueKey('$keys-deposit-record'),
              onPressed: enabled ? () => _take(ref, () => InvoicePaymentForm.open(context, ref, invoice)) : null,
              child: Text(l10n.moneyRecordPayment),
            ),
          if (_cancelHelps && depositCreditOffered(ref))
            OutlinedButton(
              key: ValueKey('$keys-deposit-credit'),
              onPressed: enabled ? () => _take(ref, () => credit(context, ref, invoice, invoices)) : null,
              child: Text(l10n.depositHoldCancel),
            ),
        ],
      ],
    );
  }

  /// Whether a payment can be recorded on the deposit invoice: money is due that nobody has recorded yet, and no collective
  /// invoice takes it.
  bool get _paymentMissing =>
      hold == DepositHold.unpaid && deposit.collective == null && (deposit.state == QuoteDepositState.unpaid || deposit.state == QuoteDepositState.partly);

  /// Whether cancelling the deposit invoice frees the rest; one that was paid meanwhile holds nothing up any more.
  bool get _cancelHelps => hold == DepositHold.exceeds || deposit.state != QuoteDepositState.paid;

  /// The sentence: which invoice, and how its payment stands.
  String _words(BuildContext context, AppLocalizations l10n) {
    if (hold == DepositHold.exceeds) return l10n.depositHoldExceeds(deposit.number);
    final format = appFormatOf(context);
    final due = format.money(
      deposit.dueCents,
      currency: deposit.currency.isEmpty ? format.currencyCode : deposit.currency,
    );
    return switch (deposit.state) {
      QuoteDepositState.unpaid => l10n.depositHoldUnpaid(deposit.number, due),
      QuoteDepositState.partly when !deposit.amountsKnown => l10n.depositHoldCheckAgain(deposit.number),
      QuoteDepositState.partly => l10n.depositHoldPartly(deposit.number, due),
      QuoteDepositState.awaitingApproval => l10n.depositHoldAwaiting(deposit.number),
      // paid between the check and this reading, or a word of a newer server
      QuoteDepositState.paid || QuoteDepositState.givenUp || QuoteDepositState.unknown => l10n.depositHoldCheckAgain(deposit.number),
    };
  }

  /// Goes the way [open] leads, then has the quote and its order read again before the sheet checks its invoice again.
  Future<void> _take(WidgetRef ref, Future<void> Function() open) async {
    final saved = SavedTables(ref, const ['customer_quote_deposits']);
    await open();
    await saved.readAgain();
    await onReturned();
  }

  /// Opens the credit note of [invoice] against [all], filled with everything that is left of it.
  static Future<void> credit(BuildContext context, WidgetRef ref, Invoice invoice, Iterable<Invoice> all) async {
    if (!_creditOn(ref.read(enabledFeaturesSyncProvider)) &&
        !(await ref.read(creditNotesSwitchOnProvider)?.call(context, ref) ?? false)) {
      return;
    }
    if (!context.mounted) return;
    await InvoiceCreditNoteSheet(context, invoice, all, whole: true).show();
  }
}

/// Whether a credit note can be made: they are on, or can be switched on right here.
bool depositCreditOffered(WidgetRef ref) =>
    _creditOn(ref.watch(enabledFeaturesSyncProvider)) || ref.watch(creditNotesSwitchOnProvider) != null;

/// Whether credit notes are among the [features] that are on.
bool _creditOn(Set<WorkspaceFeature> features) => features.contains(WorkspaceFeature.invoiceCreditNotes);
