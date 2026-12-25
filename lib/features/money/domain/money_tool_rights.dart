// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3627 — who reaches each money tool, by permission name: the tool's tile
// asks it and its route asks it (test/app/money_tool_rights_test.dart holds
// the two equal). Holding ANY one name opens the tool.
abstract final class MoneyToolRights {
  /// The workspace status: what the server's `workspace_status` itself asks.
  static const Set<String> status = {'viewFinances'};

  /// The guided repartition of shared expenses.
  static const Set<String> repartitionWizard = {
    'issueInvoices',
    'manageBilling',
  };

  /// The suppliers, master data of the expense flows.
  static const Set<String> suppliers = {
    'viewFinances',
    'manageBilling',
    'managePurchases',
  };

  /// One supplier's own page, with what the business owes them: narrower than their list, so a link to a supplier is
  /// drawn only for who may follow it.
  static const Set<String> supplierRecord = {'viewFinances', 'managePurchases'};

  /// The supplier's bills of an order on its page, as the server lets the documents be read.
  static const Set<String> orderBills = {'viewFinances', 'managePurchases'};

  /// The billing customers, as their page and the server's reader ask.
  static const Set<String> billingCustomers = {'manageBillingCustomers', 'issueInvoices', 'viewFinances'};

  /// #5002 -- who may open a purchase itself, with its evidence: told where it is from an approval view.
  static const Set<String> purchaseEvidence = {'managePurchases'};
}
