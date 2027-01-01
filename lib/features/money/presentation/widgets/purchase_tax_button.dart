// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "State the VAT to deduct": the way from a bill whose VAT is missing to the sheet that states it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/credit_providers.dart';
import 'purchase_tax_sheet.dart';

/// Opens the sheet that states the VAT of [purchaseId]: what the button does, and the action of a row in the table.
Future<void> showPurchaseTaxSheet(BuildContext context, {required String workspaceId, required String purchaseId}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => PurchaseTaxSheet(workspaceId: workspaceId, purchaseId: purchaseId),
);

/// A small mark in a row of the purchases table for a bill whose VAT is missing. Its words say what is missing and who
/// can state it, or that the document is not [approved] yet. A records table measures it and reads its words.
Widget purchaseVatMissingMark(AppLocalizations l10n, {required bool approved, Key? key}) {
  final words = approved ? l10n.purchaseTaxMissing : l10n.purchaseTaxMissingOpen;
  return Tooltip(
    key: key,
    message: words,
    excludeFromSemantics: true,
    child: Icon(Icons.rule_outlined, size: 18, semanticLabel: words),
  );
}

/// The button for who approves expenses; for everybody else, and while the document is not [approved], a chip that says what is
/// missing and who can state it. Nothing in a business that charges no VAT: it deducts none.
class PurchaseTaxButton extends ConsumerWidget {
  const PurchaseTaxButton({required this.workspaceId, required this.purchaseId, this.approved = true, super.key});

  final String workspaceId;
  final String purchaseId;
  final bool approved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (!ref.watch(businessChargesVatProvider)) return const SizedBox.shrink();
    if (!approved || !ref.watch(purchaseApprovalAccessProvider(workspaceId))) {
      return ReadOnlyChip(
        key: ValueKey('purchase-tax-missing-$purchaseId'),
        avatar: const Icon(Icons.rule_outlined, size: 18),
        label: approved ? l10n.purchaseTaxMissing : l10n.purchaseTaxMissingOpen,
      );
    }
    return OutlinedButton.icon(
      key: ValueKey('purchase-tax-state-$purchaseId'),
      onPressed: () => showPurchaseTaxSheet(context, workspaceId: workspaceId, purchaseId: purchaseId),
      icon: const Icon(Icons.rule_outlined, size: 18),
      label: Text(l10n.purchaseTaxState),
    );
  }
}
