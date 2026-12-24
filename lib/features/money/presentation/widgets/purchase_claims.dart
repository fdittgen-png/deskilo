// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../own_decision_words.dart';
import 'purchase_payables.dart';
import 'purchase_payment_dialogs.dart';
import 'purchase_release_dialog.dart';
import 'purchase_reverse_dialog.dart';
import 'supplier_credit_use.dart';

/// What the space owes for one document: each claim with the payments
/// recorded against it, for who may the reversal of a payment, and the next
/// step of each claim where the page does not offer it beside the state.
class PurchaseClaimsSection extends ConsumerWidget {
  const PurchaseClaimsSection({
    required this.workspaceId,
    required this.claims,
    required this.canPay,
    this.canRelease = false,
    this.onCredit,
    this.stepsAbove = false,
    super.key,
  });

  final String workspaceId;
  final List<PurchaseObligation> claims;
  final bool canPay;

  /// The signed-in person holds approveExpenses; the server decides again.
  final bool canRelease;

  /// Records the credit note of a held bill; null for whoever may record none.
  final VoidCallback? onCredit;

  /// Whether the page offers the next step of each claim beside its state already; the claims then only tell what happened.
  final bool stepsAbove;

  Future<void> _reverse(
    BuildContext context,
    WidgetRef ref,
    PurchaseObligation claim,
    SettlementAllocation payment,
  ) async {
    final saves = SavedTables(ref, const ['purchase_documents']);
    final done = await showReverseDialog(context, workspaceId, claim, payment);
    // Saved or not, the claim is read again: a lost answer may have landed.
    await saves.readAgain();
    if (done != true || !context.mounted) return;
    AppSnack.success(context, context.l10n.purchasesReverseSaved);
  }

  /// Where the claim [o] stands and why it was released.
  Widget _claimTile(BuildContext context, PurchaseObligation o) => ListTile(
    key: ValueKey('purchase-claim-${o.id}'),
    contentPadding: EdgeInsets.zero,
    title: Text(claimStatusLabel(context.l10n, o, appFormatOf(context))),
    subtitle: o.hold.releaseReason.isEmpty ? null : Text(context.l10n.purchasesReleasedBecause(o.hold.releaseReason)),
    trailing: Text(appFormatOf(context).moneyIn(o.currency).formatMinor(o.amountCents)),
  );

  /// What the allocation [a] of the claim [o] was: a credit note, an offset, a reversal or a payment, with its amount.
  String _allocationText(BuildContext context, PurchaseObligation o, SettlementAllocation a) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    String amount(int cents) => format.moneyIn(o.currency).formatMinor(cents);
    if (a.isCredit) return l10n.purchasesCreditLine(amount(a.amountCents), a.reference);
    if (a.isOffset) return l10n.purchasesOffsetLine(amount(a.amountCents), a.reference);
    if (a.isReversal) return l10n.purchasesReversalLine(amount(a.amountCents.abs()));
    final paidOn = a.paidOn;
    return l10n.purchasesPaymentLine(
      amount(a.amountCents),
      paidOn == null ? '' : format.dates(DateShape.date).format(paidOn),
      paymentMethodLabel(l10n, a.method),
    );
  }

  /// One allocation of the claim [o], with its reversal for whoever may take it back.
  Widget _allocationTile(BuildContext context, WidgetRef ref, PurchaseObligation o, SettlementAllocation a) {
    final l10n = context.l10n;
    final reversible = canPay && a.reversible && o.reversalAllowed && o.appliedInvoice == null;
    return ListTile(
      key: ValueKey('allocation-${a.id}'),
      contentPadding: const EdgeInsets.only(left: AppSpacing.md),
      dense: true,
      title: Text(_allocationText(context, o, a)),
      subtitle: a.reversed ? Text(l10n.purchasesPaymentReversed) : null,
      trailing: reversible
          ? TextButton(
              key: ValueKey('allocation-reverse-${a.id}'),
              onPressed: () => _reverse(context, ref, o, a),
              child: Text(ownActionLabel(l10n, l10n.purchasesReverseAction, o.mine ? o.own?.rule : null)),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.lg),
        // #5002 -- a supplier's bill is paid, a member's expense reimbursed
        Text(
          _claimsTitle(l10n, claims),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final o in claims) ...[
          if (!stepsAbove || !o.releasable) _claimTile(context, o),
          if (!stepsAbove) PurchaseClaimSteps(workspaceId: workspaceId, claim: o, canRelease: canRelease, onCredit: onCredit),
          for (final a in o.allocations)
            _allocationTile(context, ref, o, a),
        ],
      ],
    );
  }
}

