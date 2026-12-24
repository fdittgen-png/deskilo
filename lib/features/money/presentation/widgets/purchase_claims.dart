// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_approval_provider.dart';
import '../../providers/purchase_providers.dart';
import '../own_decision_words.dart';
import 'purchase_payables.dart';
import 'purchase_payment_dialogs.dart';
import 'purchase_release_dialog.dart';
import 'purchase_reverse_dialog.dart';

/// What the space owes for one document: each claim with the payments
/// recorded against it, and for who may, the reversal of a payment and the
/// release of a payable held for a variance (#4968).
class PurchaseClaimsSection extends ConsumerWidget {
  const PurchaseClaimsSection({
    required this.workspaceId,
    required this.claims,
    required this.canPay,
    this.canRelease = false,
    this.onCredit,
    super.key,
  });

  final String workspaceId;
  final List<PurchaseObligation> claims;
  final bool canPay;

  /// The signed-in person holds approveExpenses; the server decides again.
  final bool canRelease;

  /// Records the credit note of a held bill; null for whoever may record none.
  final VoidCallback? onCredit;

  Future<void> _release(BuildContext context, WidgetRef ref, PurchaseObligation claim) async {
    final done = await showReleaseDialog(context, workspaceId, claim);
    // Released or not, the claim is read again: a lost answer may have landed.
    ref
      ..invalidate(purchaseDecisionProvider)
      ..invalidate(purchaseDetailProvider)
      ..invalidate(payablesProvider(workspaceId));
    if (done != true || !context.mounted) return;
    AppSnack.success(context, context.l10n.purchasesReleaseSaved);
  }

  Future<void> _reverse(
    BuildContext context,
    WidgetRef ref,
    PurchaseObligation claim,
    SettlementAllocation payment,
  ) async {
    final done = await showReverseDialog(context, workspaceId, claim, payment);
    // Saved or not, the claim is read again: a lost answer may have landed.
    ref
      ..invalidate(purchaseDecisionProvider)
      ..invalidate(purchaseDetailProvider)
      ..invalidate(payablesProvider(workspaceId));
    if (done != true || !context.mounted) return;
    AppSnack.success(context, context.l10n.purchasesReverseSaved);
  }

  /// The claim's state, why it was released, for an approver the release of a held one (#4968), and for whom the next
  /// step waits when it is a decision on the reader's own.
  List<Widget> _claimHead(BuildContext context, WidgetRef ref, PurchaseObligation o) {
    final l10n = context.l10n;
    final filming = ref.watch(recordingPrivacyProvider);
    final live = payableLiveText(l10n, o, filming: filming);
    return [
      ListTile(
        key: ValueKey('purchase-claim-${o.id}'),
        contentPadding: EdgeInsets.zero,
        title: Text(claimStatusLabel(l10n, o, appFormatOf(context))),
        subtitle: o.hold.releaseReason.isEmpty ? null : Text(l10n.purchasesReleasedBecause(o.hold.releaseReason)),
        trailing: Text(appFormatOf(context).moneyIn(o.currency).formatMinor(o.amountCents)),
      ),
      if (payableWaits(o))
        Text(
          decisionWaitingText(l10n, o.own!.waits, filming: filming),
          key: ValueKey('purchase-claim-waiting-${o.id}'),
        ),
      if (live != null) Text(live, key: ValueKey('purchase-claim-live-${o.id}')),
      if (canRelease && o.releasable && o.stepAllowed)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: ValueKey('purchase-claim-release-${o.id}'),
            onPressed: () => _release(context, ref, o),
            icon: const Icon(Icons.lock_open_outlined),
            label: Text(ownActionLabel(l10n, l10n.purchasesReleaseAction, o.own?.rule)),
          ),
        ),
      if (onCredit case final record? when o.releasable && o.creditorKind == CreditorKind.supplier)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: ValueKey('purchase-claim-credit-${o.id}'),
            onPressed: record,
            icon: const Icon(Icons.assignment_return_outlined),
            label: Text(l10n.supplierCreditNoteRecord),
          ),
        ),
    ];
  }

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
          ..._claimHead(context, ref, o),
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
