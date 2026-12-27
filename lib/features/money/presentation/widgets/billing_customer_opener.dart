// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Opens the record of a customer from any page of the money: what the person
// may set there and the groups of the business are read here, so the
// customers' own page and a document's customer field open the same sheet.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/navigation/feature_sheets.dart' show openMemberProfile;
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/settled_value.dart';
import '../../domain/billing_customer.dart';
import '../../domain/business_link.dart' show NewLinkedRecord, NewLinkedRecordKind;
import '../../providers/billing_customer_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../../providers/recorded_billing_customers.dart';
import '../../providers/sales_policy_providers.dart';
import '../screens/money_view_data.dart';
import 'billing_customer_sheet.dart';
import 'customer_here_already.dart';
import 'new_from_code.dart';

/// Opens the records of the customers of [workspaceId].
class BillingCustomerFlow {
  const BillingCustomerFlow(this._ref, {required this.workspaceId});

  final WidgetRef _ref;
  final String workspaceId;

  /// The way to a new customer from the code of its business.
  NewByCode get _byCode => NewByCode(_ref, workspaceId: workspaceId, kind: NewLinkedRecordKind.customer);

  /// Edits [existing], or makes a new customer of [workspaceId]; the subject id of the customer saved, null when nothing
  /// was. The customer lists are read again after a save. While filming, the record of a customer is shown as an
  /// invented person and nothing of it can be changed. [onLinked] is told the customer that was made from a code.
  Future<String?> edit(BuildContext context, {BillingParty? existing, ValueChanged<String>? onLinked}) async {
    final commands = _ref.read(billingCustomerCommandProvider);
    final canSetCapacity = MoneyViewData.mayIssueInvoices(_ref);
    final groups = await commands.groups.offered(workspaceId);
    if (!context.mounted) return null;
    final gates = MoneyViewData.gates(_ref);
    final filming = existing != null && _ref.read(recordingPrivacyProvider);
    String? saved;
    NewLinkedRecord? linked;
    final here = CustomerHereAlready(
      _ref,
      workspaceId: workspaceId,
      known: {for (final c in _ref.read(billingCustomersProvider(workspaceId)).settled ?? const <BillingParty>[]) c.subjectId},
    );
    await showBillingCustomerSheet(
      context,
      commands: commands,
      business: (id: workspaceId, country: gates.workspace?.countryCode ?? '', byCode: _byCode.ask),
      existing: filming ? recordingBillingParty(existing) : existing,
      // how the customer usually pays: only an order reads it
      may: (
        change: !filming,
        capacity: canSetCapacity,
        vatLookup: gates.customerLookupOn,
        paymentMethod: gates.salesOrdersOn,
        policies: gates.salesPolicies,
        groups: groups,
      ),
      heard: (
        // a record refused as changed or gone is read again
        onStale: (sheet) => sheet.invalidate(billingCustomersProvider(workspaceId)),
        onSaved: (subjectId) => saved = subjectId,
        onLinked: (record) => linked = record,
        take: here.take,
      ),
    );
    // somebody who is here is opened like one just made
    if (saved == null && context.mounted) saved = await here.settled(context);
    if (saved != null && context.mounted) {
      _ref.invalidate(billingCustomersProvider(workspaceId));
      salesPoliciesChanged(_ref.invalidate);
      if (linked case final record?) {
        _byCode.tell(context, record);
        onLinked?.call(record.recordId);
      }
    }
    return saved;
  }

  /// Opens the record [subjectId] is billed from: its billing record [party] for whoever may change it, else the
  /// member's profile. True when a billing record was saved.
  Future<bool> openRecord(BuildContext context, {required String subjectId, required BillingParty? party}) async {
    if (party != null && _ref.read(mayManageBillingCustomersProvider)) {
      return await edit(context, existing: party) != null;
    }
    await openMemberProfile(context, _ref, memberId: subjectId);
    return false;
  }
}