/// #5002 -- a member's expense is reimbursed, a supplier's bill paid; both on one document, what is owed.
String _claimsTitle(AppLocalizations l10n, List<PurchaseObligation> claims) =>
    claims.every((c) => c.creditorKind == CreditorKind.member)
    ? l10n.purchasesClaimsTitle
    : claims.every((c) => c.creditorKind == CreditorKind.supplier)
    ? l10n.purchasesClaimsTitleSupplier
    : l10n.purchasesClaimsTitleMixed;

/// The next step of the claim [claim], for whoever may take it: its payment, or what the supplier owes used for it, the two ways out of a hold (release it, or
/// record the credit note), and for whom the step waits when it is a decision on the reader's own.
class PurchaseClaimSteps extends ConsumerWidget {
  const PurchaseClaimSteps({
    required this.workspaceId,
    required this.claim,
    this.canPay = false,
    this.canRelease = false,
    this.onCredit,
    super.key,
  });

  final String workspaceId;
  final PurchaseObligation claim;

  /// The signed-in person records payments; the server decides again.
  final bool canPay;

  /// The signed-in person holds approveExpenses; the server decides again.
  final bool canRelease;

  /// Records the credit note of a held bill; null for whoever may record none.
  final VoidCallback? onCredit;

  /// Opens the dialog [ask] and reads the claim again, saved or not: a lost answer may have landed. [done] is said once
  /// it was saved.
  Future<void> _step(BuildContext context, WidgetRef ref, Future<bool?> Function() ask, String done) async {
    final saves = SavedTables(ref, const ['purchase_documents']);
    final saved = await ask();
    await saves.readAgain();
    if (saved == true && context.mounted) AppSnack.success(context, done);
  }

  /// Asks how much of [credit] pays the bill, reads the claim again, and says what the supplier still owes of the [owed]
  /// they owed in this currency before.
  Future<void> _useCredit(BuildContext context, WidgetRef ref, SupplierCredit credit, int owed) async {
    final saves = SavedTables(ref, const ['purchase_documents']);
    final used = await showSupplierCreditDialog(context, workspaceId, claim, credit);
    await saves.readAgain();
    if (used == null || !context.mounted) return;
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(claim.currency);
    final supplier = credit.supplierName ?? claim.creditorName ?? l10n.purchasesSupplier;
    AppSnack.success(
      context,
      used < owed
          ? l10n.supplierCreditUsedOwes(money.formatMinor(used), supplier, money.formatMinor(owed - used))
          : l10n.supplierCreditUsedUp(money.formatMinor(used), supplier),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final o = claim;
    final filming = ref.watch(recordingPrivacyProvider);
    final live = payableLiveText(l10n, o, filming: filming);
    final credit = o.releasable && o.creditorKind == CreditorKind.supplier ? onCredit : null;
    final owed = appFormatOf(context).moneyIn(o.currency).formatMinor(o.remainingCents);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (payableWaits(o))
          Text(decisionWaitingText(l10n, o.own!.waits, filming: filming), key: ValueKey('purchase-claim-waiting-${o.id}')),
        if (live != null) Text(live, key: ValueKey('purchase-claim-live-${o.id}')),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            if (canPay && o.payable && o.stepAllowed)
              FilledButton.icon(
                key: ValueKey('purchase-claim-pay-${o.id}'),
                onPressed: () => _step(context, ref, () => showReimbursementDialog(context, workspaceId, o), l10n.purchasesPaySaved),
                icon: const Icon(Icons.payments_outlined),
                label: Text(ownActionLabel(l10n, l10n.purchasesPayAction, o.own?.rule)),
              ),
            if (canRelease && o.releasable && o.stepAllowed)
              OutlinedButton.icon(
                key: ValueKey('purchase-claim-release-${o.id}'),
                onPressed: () => _step(context, ref, () => showReleaseDialog(context, workspaceId, o), l10n.purchasesReleaseSaved),
                icon: const Icon(Icons.lock_open_outlined),
                label: Text(ownActionLabel(l10n, l10n.purchasesReleaseOwe(owed), o.own?.rule)),
              ),
            if (credit != null)
              OutlinedButton.icon(
                key: ValueKey('purchase-claim-credit-${o.id}'),
                onPressed: credit,
                icon: const Icon(Icons.assignment_return_outlined),
                label: Text(l10n.supplierCreditNoteRecord),
              ),
          ],
        ),
        if (canPay && o.payable && o.stepAllowed && o.creditorKind == CreditorKind.supplier)
          SupplierCreditOffer(
            workspaceId: workspaceId,
            claim: o,
            onUse: (credit, owedCents) => _useCredit(context, ref, credit, owedCents),
          ),
      ],
    );
  }
}
