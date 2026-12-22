// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the refusal of a change of a customer group says, on the groups' page and
// in the customer's form alike.
import '../../../l10n/app_localizations.dart';
import '../domain/customer_group.dart';

/// The sentence of [problem].
String customerGroupProblemText(AppLocalizations l10n, CustomerGroupProblem problem) => switch (problem) {
  CustomerGroupProblem.codeInvalid => l10n.customerGroupCodeInvalid(CustomerGroupLimits.code),
  CustomerGroupProblem.nameInvalid => l10n.customerGroupNameInvalid(CustomerGroupLimits.name),
  CustomerGroupProblem.codeTaken => l10n.customerGroupCodeTaken,
  CustomerGroupProblem.unknown => l10n.customerGroupUnknown,
  CustomerGroupProblem.archived => l10n.customerGroupArchivedRefused,
  CustomerGroupProblem.stale => l10n.customerGroupStale,
  CustomerGroupProblem.notAllowed => l10n.billingCustomerNotAllowed,
  CustomerGroupProblem.failed => l10n.customerGroupSaveFailed,
};
