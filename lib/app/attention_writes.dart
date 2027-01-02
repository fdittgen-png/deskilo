// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which of this app's own writes touch which source of What needs you. A figure holds no list, so a page that reads its list
// again after a write tells it nothing: it hears the write itself (own_writes.dart) and looks here whether it is concerned.
// The change feed tells the changes of other devices, by table (attention_changes.dart).

/// The writes that touch each source, by its id: the functions of the server that write the records it counts, also by way of
/// another function, the tables themselves and the edge functions. attention_writes_test.dart finds the functions in the
/// server's own text, so that a new one is not forgotten. The two sweeps are left out: a read sends them each time it opens, and
/// what they decide or post comes with the change feed as an event or an entry.
const attentionWrites = <String, Set<String>>{
  // who asks to join, is admitted or leaves
  'members': {
    'accept_counterpart_change_v1', 'accept_counterpart_v1', 'activate_co_owner',
    'appointment_book_for_client_v1', 'billing_customer_becomes_member_v1', 'billing_customer_create_once',
    'billing_customer_create_v1', 'billing_party_save_v1',
    'business_move_confirm_v1', 'business_move_undo_v1', 'business_old_records_answer_v1', 'change_counterpart_v1', 'class_buy_v1',
    'class_reserve_v1', 'clear_sample_data', 'create_business_v1', 'create_managed_member',
    'create_organisation_house_once', 'create_sample_data', 'create_workspace', 'create_workspace_once',
    'create_workspace_twin', 'decide_billing_party_link_v1', 'decide_party_link_v1',
    'decide_workspace_application', 'decline_event_v1', 'delete_site', 'discard_customer_order_draft_v1',
    'erase_my_membership', 'join_by_invitation', 'join_workspace', 'keep_one_time_customer_v1',
    'leave_workspace', 'link_new_record_by_code_v1', 'members', 'propose_counterpart_v1',
    'records_join_v1', 'records_separate_v1', 'remote_order_decline_v1', 'remote_order_line_choose_v1',
    'request_house_membership', 'request_member_status_change',
    'request_public_workspace_profile', 'request_subscription_change', 'respond_to_event',
    'save_customer_order_draft_v1', 'schedule_member_pause', 'schedule_member_share_change', 'sell_guest_pass',
    'send_counterpart_v1', 'session_book_for_client_v1', 'session_walk_in_v1', 'set_co_owner', 'set_customer_group_v1', 'set_customer_payment_method_v1',
    'set_managed_access', 'set_member_customer_capacity', 'set_member_einvoice_address', 'set_member_home_site',
    'set_member_kiosk', 'set_member_level_permission', 'set_member_reservation_limit',
    'set_member_simultaneous_limit', 'set_member_vat_treatment', 'set_personal_preferences',
    'stuck_decisions_settle_v1', 'supply_customer_country_v1', 'take_counterpart_v1', 'take_invoice_payment_v1', 'take_on_apply_v1',
    'take_on_check_v1', 'unchosen_plans_clear_v1', 'unset_my_kiosk', 'update_managed_identity',
    'workspace_day_run_v1',
  },
  // a payment on its way back, and somebody who looked at it
  'reversals': {
    'workspace_day_run_v1',
    'class_buy_cancel_v1', 'class_withdraw_v1', 'open_payment_intent', 'open_standalone_payment_intent_v1',
    'payment_adjustment_say_v1', 'payment_intents', 'review_payment_reversal_v1', 'session_withdrawal_settle_v1', 'withdraw_payment_claim',
  },
  // a bill sent for a decision, decided or changed
  'purchaseApprovals': {
    'apply_supplier_credit_note_v1', 'decide_purchase_v1', 'link_purchase_to_order_v1', 'project_work_v1',
    'purchase_documents', 'qualify_purchase_tax_v1', 'save_purchase_draft_v1', 'session_fee_statement_confirm_v1',
    'session_fee_statement_link_invoice_v1', 'set_purchase_category_v1', 'submit_purchase_v1',
    'take_back_supplier_credit_note_v1', 'take_over_einvoice_v1',
  },
  // a report fetched or handled
  'settlementReviews': {
    'mark_settlement_review_handled_v1', 'mollie-settlements', 'provider_settlement_reviews',
  },
  // an invoice that arrived or was taken over, and the purchase it is in
  'linkedInvoices': {
    'apply_supplier_credit_note_v1', 'decide_purchase_v1', 'deliver_linked_invoice_v1',
    'einvoice_delivery_file_into_inbox_v1', 'einvoice_inbox', 'einvoice_inbox_entry_v1', 'refuse_einvoice_v1',
    'ingest_einvoice', 'link_purchase_source_v1',
    'link_purchase_to_order_v1', 'match_einvoice', 'project_work_v1', 'purchase_documents', 'purchase_sources',
    'qualify_purchase_tax_v1', 'reject_einvoice', 'resolve_supplier_review', 'save_purchase_draft_v1',
    'session_fee_statement_confirm_v1', 'session_fee_statement_link_invoice_v1', 'set_purchase_category_v1',
    'submit_purchase_v1', 'take_back_supplier_credit_note_v1', 'take_over_einvoice_v1',
  },
  // an invoice that arrived, was matched, refused or taken over
  'eInvoiceInbox': {
    'apply_supplier_credit_note_v1', 'decide_purchase_v1', 'deliver_linked_invoice_v1', 'einvoice_deliveries',
    'einvoice_delivery_file_into_inbox_v1', 'einvoice_delivery_unreadable_v1', 'einvoice_inbox',
    'einvoice_inbox_entry_v1', 'refuse_einvoice_v1', 'einvoice_upload_store_v1', 'ingest_einvoice', 'link_purchase_source_v1', 'link_purchase_to_order_v1',
    'match_einvoice', 'project_work_v1', 'purchase_documents', 'purchase_sources', 'qualify_purchase_tax_v1',
    'reject_einvoice', 'resolve_supplier_review', 'save_purchase_draft_v1', 'session_fee_statement_confirm_v1',
    'session_fee_statement_link_invoice_v1', 'set_purchase_category_v1', 'submit_purchase_v1',
    'take_back_supplier_credit_note_v1', 'take_over_einvoice_v1',
  },
  // a statement read in, and what became of a movement
  'bankLines': {
    'allocate_bank_line_v1', 'attach_bank_line_payment_v1', 'bank_statement_lines', 'bank_statements', 'book_bank_line_v1',
    'decide_workspace_application', 'decline_event_v1', 'import_bank_statement_v1', 'import_bank_statement_v2',
    'link_bank_line_payout_v1', 'match_bank_line_recorded_v1', 'match_bank_line_till_cards_v1', 'match_bank_line_v1', 'move_payment_credit_v1', 'pair_bank_lines_v1',
    'pay_bill_from_bank_line_v1', 'pay_credited_bill_from_bank_line_v1', 'reconcile_bank_line_out_v1', 'reconcile_bank_line_refund_part_v1',
    'reconcile_bank_line_refund_v1', 'reopen_bank_line_v1', 'request_member_status_change', 'respond_to_event',
    'return_bank_line_out_v1',
    'reverse_bank_line_bill_payment_v1', 'review_bank_line_v1', 'save_bank_account_v1', 'sell_guest_pass', 'set_aside_bank_line_v1',
    'stuck_decisions_settle_v1', 'take_bank_line_payment_v1', 'take_invoice_payment_v1',
    'unallocate_bank_line_v1', 'unmatch_bank_line_in_v1', 'unmatch_bank_line_recorded_v1', 'unmatch_bank_line_till_cards_v1', 'unreconcile_bank_line_out_v1',
    'unreconcile_bank_line_refund_v1',
  },
  // a return saved or filed
  'vatReturns': {
    'accounting-connect', 'file_vat_declaration_hmrc_v1', 'mark_vat_declaration_submitted', 'save_vat_declaration',
    'vat_declaration_take_till_v1', 'vat_declarations',
  },
  // a connection opened, signed in or ended
  'accountingConnections': {
    'accounting-connect', 'accounting_connections', 'business_move_undo_v1', 'open_accounting_connection_v1',
    'open_hmrc_connection_v1', 'set_accounting_credentials', 'set_accounting_token_v1',
  },
  // a paper that proves goods without VAT recorded or taken back, and an invoice issued, cancelled or credited
  'goodsProofs': {
    'appointment_book_for_client_v1', 'book_appointment_once', 'cancel_session_booking', 'class_buy_cancel_v1',
    'class_buy_v1', 'class_reserve_v1', 'class_withdraw_v1', 'close_customer_order_rest_v1',
    'confirm_customer_order_v1', 'convert_customer_quote_v1', 'create_invoice', 'create_invoice_receipted_v1',
    'create_invoice_replacement_v1', 'customer_order_rest_preview_v1', 'decide_workspace_application',
    'decline_event_v1', 'goods_proof_records', 'invoice_customer_order_v1', 'invoice_issue_draft',
    'invoice_issue_readiness', 'invoices', 'issue_invoice_credit_note_v1', 'issue_order_deposit_v1',
    'issue_quote_deposit_v1', 'issue_standalone_invoice_v1', 'make_order_deposit_v1', 'move_payment_credit_v1',
    'order_payment_deposit_v1', 'prepare_order_deposit_v1', 'prepare_order_invoice_v1',
    'prepare_quote_conversion_v1', 'prepare_quote_deposit_v1', 'preview_invoice_credit_note_v1',
    'preview_standalone_invoice_v1', 'record_goods_proof_v1', 'record_order_payment_v1', 'remote_order_confirm_v1',
    'request_invoice_issue',
    'request_invoice_issue_v1', 'request_invoice_void', 'request_invoice_void_v1', 'request_refund', 'request_refund_v1',
    'request_member_status_change', 'respond_to_event', 'sell_guest_pass', 'send_customer_quote_v1',
    'session_cancel_for_business_v1',
    'session_change_set_publish', 'session_course_book_v1', 'session_course_cancel_v1',
    'session_entitlement_sell_v1', 'session_entry_save', 'session_first_class_v1', 'session_join_request_decide_v1',
    'session_move_booking_v1', 'session_place_settle_v1', 'session_room_hire_invoice_v1',
    'session_subscription_change_v1', 'session_subscription_end_v1', 'session_subscriptions_bill_due',
    'session_withdrawal_settle_v1', 'settle_invoices', 'settle_invoices_v1',
    'stuck_decisions_settle_v1', 'take_invoice_payment_v1', 'unallocate_bank_line_v1', 'unmatch_bank_line_in_v1',
    'withdraw_goods_proof_v1',
    'workspace_day_run_v1',
  },
  // a request noted, extended or answered
  'rightsRequests': {
    'complete_rights_request', 'extend_rights_request', 'record_rights_request', 'rights_requests',
    'submit_rights_request',
  },
  // a link asked for, confirmed, refused or ended
  'linkRequests': {
    'billing_party_links', 'decide_billing_party_link_v1', 'decide_party_link_v1', 'link_new_record_by_code_v1',
    'party_links', 'request_billing_party_link_by_code_v1', 'request_party_link_v1',
    'revoke_billing_party_link_v1', 'revoke_party_link_v1', 'set_counterpart_auto_v1', 'set_counterpart_limit_v1', 'confirm_counterpart_limit_v1',
    'set_supplier_told_of_refusals_v1', 'share_party_link_hours_v1',
  },
  // a link of a supplier, its switch or its limit
  'supplierLinkLimits': {
    'confirm_counterpart_limit_v1', 'decide_billing_party_link_v1', 'decide_party_link_v1',
    'link_new_record_by_code_v1', 'party_links', 'request_billing_party_link_by_code_v1', 'request_party_link_v1',
    'revoke_billing_party_link_v1', 'revoke_party_link_v1', 'set_counterpart_auto_v1', 'set_counterpart_limit_v1',
    'set_supplier_told_of_refusals_v1', 'share_party_link_hours_v1',
  },
  // the same of a customer
  'customerLinkLimits': {
    'billing_party_links', 'confirm_counterpart_limit_v1', 'decide_billing_party_link_v1', 'decide_party_link_v1',
    'link_new_record_by_code_v1', 'request_billing_party_link_by_code_v1', 'revoke_billing_party_link_v1',
    'set_counterpart_auto_v1', 'set_counterpart_limit_v1',
  },
  // goods that move, a reorder point and what is on order; an answer to a payment and a payment taken back are here, since
  // they make or credit a deposit invoice with the issuer that also takes goods out
  'stockLow': {
    'workspace_day_run_v1',
    'accept_counterpart_change_v1', 'accept_counterpart_v1', 'add_counterpart_item_v1', 'cancel_purchase_order_v1',
    'cancel_session_booking', 'change_counterpart_v1', 'class_buy_cancel_v1', 'class_buy_v1', 'class_reserve_v1',
    'class_withdraw_v1', 'close_purchase_order_rest_v1', 'convert_customer_quote_v1',
    'counter_board_receipt_finalize_v1', 'counter_goods_return_v1', 'counter_hanging_receipts_v1',
    'counter_offline_sync_v1', 'counter_receipt_end_v1', 'counter_receipt_finalize_v1', 'counter_tender_request_v1', 'create_replenishment_draft_v1',
    'decide_workspace_application', 'decline_event_v1', 'deliver_goods_v1', 'invoice_customer_order_v1', 'issue_invoice_credit_note_v1',
    'issue_order_deposit_v1', 'issue_quote_deposit_v1', 'issue_standalone_invoice_v1', 'make_order_deposit_v1',
    'mark_purchase_order_sent_v1', 'move_payment_credit_v1', 'prepare_order_deposit_v1', 'prepare_order_invoice_v1',
    'prepare_quote_conversion_v1', 'prepare_quote_deposit_v1', 'preview_invoice_credit_note_v1',
    'preview_standalone_invoice_v1', 'propose_counterpart_v1',
    'purchase_order_goods_again_v1', 'purchase_orders', 'put_away_receipt_v1',
    'record_order_payment_v1', 'record_purchase_order_receipt_v1', 'record_receipt_and_put_away_v1',
    'remote_order_send_v1', 'remote_order_withdraw_v1', 'request_invoice_void', 'request_invoice_void_v1',
    'request_refund', 'request_refund_v1', 'resolve_purchase_order_send_v1',
    'request_member_status_change', 'respond_to_event', 'save_purchase_order_v1', 'save_stock_reorder_point_v1',
    'sell_guest_pass', 'send_counterpart_v1',
    'session_cancel_for_business_v1', 'session_change_set_publish', 'session_course_book_v1',
    'session_course_cancel_v1', 'session_entitlement_sell_v1', 'session_entry_save', 'session_first_class_v1',
    'session_join_request_decide_v1', 'session_move_booking_v1', 'session_place_settle_v1',
    'session_room_hire_invoice_v1', 'session_subscription_change_v1', 'session_subscription_end_v1',
    'session_subscriptions_bill_due', 'session_withdrawal_settle_v1', 'set_delivery_tracking_v1',
    'set_order_ship_dates_v1', 'stock_consume_v1', 'stock_count_decide_v1', 'stock_hu_move_v1', 'stock_loss_v2',
    'stock_move_v1', 'stock_movements', 'stock_reorder_points', 'stock_return_v1', 'stock_transfer_load_v1',
    'stock_transfer_receive_v1', 'stock_transfer_v1', 'stuck_decisions_settle_v1', 'take_counterpart_v1',
    'take_invoice_payment_v1', 'take_on_apply_v1', 'take_on_check_v1', 'take_on_undo_v1', 'unallocate_bank_line_v1',
    'unmatch_bank_line_in_v1',
  },
  // a count recorded or decided
  'stockCounts': {
    'stock_count_decide_v1', 'stock_count_record_v1', 'stock_count_record_with_reason_v1', 'stock_count_tag_read_v1',
    'stock_counts', 'stock_cycle_count_line_v1',
  },
  // a task counted or skipped
  'stockCountTasks': {
    'workspace_day_run_v1',
    'stock_count_tag_read_v1', 'stock_count_tasks', 'stock_cycle_count_line_v1', 'stock_cycle_skip_line_v1',
  },
  // goods loaded and received
  'stockTransfers': {
    'stock_transfer_load_v1', 'stock_transfer_receive_v1', 'stock_transfers',
  },
  // a place offered, taken or let go
  'placeOffers': {
    'workspace_day_run_v1',
    'appointment_book_for_client_v1', 'book_appointment_once', 'book_session_once', 'cancel_session_booking',
    'class_buy_cancel_v1', 'class_buy_v1', 'class_reserve_v1', 'class_withdraw_v1', 'reschedule_appointment_once',
    'session_book_for_client_v1', 'session_bookings', 'session_cancel_for_business_v1', 'session_change_set_publish',
    'session_check_in_door_v1', 'session_check_in_me_v1', 'session_check_in_v1', 'session_course_book_v1',
    'session_course_cancel_v1', 'session_entry_save', 'session_first_class_v1', 'session_join_request_decide_v1',
    'session_mark_attendance_v1', 'session_move_booking_v1', 'session_place_settle_v1', 'session_walk_in_v1',
    'session_withdrawal_settle_v1',
  },
  // an answer recorded, or the sale it belongs to gone on
  'cardPayments': {
    'counter_board_receipt_draft_v1', 'counter_board_receipt_finalize_v1', 'counter_hanging_receipts_v1',
    'counter_invoice_payment_reverse_v1', 'counter_invoice_payment_v1', 'counter_offline_sync_v1', 'counter_receipt_draft_v1',
    'counter_receipt_end_v1', 'counter_receipt_finalize_v1', 'counter_tender_reconcile_v1', 'counter_tender_request_v1',
    'counter_tender_resolve_v1', 'counter_tenders', 'counter_tse_transfer_begin_v1',
  },
  // a sale signed, or its transaction swept after a till session
  'tillSignatures': {
    'counter_board_receipt_draft_v1', 'counter_offline_sync_v1', 'counter_receipt_draft_v1', 'counter_receipt_end_v1',
    'counter_tse_begin_v1', 'counter_tse_correction_begin_v1', 'counter_tse_lifecycle_v1', 'counter_tse_sweep_v1',
    'counter_tse_transactions', 'counter_tse_transfer_begin_v1', 'counter-tse-de',
  },
  // an e-mail sent, and what a person says of one
  'invoiceMails': {
    'begin_invoice_email_v1', 'begin_reminder_email_v1', 'invoice_email_sends', 'reminder_email_sends', 'resolve_invoice_email_v1',
    'resolve_reminder_email_v1', 'send-invoice-email', 'send-reminder-email',
  },
  'orderMails': {
    'begin_purchase_order_send_v1', 'purchase_order_sends', 'resolve_purchase_order_send_v1', 'send-purchase-order',
  },
  'classNotices': {'session_notice_deliveries', 'workspace_day_run_v1'},
  'accountingTransfers': {
    'accounting-connect', 'accounting_deliveries', 'record_accounting_delivery', 'record_file_deliveries_v1',
  },
  'accountingUnclear': {
    'accounting-connect', 'accounting_deliveries', 'record_accounting_delivery', 'record_file_deliveries_v1',
  },
  // a pass renewed, given, used up or taken back
  'passNotices': {
    'appointment_book_for_client_v1', 'book_appointment_once', 'book_session_once', 'cancel_session_booking',
    'class_buy_cancel_v1', 'class_buy_v1', 'class_reserve_v1', 'class_withdraw_v1', 'counter_hanging_receipts_v1',
    'counter_receipt_end_v1', 'counter_tender_request_v1', 'reschedule_appointment_once', 'session_book_for_client_v1',
    'session_cancel_for_business_v1', 'session_change_set_publish', 'session_course_book_v1', 'session_course_cancel_v1',
    'session_entitlement_freeze_v1', 'session_entitlement_give_back_v1', 'session_entitlement_grant_v1',
    'session_entitlement_sell_v1', 'session_entitlements', 'session_entry_save', 'session_first_class_v1',
    'session_join_request_decide_v1', 'session_move_booking_v1', 'session_notice_deliveries', 'session_place_settle_v1',
    'session_subscription_change_v1', 'session_subscription_open_v1', 'session_subscriptions_bill_due', 'session_walk_in_v1',
    'session_withdrawal_settle_v1', 'workspace_day_run_v1',
    'session_subscription_end_v1',
  },
  // a room moved again or cancelled
  'roomNotices': {
    'cancel_session_room_reservation_v1', 'move_session_room_reservation_v1', 'reserve_session_room_once',
    'session_notice_deliveries', 'session_room_reservations', 'workspace_day_run_v1',
  },
  'refusedStatuses': {'identity_status_outbox', 'membership_fact_state', 'instance_refused_statuses_again_v1', 'instance_refused_statuses_settle_v1'},
};
