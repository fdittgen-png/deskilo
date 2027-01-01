// SPDX-License-Identifier: AGPL-3.0-or-later

/// How many characters a text field takes: one name per field, so a form never writes `maxLength: n`
/// itself (business_literals_census_test) and the same field is never clipped at two widths.
///
/// These are technical widths, not business values: nobody responsible for a workspace chooses them.
/// Where the server caps the same text (a column check, a refusal, a clip), the width is the
/// server's and test/lint/mirrored_bounds_test.dart compares the two; a width the server does not
/// hold says so with `// not-mirrored:` and why.
abstract final class TextLimits {
  // Addresses and identity.

  /// The region or state code beside an address (column check of 0785).
  static const int addressRegion = 10;

  /// The postal address on a person's invoice identity (profiles.address, 0060).
  static const int profileAddress = 400;

  // Requests and reasons a person writes for someone else to decide.

  /// The reason given when asking to delete a reservation (request_reservation_deletion, 0121).
  static const int reservationDeletionReason = 300;

  /// Why the owner ended the membership of a wrong person (business_move_undone.reason).
  static const int moveEndReason = 500;

  /// Why a request was declined (event_decisions.reason, decline_event_v1).
  static const int declineReason = 500;

  /// The reason an operator gives for an assistant eligibility grant (0360).
  static const int instanceGrantReason = 500;

  /// The details of a data-rights request (rights_requests.details, 0327).
  static const int rightsRequestDetails = 2000;

  /// The note of a recorded privacy incident (record_privacy_incident, 0666).
  static const int privacyIncidentNote = 1000;

  // Names and short texts.

  /// An accessory's name on the plan (accessories.name, 0022).
  static const int accessoryName = 80;

  /// The title of a group conversation (create_account_group, 0384).
  static const int conversationGroupTitle = 60;

  // not-mirrored: the name of a group of spaces on the Me screen is kept on the device only
  static const int meGroupName = 40;

  /// A text field of a workspace's public page (save_workspace_public_page, 0812).
  static const int publicPageField = 4000;

  // Stock.

  /// The lot code of a received piece (stock_lots.lot_code, 0747).
  static const int lotCode = 64;

  // Money: invoices and dunning.

  /// The note of a dunning hold (invoice_dunning_holds.note).
  static const int dunningHoldNote = 500;

  /// The note of a refund request (request_refund).
  static const int refundNote = 300;

  /// Why an accepted quote was set aside (customer_quotes.set_aside_reason).
  static const int quoteSetAsideReason = 500;

  /// Why a sales order was cancelled (customer_orders.cancel_reason).
  static const int salesOrderCancelReason = 500;

  /// The reason of a write-off request (request_invoice_writeoff).
  static const int writeOffReason = 300;

  /// The reason a member's invoices carry no VAT (set_member_vat_treatment).
  static const int vatExemptionReason = 200;

  /// The label of a VAT rate (vat_rates.label, 0072).
  static const int vatRateLabel = 40;

  /// The reason an incoming e-invoice is rejected (reject_einvoice).
  static const int einvoiceRejectReason = 500;

  /// The reason a closed book period is reopened (reopen_book_period_v1).
  static const int periodReopenReason = 300;

  // Money: suppliers.

  /// A supplier's name (suppliers.name).
  static const int supplierName = 300;

  /// A supplier's own number (suppliers.supplier_number).
  static const int supplierNumber = 20;

  /// A supplier's tax id as typed (save_supplier).
  static const int supplierTaxIdEntered = 60;

  /// A supplier's street (suppliers.street).
  static const int supplierStreet = 200;

  /// A supplier's postal code (suppliers.postal_code).
  static const int supplierPostalCode = 20;

  /// A supplier's city (suppliers.city).
  static const int supplierCity = 100;

  /// A supplier's contact line (suppliers.contact).
  static const int supplierContact = 300;

  /// A company identifier typed into the supplier lookup.
  // not-mirrored: the lookup strips spaces, dots and dashes and then takes 2 to 20 characters; the field leaves room for them
  static const int supplierLookupIdentifier = 40;

  /// The holder of a supplier bank account (supplier_bank_revisions).
  static const int bankAccountHolder = 200;

  /// The IBAN of a supplier bank account, as typed (supplier_bank_revisions).
  static const int bankIban = 40;

  /// The BIC of a supplier bank account (supplier_bank_revisions).
  static const int bankBic = 20;

  // Money: purchases and orders.

  /// A purchase document's own reference (save_purchase_draft_v1).
  static const int purchaseReference = 200;

  /// The description of a purchase line (purchase_lines.description).
  static const int purchaseLineDescription = 500;

  /// The reason a purchase is rejected, or an applied credit note taken back (decide_purchase_v1,
  /// take_back_supplier_credit_note_v1).
  static const int purchaseRejectReason = 300;

  /// The reason a payment allocation is reversed (reverse_purchase_allocation_v1).
  static const int allocationReverseReason = 300;

