// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one control of a sales policy (partial delivery, delivery charges), on a line, an order, a customer and a customer
// group: left to the level above, allowed or stopped. Its first choice says what the level above gives and which level
// that is.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/sales_policy.dart';
import '../../providers/sales_policy_providers.dart';

/// The level whose word [held] is, in words; a level this app does not know is named by the server's own word.
String partialDeliverySourceText(AppLocalizations l10n, PartialDelivery held) => switch (held.source) {
  SalesPolicySource.line => l10n.partialDeliverySourceLine,
  SalesPolicySource.order => l10n.partialDeliverySourceOrder,
  SalesPolicySource.customer => l10n.partialDeliverySourceCustomer,
  SalesPolicySource.group => l10n.partialDeliverySourceGroup,
  SalesPolicySource.workspace => l10n.partialDeliverySourceWorkspace,
  SalesPolicySource.standard => l10n.partialDeliverySourceDefault,
  SalesPolicySource.unknown => l10n.partialDeliverySourceUnknown(held.sourceWord ?? ''),
};

/// The words of a policy: its name, its choices and what is said when a form could not keep it.
extension SalesPolicyWords on SalesPolicy {
  /// The name of its control, also where a line says what is set on it.
  String name(AppLocalizations l10n) => switch (this) {
    SalesPolicy.partialDelivery => l10n.partialDeliveryField,
    SalesPolicy.deliveryCharges => l10n.documentChargesTitle,
  };

  String _allow(AppLocalizations l10n) => switch (this) {
    SalesPolicy.partialDelivery => l10n.partialDeliveryAllow,
    SalesPolicy.deliveryCharges => l10n.deliveryChargesPolicyAllow,
  };

  String _stop(AppLocalizations l10n) => switch (this) {
    SalesPolicy.partialDelivery => l10n.partialDeliveryStop,
    SalesPolicy.deliveryCharges => l10n.deliveryChargesPolicyStop,
  };

  /// What a level that says nothing gets from the levels above it: "Inherited: stopped (customer group)"; only that it
  /// inherits while [above] is not known.
  String _inherited(AppLocalizations l10n, PartialDelivery? above) {
    if (above == null) return l10n.partialDeliveryInherit;
    final source = partialDeliverySourceText(l10n, above);
    return switch (this) {
      SalesPolicy.partialDelivery when above.allowed => l10n.partialDeliveryInheritedAllowed(source),
      SalesPolicy.partialDelivery => l10n.partialDeliveryInheritedStopped(source),
      SalesPolicy.deliveryCharges when above.allowed => l10n.deliveryChargesPolicyInheritedAllowed(source),
      SalesPolicy.deliveryCharges => l10n.deliveryChargesPolicyInheritedStopped(source),
    };
  }

  /// The customer was saved, and this policy was not.
  String customerNotSaved(AppLocalizations l10n) => switch (this) {
    SalesPolicy.partialDelivery => l10n.billingCustomerPartialDeliveryNotSaved,
    SalesPolicy.deliveryCharges => l10n.billingCustomerDeliveryChargesNotSaved,
  };

  /// The group was saved, and this policy was not.
  String groupNotSaved(AppLocalizations l10n) => switch (this) {
    SalesPolicy.partialDelivery => l10n.customerGroupPartialDeliveryNotSaved,
    SalesPolicy.deliveryCharges => l10n.customerGroupDeliveryChargesNotSaved,
  };
}

/// The words of the three choices, as the menu holds them.
enum _Choice {
  inherit(allowed: null),
  allow(allowed: true),
  stop(allowed: false);

  const _Choice({required this.allowed});

  /// What the choice says; null leaves it to the level above.
  final bool? allowed;

  /// The choice that says [allowed].
  static _Choice of({required bool? allowed}) => values.firstWhere((c) => c.allowed == allowed);
}

/// The menu: inherit, allow or stop. [above] is what the level gets when it says nothing; null while it is not known.
class _PolicyMenu extends StatelessWidget {
  const _PolicyMenu({
    required this.policy,
    required this.fieldKey,
    required this.own,
    required this.above,
    required this.onChanged,
    this.offersAllow = true,
  });

  final SalesPolicy policy;

  /// Whether the level can allow what a level above stops.
  final bool offersAllow;

  /// The key of the menu itself; each choice is keyed by it and its word.
  final String fieldKey;

  /// What this level says; null when it inherits.
  final bool? own;
  final PartialDelivery? above;

  /// Takes what the person chose; null locks the control.
  final ValueChanged<bool?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final change = onChanged;
    return AppDropdownField<_Choice>(
      key: ValueKey(fieldKey),
      label: policy.name(l10n),
      value: _Choice.of(allowed: own),
      items: [
        (_Choice.inherit, policy._inherited(l10n, above)),
        // a word already said is shown, whoever said it
        if (offersAllow || (own ?? false)) (_Choice.allow, policy._allow(l10n)),
        (_Choice.stop, policy._stop(l10n)),
      ],
      itemKey: (choice) => ValueKey('$fieldKey-${choice.name}'),
      onChanged: change == null ? null : (choice) => change(choice?.allowed),
    );
  }
}

