// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The partial delivery of the Demo's businesses, groups and customers in memory, with the server's own rules: the most
// specific level that says something wins, only a billing customer has a word of its own, and whoever manages the
// customers sets it. A refusal carries the server's code.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import 'demo_orders_domain.dart';

/// The partial delivery policies of the Demo's businesses.
class FakeSalesPolicyRepository implements SalesPolicyRepository {
  FakeSalesPolicyRepository({required this.mayManage, required this.isCustomer, required this.groupIdOf});

  /// Whether the signed-in person manages the billing customers.
  final bool Function() mayManage;

  /// Whether a subject is a billing customer of the business.
  final bool Function(String workspaceId, String subjectId) isCustomer;

  /// The group a customer is in; null: none.
  final String? Function(String workspaceId, String subjectId) groupIdOf;
  final Map<(SalesPolicyScope, String), bool> _said = {};

  /// What the business itself says; null: the default holds.
  bool? Function() business = () => null;

  /// An error the next call raises, once (a refusal or a transport failure).
  Object? failNext;

  /// Lets the group or the customer [id] say [allowed], or inherit (null), as a seed or a test sets it.
  void say(SalesPolicyScope scope, String id, {required bool? allowed}) {
    if (allowed == null) {
      _said.remove((scope, id));
    } else {
      _said[(scope, id)] = allowed;
    }
  }

  /// What holds for the group or the customer [id] of [workspaceId], or for the business.
  PartialDelivery holds(String workspaceId, SalesPolicyScope scope, String? id) {
    final ofBusiness = PartialDelivery.standard.under(SalesPolicySource.workspace, own: business());
    final inherited = PartialDelivery(allowed: ofBusiness.allowed, source: ofBusiness.source);
    if (scope == SalesPolicyScope.workspace || id == null) return inherited;
    if (scope == SalesPolicyScope.group) return inherited.under(SalesPolicySource.group, own: _said[(scope, id)]);
    if (!isCustomer(workspaceId, id)) return inherited;
    final group = holds(workspaceId, SalesPolicyScope.group, groupIdOf(workspaceId, id));
    return PartialDelivery(allowed: group.allowed, source: group.source)
        .under(SalesPolicySource.customer, own: _said[(scope, id)]);
  }

  void _check() {
    final failure = failNext;
    failNext = null;
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
  }

  @override
  Future<PartialDelivery> partialDelivery(String workspaceId, SalesPolicyScope scope, String? id) async {
    _check();
    return holds(workspaceId, scope, id);
  }

  /// What the customers and groups say of the delivery charges, as a seed or a test sets it; the others inherit.
  final Map<(SalesPolicyScope, String), bool> charges = {};

  /// What the business itself says of the delivery charges; null: they are allowed.
  bool? Function() businessCharges = () => null;

  @override
  Future<PartialDelivery> deliveryCharges(String workspaceId, SalesPolicyScope scope, String? id) async {
    _check();
    return holdsCharges(workspaceId, scope, id);
  }

  /// What holds for the delivery charges of the group or the customer [id] of [workspaceId], or for the business.
  PartialDelivery holdsCharges(String workspaceId, SalesPolicyScope scope, String? id) {
    final group = scope == SalesPolicyScope.customer && id != null ? groupIdOf(workspaceId, id) : id;
    // each level reads what holds above it, never that level's own word as if it were its own
    PartialDelivery below(PartialDelivery held, SalesPolicySource source, {required bool? own}) =>
        PartialDelivery(allowed: held.allowed, source: held.source).under(source, own: own);
    final business = PartialDelivery.standard.under(SalesPolicySource.workspace, own: businessCharges());
    final ofGroup = below(business, SalesPolicySource.group, own: charges[(SalesPolicyScope.group, group ?? '')]);
    return scope == SalesPolicyScope.customer
        ? below(ofGroup, SalesPolicySource.customer, own: charges[(scope, id ?? '')])
        : ofGroup;
  }

  @override
  Future<void> setPolicy(
    String workspaceId,
    SalesPolicy policy,
    SalesPolicyScope scope,
    String id, {
    required bool? allowed,
  }) async {
    _check();
    if (!mayManage()) throw const PostgrestException(message: 'refused', code: DkCode.dkn01);
    if (scope == SalesPolicyScope.customer && !isCustomer(workspaceId, id)) {
      throw const PostgrestException(message: 'refused', code: DkCode.dku04);
    }
    switch (policy) {
      case SalesPolicy.partialDelivery:
        say(scope, id, allowed: allowed);
      case SalesPolicy.deliveryCharges when allowed == null:
        charges.remove((scope, id));
      case SalesPolicy.deliveryCharges:
        charges[(scope, id)] = allowed!;
    }
  }
}
