// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person who manages the billing customers does to the partial delivery of a customer group or a customer.
import '../../../core/trace/guarded.dart';
import '../domain/sales_policy.dart';

/// Sets whether a customer group or a customer may be delivered in parts.
class SalesPolicyCommands {
  const SalesPolicyCommands(this._repository);

  final SalesPolicyRepository _repository;

  /// Allows or stops partial delivery for the group or the customer [id], or leaves it to the level above (null).
  /// Whether it was kept.
  Future<bool> setPartialDelivery(
    String workspaceId,
    SalesPolicyScope scope,
    String id, {
    required bool? allowed,
  }) async =>
      await guardSave(
        domain: 'money',
        message: 'set partial delivery failed',
        action: () => _repository.setPartialDelivery(workspaceId, scope, id, allowed: allowed),
        problem: (_) => _failed,
      ) ==
      null;

  static const _failed = 'failed';
}
