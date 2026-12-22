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
import '../../providers/purchase_decision_provider.dart';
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
    super.key,
  });

  final String workspaceId;
  final List<PurchaseObligation> claims;
  final bool canPay;

  /// The signed-in person holds approveExpenses; the server decides again.
  final bool canRelease;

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
          decisionWaitingText(l10n, o.own!.waits, filming: ref.watch(recordingPrivacyProvider)),
          key: ValueKey('purchase-claim-waiting-${o.id}'),
        ),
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
    ];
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
            ListTile(
              key: ValueKey('allocation-${a.id}'),
              contentPadding: const EdgeInsets.only(left: AppSpacing.md),
              dense: true,
              title: Text(
                a.isCredit
                    ? l10n.purchasesCreditLine(
                        appFormatOf(context).moneyIn(o.currency).formatMinor(a.amountCents),
                        a.reference,
                      )
                    : a.isOffset
                    ? l10n.purchasesOffsetLine(
                        appFormatOf(context).moneyIn(o.currency).formatMinor(a.amountCents),
                        a.reference,
                      )
                    : a.isReversal
                    ? l10n.purchasesReversalLine(
                        appFormatOf(context).moneyIn(o.currency)
                            .formatMinor(a.amountCents.abs()),
                      )
                    : l10n.purchasesPaymentLine(
                        appFormatOf(context).moneyIn(o.currency).formatMinor(a.amountCents),
                        a.paidOn == null
                            ? ''
                            : appFormatOf(context).dates(DateShape.date).format(a.paidOn!),
                        paymentMethodLabel(l10n, a.method),
                      ),
              ),
              subtitle: a.reversed ? Text(l10n.purchasesPaymentReversed) : null,
              trailing:
                  canPay && a.reversible && o.reversalAllowed && o.appliedInvoice == null
                  ? TextButton(
                      key: ValueKey('allocation-reverse-${a.id}'),
                      onPressed: () => _reverse(context, ref, o, a),
                      child: Text(ownActionLabel(l10n, l10n.purchasesReverseAction, o.mine ? o.own?.rule : null)),
                    )
                  : null,
            ),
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