  /// The reference of a supplier payment or a reimbursement (record_supplier_payment_v1).
  static const int paymentReference = 200;

  /// A purchase order's recipient address (purchase_orders.recipient_email).
  static const int orderRecipientEmail = 254;

  /// A purchase order's note (save_purchase_order_v1).
  static const int orderNote = 1000;

  /// The description of a purchase order line (save_purchase_order_v1).
  static const int orderLineDescription = 500;

  /// The reason a purchase order is cancelled (cancel_purchase_order_v1).
  static const int orderCancelReason = 300;

  /// The note of a goods receipt (record_purchase_order_receipt_v1).
  static const int goodsReceiptNote = 500;

  /// Why goods of a receipt line were rejected (record_purchase_order_receipt_v1, 1152).
  static const int goodsReceiptRejectionReason = 300;

  /// Why a payable held for a variance is released (release_purchase_hold_v1, 1152).
  static const int purchaseHoldReleaseReason = 300;

  /// The address the business sends its mail from (save_business_mail_sender_v1).
  static const int mailSenderEmail = 254;

  /// The name the business sends its mail as (save_business_mail_sender_v1).
  static const int mailSenderName = 120;

  /// The mail provider's API key (save_business_mail_sender_v1).
  static const int mailApiKey = 200;

  // Money: premises and commitments.

  /// The premises a lease names (premises_leases.premises).
  static const int leasePremises = 300;

  /// A lease's indexation note (premises_leases.indexation_note).
  static const int leaseIndexationNote = 500;

  /// The reason notice is given on a lease (give_lease_notice_v1).
  static const int leaseNoticeReason = 500;

  /// The label of a lease term.
  static const int leaseTermLabel = 60;

  /// The reason a commitment's match is reversed (reverse_commitment_match_v1).
  static const int commitmentReverseReason = 300;

  // Money: assets.

  /// The name of a piece of equipment (register_asset_candidate_v1).
  static const int equipmentName = 200;

  /// The basis of an asset decision (decide_asset_v1).
  static const int assetDecisionBasis = 300;

  /// An asset's id in another system (decide_asset_v1).
  static const int externalAssetId = 100;

  /// The system an asset valuation comes from (asset_valuation_batches).
  static const int valuationSourceSystem = 100;

  /// An asset valuation's reference there (asset_valuation_batches).
  static const int valuationSourceReference = 200;

  /// The reason a valuation batch is confirmed (asset_valuation_batches.reason).
  static const int valuationConfirmReason = 300;

  // Money: accounting connections.

  /// The name of an accounting connection (accounting_connections.display_name).
  static const int accountingConnectionName = 120;

  /// The accounting system's tenant id (accounting_connections.remote_tenant_id).
  static const int accountingTenant = 200;

  /// A mapped code in the accounting system (save_accounting_map_v1).
  static const int accountingRemoteCode = 100;

  /// A mapped id in the accounting system (save_accounting_map_v1).
  static const int accountingRemoteId = 200;

  /// A mapped name in the accounting system (save_accounting_map_v1).
  static const int accountingRemoteName = 200;

  /// The code of an accounting journal.
  // not-mirrored: set_accounting_journals checks only that a code is not blank and has no control character
  static const int accountingJournalCode = 20;

  /// The label of an accounting journal.
  // not-mirrored: set_accounting_journals does not cap the label
  static const int accountingJournalLabel = 100;

  // Workspace.

  /// A workspace document's title (workspace_documents.title).
  static const int documentTitle = 120;

  /// A workspace's invite code (set_workspace_code).
  static const int inviteCode = 20;

  /// A term of the workspace's own wording (set_workspace_lexicon_term).
  static const int lexiconTerm = 120;

  /// The reason of a closure day.
  // not-mirrored: closure_days.reason has no check
  static const int closureReason = 120;

  /// A message in a workspace application thread (send_workspace_application_message).
  static const int applicationMessage = 4000;

  /// A message between two accounts (send_account_message).
  static const int accountMessage = 4000;

  /// The comment of a decision on a workspace application (decide_workspace_application).
  static const int applicationComment = 4000;

  /// A workspace conversation's new title.
  // not-mirrored: set_conversation_meta does not cap the title
  static const int conversationRename = 60;

  /// A conversation's description (set_conversation_details).
  static const int conversationDescription = 500;

  /// The letters of a workspace's symbol (set_workspace_branding).
  static const int workspaceSymbol = 2;

  /// The name of a new house of an organisation: a workspace's name (workspaces.name, 0001).
  static const int houseName = 120;

  /// An organisation's name (create_organisation, rename_organisation).
  static const int organisationName = 200;

  /// The basis of a cost allocation rule (cost_allocation_rules.basis).
  static const int allocationRuleBasis = 300;

  /// What a member did in the time they record on a project (project_entries.label).
  static const int projectTimeWords = 180;

  /// What a task or a milestone of a project is called (project_tasks.title).
  static const int projectTaskTitle = 120;

  /// The phase of a project a task belongs to (project_tasks.phase).
  static const int projectTaskPhase = 60;
}
