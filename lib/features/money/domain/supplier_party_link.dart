// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3855 -- why linking a supplier to a member as the same person was refused, by the server's code.
import '../../../core/codes/dk_code.dart';

/// The right that, with purchases (`purchaseManagePermission`), links a supplier to a member: the billing customers'.
/// Pinned to `WorkspacePermission.manageBillingCustomers.wireName` by test, as purchases' is.
const billingCustomersManagePermission = 'manageBillingCustomers';

/// What stood in the way of a supplier link.
enum SupplierPartyLinkProblem {
  /// Linking needs purchases and billing customers both, in the app (DKN01).
  notAllowed,

  /// The supplier or the member is not one of this business (DKU08).
  gone,

  /// The link changed since it was read: read it again (DKU09).
  changed,
}

/// The problem a refusal [code] names; null for a failure that is not one of these.
SupplierPartyLinkProblem? supplierPartyLinkProblemOf(String? code) => switch (code) {
  DkCode.dkn01 => SupplierPartyLinkProblem.notAllowed,
  DkCode.dku08 => SupplierPartyLinkProblem.gone,
  DkCode.dku09 => SupplierPartyLinkProblem.changed,
  _ => null,
};