/// The [policy] of an order being edited: what its customer gives is read from the server.
class OrderPolicyField extends ConsumerWidget {
  const OrderPolicyField({
    super.key,
    required this.policy,
    required this.workspaceId,
    required this.subjectId,
    required this.own,
    required this.onChanged,
  });

  final SalesPolicy policy;
  final String workspaceId;

  /// The order's customer; null before one is chosen, when the business's word holds.
  final String? subjectId;
  final bool? own;

  /// Takes what the person chose; null locks the control.
  final ValueChanged<bool?>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    // recorder-key-exempt: hands the callback on; the menu inside carries its key
    child: _PolicyMenu(
      policy: policy,
      fieldKey: 'order-${policy.slug}',
      own: own,
      above: ref.watch(salesPolicyProvider(policy, _orderPolicyKey(workspaceId, subjectId))).value, // empty-ok: not read, the control says only that it inherits
      onChanged: onChanged,
    ),
  );
}

/// What an order of [subjectId] inherits is read under this key: the customer's, or the business's before one is chosen.
SalesPolicyKey _orderPolicyKey(String workspaceId, String? subjectId) => (
  workspaceId: workspaceId,
  scope: subjectId == null ? SalesPolicyScope.workspace : SalesPolicyScope.customer,
  id: subjectId,
);

/// The [policy] of one goods line of an order being edited, under the order's own word [order].
class LinePolicyField extends ConsumerWidget {
  const LinePolicyField({
    super.key,
    required this.policy,
    required this.index,
    required this.workspaceId,
    required this.subjectId,
    required this.order,
    required this.own,
    required this.onChanged,
  });

  final SalesPolicy policy;

  /// The line's place in the form, from 0.
  final int index;
  final String workspaceId;
  final String? subjectId;

  /// What the order itself says as it stands in the form; null when it inherits.
  final bool? order;
  final bool? own;

  /// Takes what the person chose; null locks the control.
  final ValueChanged<bool?>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customer = ref.watch(salesPolicyProvider(policy, _orderPolicyKey(workspaceId, subjectId))).value; // empty-ok: not read, the control says only that it inherits
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      // recorder-key-exempt: hands the callback on; the menu inside carries its key
      child: _PolicyMenu(
        policy: policy,
        // the server charges no line of an order that is stopped: a line can only be taken out
        offersAllow: policy != SalesPolicy.deliveryCharges,
        fieldKey: 'order-line-$index-${policy.slug}',
        own: own,
        above: (customer ?? (order == null ? null : PartialDelivery.standard))?.under(SalesPolicySource.order, own: order),
        onChanged: onChanged,
      ),
    );
  }
}

/// What a person chose for a customer or a group in an open form, until it is saved.
class SalesPolicyChoice {
  /// One for each policy, nothing chosen yet.
  static Map<SalesPolicy, SalesPolicyChoice> each() => {for (final policy in SalesPolicy.values) policy: SalesPolicyChoice()};

  bool _touched = false;
  bool? _own;

  /// Whether something was chosen that is not saved yet.
  bool get touched => _touched;

  /// What was chosen; null inherits.
  bool? get own => _own;

  /// Keeps [allowed] as the choice.
  void choose({required bool? allowed}) {
    _touched = true;
    _own = allowed;
  }

  /// The choice was saved.
  void saved() => _touched = false;
}

/// The [policy] of a customer or a group in its form: the stored word is read from the server, what is chosen
/// waits in [choice] for the form's save.
class PartyPolicyField extends ConsumerWidget {
  const PartyPolicyField({
    super.key,
    required this.policy,
    required this.workspaceId,
    required this.party,
    required this.above,
    required this.choice,
    required this.onChanged,
  });

  final SalesPolicy policy;
  final String workspaceId;

  /// The customer or the group; its id is null while it is being made.
  final ({SalesPolicyScope scope, String? id}) party;

  /// The level it inherits from: the group a customer is in as the form stands, else the business.
  final ({SalesPolicyScope scope, String? id}) above;
  final SalesPolicyChoice choice;

  /// Told that [choice] changed.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    AsyncValue<PartialDelivery> read(({SalesPolicyScope scope, String? id}) of) =>
        ref.watch(salesPolicyProvider(policy, (workspaceId: workspaceId, scope: of.scope, id: of.id)));
    final stored = party.id == null ? null : read(party);
    // the stored word is changed only once it was read, so nothing is overwritten unseen
    final open = stored == null || stored.hasValue;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: _PolicyMenu(
        policy: policy,
        fieldKey: '${party.scope.name}-${policy.slug}',
        own: choice.touched ? choice.own : stored?.value?.own, // empty-ok: not read, the control is locked
        above: read(above).value, // empty-ok: not read, the control says only that it inherits
        onChanged: open
            ? (allowed) {
                choice.choose(allowed: allowed);
                onChanged();
              }
            : null,
      ),
    );
  }
}
