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

/// Opens the form of a new supplier of [workspaceId] and answers the id to choose: the one it made, or the one already
/// there that the form met; null when it was left.
Future<String?> addSupplier(BuildContext context, WidgetRef ref, String workspaceId) async {
  final reference = workspaceTaxReference(ref);
  if (reference == null) {
    AppSnack.error(context, context.l10n.workspaceTaxContextNotReady);
    return null;
  }
  final command = ref.read(supplierCommandProvider);
  final existing = await ref.read(suppliersProvider(workspaceId).future);
  if (!context.mounted) return null;
  final lookupOn = MoneyViewData.gates(ref).supplierLookupOn;
  final result = await showSupplierDialog(
    context,
    null,
    reference: reference,
    business: (country: MoneyViewData.homeCountry(ref), lookupWorkspaceId: lookupOn ? workspaceId : null),
    existing: existing,
    onSave: (draft) => command.save(workspaceId, draft),
  );
  if (!context.mounted) return null;
  switch (result) {
    case null:
      return null;
    case SupplierDialogOpenExisting(:final supplier):
      return supplier.id;
    case SupplierDialogSaved(:final id):
      ref.invalidate(suppliersProvider(workspaceId));
      await ref.read(suppliersProvider(workspaceId).future);
      return id;
  }
}
