// SPDX-License-Identifier: AGPL-3.0-or-later
import 'feature_when_off_kind.dart';
import 'workspace_feature.dart';

/// What each switch does when it is off, for what a business buys and keeps in its catalogue.
const Map<WorkspaceFeature, WhenOff> whenOffBuying = {
  WorkspaceFeature.supplyExpenses: Refuses(
    [
      'save_supplier_terms_v1', 'set_expense_schedule_supplier', 'supplier_contact_retire_v1',
      'supplier_contact_role_retire_v1', 'supplier_contact_role_save_v1', 'supplier_contact_save_v1',
    ],
    "the expense that restocks a service, and the pages of the suppliers' contacts",
  ),
  WorkspaceFeature.supplierContacts: Refuses(
    [
      'save_supplier_terms_v1', 'supplier_contact_retire_v1', 'supplier_contact_role_retire_v1',
      'supplier_contact_role_save_v1', 'supplier_contact_save_v1',
    ],
    'the contacts and agreed terms of a supplier, and the page of the contact roles',
  ),
  WorkspaceFeature.serviceCategories: Refuses(
    ['service_category_retire_v1', 'service_category_save_v1'],
    'the page of the categories a service is listed under',
  ),
  WorkspaceFeature.scheduledExpenses: Refuses(
    ['change_business_contract_v1', 'create_expense_schedule', 'save_business_contract_v1'],
    'the page of the recurring costs and the expenses that come from them',
  ),
  WorkspaceFeature.services: Refuses(
    ['create_service_v1', 'record_service_charge', 'record_service_charge_v1'],
    'the catalogue of the services and the record of what a member consumed',
  ),
  WorkspaceFeature.purchases: Refuses(
    [
      'accept_commitment_variance_v1', 'apply_supplier_credit_note_v1', 'change_business_contract_v1',
      'decide_purchase_v1', 'link_purchase_source_v1', 'match_bank_line_supplier_credit_v1',
      'match_purchase_commitments_v1', 'qualify_purchase_tax_v1', 'release_purchase_hold_v1',
      'save_business_contract_v1', 'save_purchase_draft_v1', 'session_fee_rule_save_v1',
      'session_fee_statement_confirm_v1', 'session_fee_statement_line_v1', 'session_fee_statement_link_invoice_v1',
      'session_fee_statement_propose_v1', 'set_purchase_category_v1', 'submit_purchase_v1', 'take_back_supplier_credit_note_v1',
      'take_over_einvoice_v1', 'till_bill_link_v1', 'till_bill_settle_v1',
      'unmatch_bank_line_supplier_credit_v1', 'use_supplier_credit_v1',
    ],
    'the pages of the bills, suppliers, contracts and approvals',
  ),
  WorkspaceFeature.premisesLease: Refuses(
    ['save_premises_lease_v1', 'settle_lease_charges_v1'],
    'the lease of the premises with its term, rent and charges',
  ),
  WorkspaceFeature.assetRegister: Refuses(
    ['confirm_asset_valuations_v1', 'decide_asset_v1', 'register_asset_candidate_v1', 'stage_asset_valuations_v1'],
    'the list of the lasting equipment and its values',
  ),
  WorkspaceFeature.foreignCurrencyPurchases: Refuses(
    ['record_purchase_exchange_rate_v1'],
    'the exchange rate on a bill in another currency',
  ),
  WorkspaceFeature.purchaseOrders: Refuses(
    [
      'begin_purchase_order_send_v1', 'cancel_purchase_order_v1', 'close_purchase_order_rest_v1',
      'link_purchase_to_order_v1', 'mark_purchase_order_sent_v1', 'purchase_order_goods_again_v1',
      'record_purchase_order_receipt_v1',
      'resolve_purchase_order_send_v1', 'save_purchase_order_v1',
    ],
    'the pages of the orders to suppliers, their sending and what arrived',
  ),
  WorkspaceFeature.promotions: ShownNoMore('the promotional price of an item, at the till and on a line'),
};
