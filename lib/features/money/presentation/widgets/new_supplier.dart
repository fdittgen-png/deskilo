// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new supplier made from the field that picks one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../providers/supplier_providers.dart';
import '../invoice_actions.dart' show workspaceTaxReference;
import '../screens/money_view_data.dart';
import 'supplier_dialogs.dart';

/// A field that picks a supplier of [workspaceId], drawn by [builder] with the way to a new one: null for whoever may not
/// add one.
class WithNewSupplier extends ConsumerWidget {
  const WithNewSupplier({super.key, required this.workspaceId, required this.onMade, required this.builder});

  final String workspaceId;

  /// Told the id to choose: of the supplier that was made, or of the one already there that the form met.
  final ValueChanged<String> onMade;
  final Widget Function(Future<void> Function()? add) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      builder(MoneyViewData.mayManagePurchases(ref) ? () => _add(context, ref) : null);

  /// Opens the form of a new supplier and hands on the id to choose, unless the form was left.
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final reference = workspaceTaxReference(ref);
    if (reference == null) {
      AppSnack.error(context, context.l10n.workspaceTaxContextNotReady);
      return;
    }
    final command = ref.read(supplierCommandProvider);
    final existing = await ref.read(suppliersProvider(workspaceId).future);
    if (!context.mounted) return;
    final lookupOn = MoneyViewData.gates(ref).supplierLookupOn;
    final result = await showSupplierDialog(
      context,
      null,
      reference: reference,
      business: (country: MoneyViewData.homeCountry(ref), lookupWorkspaceId: lookupOn ? workspaceId : null),
      existing: existing,
      onSave: (draft) => command.save(workspaceId, draft),
    );
    if (!context.mounted) return;
    switch (result) {
      case null:
        return;
      case SupplierDialogOpenExisting(:final supplier):
        onMade(supplier.id);
      case SupplierDialogSaved(:final id):
        ref.invalidate(suppliersProvider(workspaceId));
        await ref.read(suppliersProvider(workspaceId).future);
        if (context.mounted) onMade(id);
    }
  }
}
