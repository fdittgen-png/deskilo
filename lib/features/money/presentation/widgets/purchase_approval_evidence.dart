// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5002 -- the note of a purchase opened for a decision, which reads no evidence: who may open the purchase itself is
// told where its evidence is; anyone else, that it is not shown here and whom to ask.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../domain/money_tool_rights.dart';
import '../screens/money_view_data.dart';

/// The approval view's evidence note.
class PurchaseApprovalEvidenceNote extends ConsumerWidget {
  const PurchaseApprovalEvidenceNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayOpen = MoneyViewData.purchasePermissionNames(ref).any(MoneyToolRights.purchaseEvidence.contains);
    return Text(
      mayOpen ? l10n.purchaseApprovalEvidenceOnPurchasesPage : l10n.purchaseApprovalEvidenceUnavailable,
      key: const ValueKey('purchase-approval-evidence-unavailable'),
    );
  }
}
