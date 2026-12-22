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
  standard('default');

  const SalesPolicySource(this.wire);

  /// The server's word.
  final String wire;

  /// The level [wire] names; [standard] for a word this app does not know.
  static SalesPolicySource of(String? wire) =>
      values.firstWhere((s) => s.wire == wire, orElse: () => standard);
}

/// What holds at one level: whether partial delivery is [allowed], which level says so, and what the level itself says
/// ([own]; null when it inherits).
@immutable
class PartialDelivery {
  const PartialDelivery({required this.allowed, required this.source, this.own});

  /// Reads the partial delivery of `sales_policies_v1`'s answer.
  factory PartialDelivery.fromPolicies(Object? raw) {
    final r = JsonReader.of(raw, context: 'sales policies').objectOrNull(SalesPolicies.partialDeliveryKey);
    return PartialDelivery(
      allowed: r?.boolOr('allowed', fallback: true) ?? true,
      source: SalesPolicySource.of(r?.stringOrNull('source')),
      own: switch (r?.raw('own')) { final bool said => said, _ => null },
    );
  }

  /// What holds before any level says something.
  static const standard = PartialDelivery(allowed: true, source: SalesPolicySource.standard);

  final bool allowed;
  final SalesPolicySource source;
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
  factory SalesPolicies.fromJson(Object? raw) => raw is Map
      ? SalesPolicies({
          for (final MapEntry(:key, :value) in raw.entries)
            if (value is bool) '$key': value,
        })
      : const SalesPolicies();

  /// The key an order's header and a line hold their policies under.
  static const key = 'policies';

  /// The server's word for partial delivery.
  static const partialDeliveryKey = 'partial_delivery';

  final Map<String, bool> _said;

  /// Whether partial delivery is allowed or stopped here; null: the level above says.
  bool? get partialDelivery => _said[partialDeliveryKey];

  /// These policies with partial delivery [allowed], stopped, or left to the level above (null).
  SalesPolicies withPartialDelivery({required bool? allowed}) => SalesPolicies({
    for (final MapEntry(:key, :value) in _said.entries)
      if (key != partialDeliveryKey) key: value,
    partialDeliveryKey: ?allowed,
  });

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

  /// Allows or stops partial delivery for the group or the customer [id], or leaves it to the level above (null).
  Future<void> setPartialDelivery(String workspaceId, SalesPolicyScope scope, String id, {required bool? allowed});
}
