// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom an open debit went to, among the suppliers of the business.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/trace/trace_logger.dart';
import '../../domain/bank/bank_records.dart' show BankBillProposal;
import '../../providers/supplier_providers.dart';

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
