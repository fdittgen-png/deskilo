// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../features/money/domain/purchase.dart';
import '../../../features/money/domain/supplier_balance.dart';
import 'purchase_repository.dart';

/// Demo reads the same in-memory obligations its purchase flow mutates.
class FakeSupplierBalanceRepository implements SupplierBalanceRepository {
  FakeSupplierBalanceRepository({
    required this.workspaceId,
    required this.purchases,
  });

  final String workspaceId;
  final FakePurchaseRepository purchases;

  void _checkWorkspace(String requested) {
    if (requested != workspaceId) throw StateError('unknown workspace');
  }

  @override
  Future<List<SupplierBalance>> fetchBalances(String requested) async {
    _checkWorkspace(requested);
    final totals = <(String, String), int>{};
    final held = <(String, String), int>{};
    for (final row in purchases.payables) {
      final obligation = row.obligation;
      if (obligation.creditorKind != CreditorKind.supplier ||
          obligation.state == ObligationState.cancelled) {
        continue;
      }
      final key = (obligation.creditorId, obligation.currency);
      totals[key] = (totals[key] ?? 0) + obligation.remainingCents;
      if (obligation.state == ObligationState.held) {
        held[key] = (held[key] ?? 0) + obligation.remainingCents;
      }
    }
    return [
      for (final MapEntry(key: (supplier, currency), value: amount)
          in totals.entries)
        SupplierBalance(
          supplierId: supplier,
          currency: currency,
          remainingCents: amount,
          heldCents: held[(supplier, currency)] ?? 0,
        ),
    ];
  }
}
