// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one control of partial delivery, on a line, an order, a customer and a customer group: left to the level above,
// allowed or stopped. Its first choice says what the level above gives and which level that is.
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

/// What a level that says nothing gets from the levels above it: "Inherited: stopped (customer group)"; only that it
/// inherits while [above] is not known.
String _inheritedText(AppLocalizations l10n, PartialDelivery? above) => switch (above) {
  null => l10n.partialDeliveryInherit,
  PartialDelivery(allowed: true) => l10n.partialDeliveryInheritedAllowed(partialDeliverySourceText(l10n, above)),
  PartialDelivery() => l10n.partialDeliveryInheritedStopped(partialDeliverySourceText(l10n, above)),
};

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
    required this.fieldKey,
    required this.own,
    required this.above,
    required this.onChanged,
  });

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
      label: l10n.partialDeliveryField,
      value: _Choice.of(allowed: own),
      items: [
        (_Choice.inherit, _inheritedText(l10n, above)),
        (_Choice.allow, l10n.partialDeliveryAllow),
        (_Choice.stop, l10n.partialDeliveryStop),
      ],
      itemKey: (choice) => ValueKey('$fieldKey-${choice.name}'),
      onChanged: change == null ? null : (choice) => change(choice?.allowed),
    );
  }
}

/// The partial delivery of an order being edited: what its customer gives is read from the server.
class OrderPartialDeliveryField extends ConsumerWidget {
  const OrderPartialDeliveryField({
    super.key,
    required this.workspaceId,
    required this.subjectId,
    required this.own,
    required this.onChanged,
  });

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
      fieldKey: 'order-partial-delivery',
      own: own,
      above: ref.watch(partialDeliveryProvider(_orderPolicyKey(workspaceId, subjectId))).value, // empty-ok: not read, the control says only that it inherits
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

/// The partial delivery of one goods line of an order being edited, under the order's own word [order].
class LinePartialDeliveryField extends ConsumerWidget {
  const LinePartialDeliveryField({
    super.key,
    required this.index,
    required this.workspaceId,
    required this.subjectId,
    required this.order,
    required this.own,
    required this.onChanged,
  });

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
    final customer = ref.watch(partialDeliveryProvider(_orderPolicyKey(workspaceId, subjectId))).value; // empty-ok: not read, the control says only that it inherits
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      // recorder-key-exempt: hands the callback on; the menu inside carries its key
      child: _PolicyMenu(
        fieldKey: 'order-line-$index-partial-delivery',
        own: own,
        above: (customer ?? (order == null ? null : PartialDelivery.standard))?.under(SalesPolicySource.order, own: order),
        onChanged: onChanged,
      ),
    );
  }
}

/// What a person chose for a customer or a group in an open form, until it is saved.
class PartialDeliveryChoice {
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

/// The partial delivery of a customer or a group in its form: the stored word is read from the server, what is chosen
/// waits in [choice] for the form's save.
class PartyPartialDeliveryField extends ConsumerWidget {
  const PartyPartialDeliveryField({
    super.key,
    required this.workspaceId,
    required this.party,
    required this.above,
    required this.choice,
    required this.onChanged,
  });

  final String workspaceId;

  /// The customer or the group; its id is null while it is being made.
  final ({SalesPolicyScope scope, String? id}) party;

  /// The level it inherits from: the group a customer is in as the form stands, else the business.
  final ({SalesPolicyScope scope, String? id}) above;
  final PartialDeliveryChoice choice;

  /// Told that [choice] changed.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    AsyncValue<PartialDelivery> read(({SalesPolicyScope scope, String? id}) of) =>
        ref.watch(partialDeliveryProvider((workspaceId: workspaceId, scope: of.scope, id: of.id)));
    final stored = party.id == null ? null : read(party);
    // the stored word is changed only once it was read, so nothing is overwritten unseen
    final open = stored == null || stored.hasValue;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: _PolicyMenu(
        fieldKey: '${party.scope.name}-partial-delivery',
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
