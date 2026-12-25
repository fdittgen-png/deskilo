// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom an open debit went to, among the suppliers of the business.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../domain/bank/bank_records.dart' show BankBillProposal;
import '../../domain/purchase_order.dart';
import '../../providers/purchase_order_providers.dart';
import '../../providers/supplier_providers.dart';
import 'purchase_bill_order_field.dart' show billMayCharge;

/// The one active supplier the payee of [proposal] names; null when none or several do, or when they could not be read: the
/// person then chooses it in the form.
Future<String?> supplierOfPayee(WidgetRef ref, String workspaceId, BankBillProposal proposal) async {
  try {
    final all = await ref.read(suppliersAsSentProvider(workspaceId).future);
    return proposal.supplierAmong([for (final s in all) if (s.isActive) (id: s.id, name: s.name)]);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the supplier of the bank line was not proposed', error: e, stackTrace: st);
    return null;
  }
}

/// The one order of [workspaceId] that a bill may charge and whose number stands in what the bank wrote on [proposal]; null
/// when none or several do, when orders are switched off, or when they could not be read.
Future<PurchaseOrder?> orderNamedBy(WidgetRef ref, String workspaceId, BankBillProposal proposal) async {
  if (proposal.text.trim().isEmpty) return null;
  if (!featureOn(ref.read(enabledFeatureKeysProvider), purchaseOrdersKey, byDefault: false)) return null;
  try {
    final all = await ref.read(purchaseOrdersProvider(workspaceId).future);
    final named = [for (final o in all) if (billMayCharge(o) && proposal.names(o.shownNumber ?? '')) o];
    return named.length == 1 ? named.single : null;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the order named by the bank line was not proposed', error: e, stackTrace: st);
    return null;
  }
}
