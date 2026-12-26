// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether an order may be delivered in parts: what each level of the business says (the business, a customer group, a
// customer, an order, one line of it) and which level's word holds. The most specific level that says something wins;
// the server works that out, and this file only reads its answers and keeps what a person sets.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// The level whose word holds, by the word the server names it with.
enum SalesPolicySource {
  line('line'),
  order('order'),
  customer('customer'),
  group('group'),
  workspace('workspace'),

  /// Nobody said anything: the default of the app.
  standard('default'),

  /// A level this app does not know: [PartialDelivery.sourceWord] keeps the server's word for it.
  unknown('');

  const SalesPolicySource(this.wire);

  /// The server's word.
  final String wire;

  /// The level [wire] names: [standard] when the server names none, [unknown] for a word this app does not know.
  static SalesPolicySource of(String? wire) => wire == null
      ? standard
      : values.where((s) => s != unknown && s.wire == wire).firstOrNull ?? unknown;
}

/// What a business, a customer group, a customer, an order and a line of it can each allow or stop.
enum SalesPolicy {
  /// Whether an order may be delivered in parts.
  partialDelivery(SalesPolicies.partialDeliveryKey, 'partial-delivery'),

  /// Whether an order gets delivery charges.
  deliveryCharges(SalesPolicies.deliveryChargesKey, 'delivery-charges');

  const SalesPolicy(this.wire, this.slug);

  /// The server's word.
  final String wire;

  /// The word the keys of its controls hold.
  final String slug;
}

/// What holds at one level: whether partial delivery is [allowed], which level says so, and what the level itself says
/// ([own]; null when it inherits).
@immutable
class PartialDelivery {
  const PartialDelivery({required this.allowed, required this.source, this.sourceWord, this.own});

  /// Reads `allowed`, `source` and `own` of [r]; an absent object says what holds before any level says something.
  factory PartialDelivery.fromJson(JsonReader? r) {
    final word = r?.stringOrNull('source');
    return PartialDelivery(
      allowed: r?.boolOr('allowed', fallback: true) ?? true,
      source: SalesPolicySource.of(word),
      sourceWord: word,
      own: switch (r?.raw('own')) { final bool said => said, _ => null },
    );
  }

  /// Reads the partial delivery of `sales_policies_v1`'s answer.
  factory PartialDelivery.fromPolicies(Object? raw) => PartialDelivery.fromJson(
    JsonReader.of(raw, context: 'sales policies').objectOrNull(SalesPolicies.partialDeliveryKey),
  );

  /// Reads the delivery charges of `sales_policies_v1`'s answer, which says them in the same shape.
  factory PartialDelivery.chargesFromPolicies(Object? raw) => PartialDelivery.fromJson(
    JsonReader.of(raw, context: 'sales policies').objectOrNull(SalesPolicies.deliveryChargesKey),
  );

  /// What holds before any level says something.
  static const standard = PartialDelivery(allowed: true, source: SalesPolicySource.standard);

  final bool allowed;
  final SalesPolicySource source;

  /// The server's own word for [source], which says what an unknown level is; null when it was not read from a server.
  final String? sourceWord;
  final bool? own;

  /// What holds one level below this one, where [own] is said by [source]; this answer when it says nothing.
  PartialDelivery under(SalesPolicySource source, {required bool? own}) =>
      own == null ? this : PartialDelivery(allowed: own, source: source, own: own);
}

/// The policies an order or one of its lines carries, as the `policies` key holds them: each on, off or not said. Every
/// key read is kept, also one this app does not show, so a save gives back what it did not touch.
@immutable
class SalesPolicies {
  const SalesPolicies([this._said = const {}]);

  /// Reads the `policies` of a header or a line; nothing for anything that is no object.
  factory SalesPolicies.fromJson(Object? raw) {
    final r = JsonReader.orEmpty(raw, context: key);
    return SalesPolicies({
      for (final policy in r.json.keys)
        if (r.raw(policy) case final bool said) policy: said,
    });
  }

  /// The key an order's header and a line hold their policies under.
  static const key = 'policies';

  /// The server's word for partial delivery.
  static const partialDeliveryKey = 'partial_delivery';

  /// The server's word for delivery charges.
  static const deliveryChargesKey = 'delivery_charges';

  final Map<String, bool> _said;

  /// Whether partial delivery is allowed or stopped here; null: the level above says.
  bool? get partialDelivery => _said[partialDeliveryKey];

  /// Whether delivery charges are allowed or stopped here; null: the level above says.
  bool? get deliveryCharges => _said[deliveryChargesKey];

  /// Whether [policy] is allowed or stopped here; null: the level above says.
  bool? said(SalesPolicy policy) => _said[policy.wire];

  /// These policies with [policy] [allowed], stopped, or left to the level above (null).
  SalesPolicies withPolicy(SalesPolicy policy, {required bool? allowed}) => SalesPolicies({
    for (final MapEntry(:key, :value) in _said.entries)
      if (key != policy.wire) key: value,
    policy.wire: ?allowed,
  });

  /// These policies with partial delivery [allowed], stopped, or left to the level above (null).
  SalesPolicies withPartialDelivery({required bool? allowed}) => withPolicy(SalesPolicy.partialDelivery, allowed: allowed);

  /// The policies as a save sends them; null, which removes them, when nothing is said.
  Map<String, bool>? toWire() => _said.isEmpty ? null : {..._said};
}

/// Whose policies are read or set outside an order: the business's, a customer group's or a customer's.
enum SalesPolicyScope {
  workspace,
  group,
  customer;

  /// The scope and the identity of the level above a customer that is in the group [groupId] (null: in none).
  static ({SalesPolicyScope scope, String? id}) aboveCustomer(String? groupId) =>
      groupId == null ? (scope: workspace, id: null) : (scope: group, id: groupId);
}

/// The server's reads and writes of the policies of a business, its customer groups and its customers.
abstract interface class SalesPolicyRepository {
  /// What holds for partial delivery at [scope], for the group or the customer [id].
  Future<PartialDelivery> partialDelivery(String workspaceId, SalesPolicyScope scope, String? id);

  /// What holds for the delivery charges at [scope], in the same shape as the partial delivery.
  Future<PartialDelivery> deliveryCharges(String workspaceId, SalesPolicyScope scope, String? id);

  /// Allows or stops [policy] for the group or the customer [id], or leaves it to the level above (null).
  Future<void> setPolicy(
    String workspaceId,
    SalesPolicy policy,
    SalesPolicyScope scope,
    String id, {
    required bool? allowed,
  });
}
