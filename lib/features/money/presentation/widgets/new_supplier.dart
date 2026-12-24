// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new supplier made from the field that picks one.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/business_link.dart' show NewLinkedRecordKind;
import '../../providers/supplier_providers.dart';
import '../invoice_actions.dart' show workspaceTaxReference;
import '../screens/money_view_data.dart';
import 'new_from_code.dart';
import 'supplier_dialogs.dart';
import 'supplier_save_step.dart' show SuppliersCompared, supplierOwnLabel;

/// What the form of a supplier compares a new one with, the true suppliers of [workspaceId] also while filming, and how
/// its messages name one of them: as the pages show it.
Future<SuppliersCompared> suppliersToCompare(WidgetRef ref, String workspaceId) async {
  final shownRead = ref.read(suppliersProvider(workspaceId).future)
    ..ignore(); // awaited below; a read that failed is told once, by the line that waits first
  final sent = await ref.read(suppliersAsSentProvider(workspaceId).future);
  final labels = {for (final s in await shownRead) s.id: supplierOwnLabel(s)};
  // one the pages do not show yet is named by its number alone
  return (existing: sent, labelOf: (Supplier s) => labels[s.id] ?? s.number);
}

/// Makes a new supplier of [workspaceId], from the field that picks one and from the search.
class NewSupplierFlow {
  const NewSupplierFlow(this._ref, {required this.workspaceId});

  final WidgetRef _ref;
  final String workspaceId;

  /// Opens the form and gives the id of the supplier that was made, or of the one already there that the form met; null
  /// when the form was left.
  Future<String?> add(BuildContext context) async {
    final reference = workspaceTaxReference(_ref);
    if (reference == null) {
      AppSnack.error(context, context.l10n.workspaceTaxContextNotReady);
      return null;
    }
    final command = _ref.read(supplierCommandProvider);
    final compared = await suppliersToCompare(_ref, workspaceId);
    if (!context.mounted) return null;
    final lookupOn = MoneyViewData.gates(_ref).supplierLookupOn;
    final byCode = NewByCode(_ref, workspaceId: workspaceId, kind: NewLinkedRecordKind.supplier);
    final result = await showSupplierDialog(
      context,
      null,
      reference: reference,
      business: (country: MoneyViewData.homeCountry(_ref), lookupWorkspaceId: lookupOn ? workspaceId : null, byCode: byCode.ask),
      compared: compared,
      onSave: (draft) => command.save(workspaceId, draft),
    );
    if (!context.mounted) return null;
    switch (result) {
      case null:
        return null;
      case SupplierDialogOpenExisting(:final supplier):
        return supplier.id;
      case SupplierDialogLinked(:final record):
        byCode.tell(context, record);
        return _read(record.recordId);
      case SupplierDialogSaved(:final id):
        return _read(id);
    }
  }

  /// Reads the suppliers again, now with the one made, and gives its [id].
  Future<String> _read(String id) async {
    _ref.invalidate(suppliersProvider(workspaceId));
    await _ref.read(suppliersProvider(workspaceId).future);
    return id;
  }
}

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
    final id = await NewSupplierFlow(ref, workspaceId: workspaceId).add(context);
    if (id != null && context.mounted) onMade(id);
  }
}
