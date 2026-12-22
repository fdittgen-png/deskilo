// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet of a customer group: its code and its name, checked before they are
// sent; what the server refuses is said in the sheet, which stays open.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/sales_policy_commands.dart';
import '../../domain/customer_group.dart';
import '../../domain/sales_policy.dart';
import '../../providers/billing_customer_providers.dart' show billingCustomersProvider;
import '../../providers/customer_group_providers.dart';
import '../../providers/sales_policy_providers.dart';
import '../customer_group_words.dart';
import '../orders/partial_delivery_field.dart';
import '../screens/money_view_data.dart';

/// Reads the groups of [workspaceId] again after a change, and the customers, whose rows name them.
void customerGroupsChanged(WidgetRef ref, String workspaceId) {
  ref
    ..invalidate(customerGroupsProvider(workspaceId))
    ..invalidate(billingCustomersProvider(workspaceId))
    // a customer of the group may inherit something else now
    ..invalidate(partialDeliveryProvider);
}

/// Opens the sheet of [group] of the business [workspaceId], or of a new one (null). It saves through its own scope.
Future<void> showCustomerGroupSheet(BuildContext context, {required String workspaceId, CustomerGroup? group}) async {
  final l10n = context.l10n;
  final fields = FormControllers({
    CustomerGroupFields.code: group?.code ?? '',
    CustomerGroupFields.name: group?.name ?? '',
  });
  // one request per content, so a save sent again after a lost answer makes no second group
  final requests = <String, String>{};
  final partialDelivery = PartialDeliveryChoice();
  // a group saved whose policy was not: the sheet saves the policy again, and makes no second group
  var kept = group;
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: group == null ? l10n.customerGroupNewTitle : l10n.customerGroupEditTitle,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('customer-group-save'),
      onDispose: fields.dispose,
      validate: () => _problems(l10n, fields),
      onSubmit: () async {
        final policies = ref.read(salesPolicyCommandsProvider);
        final (code, name) = (fields.text(CustomerGroupFields.code), fields.text(CustomerGroupFields.name));
        final requestId = requests.putIfAbsent('$code\n$name', newRequestId);
        final problem = await ref.read(customerGroupCommandsProvider).save(
          workspaceId,
          existing: kept,
          code: code,
          name: name,
          requestId: requestId,
          onSaved: (saved) => kept = saved,
        );
        if (ref.context.mounted) customerGroupsChanged(ref, workspaceId);
        if (problem != null) return customerGroupProblemText(l10n, problem);
        final unsaved = await _savePartialDelivery(policies, l10n, workspaceId, kept, partialDelivery);
        if (ref.context.mounted) ref.invalidate(partialDeliveryProvider);
        return unsaved;
      },
      builder: (context, refresh) => [
        ..._fields(l10n, fields),
        if (MoneyViewData.gates(ref) case final gates when gates.salesOrdersOn && gates.goodsDeliveryOn)
          PartyPartialDeliveryField(
            key: const ValueKey('group-partial-delivery-field'),
            workspaceId: workspaceId,
            party: (scope: SalesPolicyScope.group, id: group?.id),
            above: (scope: SalesPolicyScope.workspace, id: null),
            choice: partialDelivery,
            onChanged: refresh,
          ),
      ],
    ),
  );
}

/// Saves what was chosen for the partial delivery of the group just [saved]; null when nothing was, or it was kept, else
/// the sentence to show.
Future<String?> _savePartialDelivery(
  SalesPolicyCommands policies,
  AppLocalizations l10n,
  String workspaceId,
  CustomerGroup? saved,
  PartialDeliveryChoice choice,
) async {
  if (saved == null || !choice.touched) return null;
  final kept = await policies.setPartialDelivery(workspaceId, SalesPolicyScope.group, saved.id, allowed: choice.own);
  if (!kept) return l10n.customerGroupPartialDeliveryNotSaved;
  choice.saved();
  return null;
}

/// What is wrong with the fields, each under its own.
Map<String, String> _problems(AppLocalizations l10n, FormControllers fields) =>
    validateCustomerGroup(code: fields.text(CustomerGroupFields.code), name: fields.text(CustomerGroupFields.name))
        .map((field, problem) => MapEntry(field, customerGroupProblemText(l10n, problem)));

/// The code and the name.
List<Widget> _fields(AppLocalizations l10n, FormControllers fields) => [
  AppTextField(
    key: const ValueKey('customer-group-code'),
    controller: fields[CustomerGroupFields.code],
    fieldKey: CustomerGroupFields.code,
    label: l10n.customerGroupCode,
    helper: l10n.customerGroupCodeHint,
    maxLength: CustomerGroupLimits.code,
    autofocus: true,
  ),
  const FormGap(),
  AppTextField(
    key: const ValueKey('customer-group-name'),
    controller: fields[CustomerGroupFields.name],
    fieldKey: CustomerGroupFields.name,
    label: l10n.customerGroupName,
    maxLength: CustomerGroupLimits.name,
  ),
];
