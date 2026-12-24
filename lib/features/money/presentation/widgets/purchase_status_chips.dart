// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2577 C2 — the three answers of a purchase document side by side, each in
// its own words: approved or not, settled or not, qualified or not.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_status.dart';
import '../../domain/purchase_tax_start.dart';
import '../../providers/credit_providers.dart';
import 'purchase_labels.dart';
import 'purchase_tax_button.dart';

String _settlement(AppLocalizations l10n, PurchaseSettlement s) => switch (s) {
  PurchaseSettlement.nothingOwed => l10n.purchaseSettlementNothingOwed,
  PurchaseSettlement.owedOnceApproved => l10n.purchaseSettlementOnceApproved,
  PurchaseSettlement.unpaid => l10n.purchaseSettlementUnpaid,
  PurchaseSettlement.partlySettled => l10n.purchaseSettlementPartly,
  PurchaseSettlement.settled => l10n.purchaseSettlementSettled,
};

String _qualification(AppLocalizations l10n, PurchaseQualification q) =>
    switch (q) {
      PurchaseQualification.qualified => l10n.purchaseQualified,
      PurchaseQualification.needsReview => l10n.purchaseNeedsReview,
      PurchaseQualification.taxNotQualified => l10n.purchaseTaxNotQualified,
      PurchaseQualification.unverified => l10n.purchaseUnverified,
    };

/// Document, settlement and accounting of [detail], as three chips; of a bill, whose state has a line of its own, only an
/// accounting that asks for something. A missing VAT has the way to state it instead of the chip. A business that charges no VAT reads nothing about a tax it does not deduct.
class PurchaseStatusChips extends ConsumerWidget {
  const PurchaseStatusChips({super.key, required this.workspaceId, required this.detail});

  final String workspaceId;

  final PurchaseDetail detail;

  /// Whether what is missing is the deductible share of a VAT.
  static bool aboutTax(PurchaseStatus status) => status.qualification == PurchaseQualification.taxNotQualified;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final chargesVat = ref.watch(businessChargesVatProvider);
    final status = purchaseStatusOf(detail);
    final isBill = detail.summary.kind == PurchaseKind.bill;
    // what is in order, or filed before there were documents (said below), asks nothing of a bill
    final asks = !isBill || status.qualification == PurchaseQualification.needsReview || aboutTax(status);
    final taxMissing = chargesVat && purchaseTaxToState(detail) != null;
    Widget chip(String key, IconData icon, String label) => ReadOnlyChip(
      key: ValueKey(key),
      avatar: Icon(icon, size: 18),
      label: label,
      compact: true,
    );
    return Wrap(
      key: ValueKey(isBill ? 'purchase-accounting' : 'purchase-state'),
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        if (!isBill) chip(
          'purchase-chip-approval',
          Icons.fact_check_outlined,
          purchaseStateLabel(
            l10n,
            detail.summary.state,
            wire: detail.summary.stateWire,
          ),
        ),
        if (!isBill) chip(
          'purchase-chip-settlement',
          Icons.account_balance_wallet_outlined,
          _settlement(l10n, status.settlement),
        ),
        if ((!taxMissing || status.qualification == PurchaseQualification.needsReview) && (chargesVat || !aboutTax(status)) && asks)
          chip(
            'purchase-chip-qualification',
            Icons.rule_outlined,
            _qualification(l10n, status.qualification),
          ),
        if (taxMissing)
          PurchaseTaxButton(
            workspaceId: workspaceId,
            purchaseId: detail.summary.id,
            approved: status.approval == PurchaseApproval.approved,
          ),
      ],
    );
  }
}
