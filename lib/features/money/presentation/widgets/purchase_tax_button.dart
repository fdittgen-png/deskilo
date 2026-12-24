// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "State the VAT to deduct": the way from a bill whose VAT is missing to the sheet that states it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../providers/credit_providers.dart';
import 'purchase_tax_sheet.dart';

/// The button for who approves expenses; for everybody else, and while the document is not [approved], a chip that says what is
/// missing and who can state it.
class PurchaseTaxButton extends ConsumerWidget {
  const PurchaseTaxButton({required this.workspaceId, required this.purchaseId, this.approved = true, super.key});

  final String workspaceId;
  final String purchaseId;
  final bool approved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (!approved || !ref.watch(purchaseApprovalAccessProvider(workspaceId))) {
      return ReadOnlyChip(
        key: ValueKey('purchase-tax-missing-$purchaseId'),
        avatar: const Icon(Icons.rule_outlined, size: 18),
        label: approved ? l10n.purchaseTaxMissing : l10n.purchaseTaxMissingOpen,
      );
    }
    return OutlinedButton.icon(
      key: ValueKey('purchase-tax-state-$purchaseId'),
      onPressed: () => showAppSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => PurchaseTaxSheet(workspaceId: workspaceId, purchaseId: purchaseId),
      ),
      icon: const Icon(Icons.rule_outlined, size: 18),
      label: Text(l10n.purchaseTaxState),
    );
  }
}
