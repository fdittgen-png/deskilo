// SPDX-License-Identifier: AGPL-3.0-or-later
import 'feature_when_off_kind.dart';
import 'workspace_feature.dart';

/// What each switch does when it is off, for the till, the stock and the sessions.
const Map<WorkspaceFeature, WhenOff> whenOffTrade = {
  WorkspaceFeature.sessions: Refuses(
    [
      'book_session_once', 'cancel_session_booking', 'cancel_session_room_reservation_v1', 'class_publish_v1',
      'session_book_for_client_v1', 'session_cancel_for_business_v1', 'session_change_set_publish',
      'session_change_set_save', 'session_check_in_door_v1', 'session_check_in_me_v1', 'session_check_in_v1',
      'session_course_book_v1', 'session_course_cancel_v1', 'session_engagement_set_v1', 'session_entry_save',
      'session_first_class_v1', 'session_join_request_decide_v1', 'session_join_request_send_v1',
      'session_join_request_withdraw_v1', 'session_late_check_in_v1', 'session_mark_attendance_v1',
      'session_move_booking_v1', 'session_note_write_v1', 'session_place_settle_v1', 'session_practitioner_account_v1',
      'session_substitute_request_v1', 'session_walk_in_v1',
    ],
    'the classes, courses and appointments with their timetable and roster',
  ),
  WorkspaceFeature.sessionPasses: Refuses(
    [
      'class_buy_v1', 'session_entitlement_freeze_v1', 'session_entitlement_give_back_v1',
      'session_entitlement_grant_v1', 'session_entitlement_sell_v1',
    ],
    'the passes and memberships that pay for a session, with their pages',
  ),
  WorkspaceFeature.sessionNotices: Refuses(
    ['session_notice_choice_set_v1'],
    'the notices to a person about their booked session, and their choice of them',
  ),
  WorkspaceFeature.sessionAppointments: Refuses(
    [
      'appointment_book_for_client_v1', 'appointment_reassign_v1', 'book_appointment_once',
      'reschedule_appointment_once',
    ],
    'the page that books an appointment and the free times on it',
  ),
  WorkspaceFeature.sessionRequests: Refuses(
    ['session_join_mode_set_v1', 'session_join_request_decide_v1', 'session_join_request_send_v1'],
    'the request to join a class; one books it directly',
  ),
  WorkspaceFeature.sessionRoomReservations: Refuses(
    ['move_session_room_reservation_v1', 'reserve_session_room_once'],
    'the reservation of a room by a practitioner and its menu entry',
  ),
  WorkspaceFeature.sessionRoomHire: Refuses(
    ['session_practitioner_billing_customer_set_v1', 'session_room_hire_invoice_v1'],
    'the price a practitioner pays for a room and the invoice for it',
  ),
  WorkspaceFeature.sessionFreelanceFees: Refuses(
    [
      'session_fee_rule_save_v1', 'session_fee_statement_confirm_v1', 'session_fee_statement_line_v1',
      'session_fee_statement_link_invoice_v1', 'session_fee_statement_propose_v1',
    ],
    'the fees of a teacher and the statement of each month',
  ),
  WorkspaceFeature.stockManagement: Refuses(
    [
      'counter_goods_return_v1', 'create_stock_item_v1', 'item_group_assign_v1', 'item_group_delete_v1',
      'item_group_save_v1', 'item_override_save_v1', 'save_item_dimension_v1', 'save_item_variants_v1',
      'save_stock_item_v1', 'save_stock_location_v1', 'save_stock_reorder_point_v1', 'save_supplier_item_mapping_v1',
      'set_items_on_sale_v1', 'set_stock_home_v1', 'stock_consume_v1', 'stock_count_decide_v1', 'stock_count_plan_save_v1', 'stock_hu_make_v1',
      'stock_hu_move_v1', 'stock_hu_repack_v1', 'stock_hu_unpack_v1', 'stock_loss_v2', 'stock_move_v1',
      'stock_return_v1', 'stock_tag_bind_v1', 'stock_tag_retire_v1', 'stock_transfer_load_v1',
      'stock_transfer_receive_v1', 'stock_transfer_v1',
    ],
    'every page of the stock: items, places, deliveries, moves and counts',
  ),
  WorkspaceFeature.stockLots: ShownNoMore('the choice to track an item by lot or by expiry date'),
  WorkspaceFeature.stockReceiving: Refuses(
    ['put_away_receipt_v1', 'record_receipt_and_put_away_v1'],
    'the putting away of a delivery into places and lots',
  ),
  WorkspaceFeature.stockTakeOut: Refuses(
    ['stock_consume_v1', 'stock_loss_v2'],
    'the taking out of goods for use or as a loss',
  ),
  WorkspaceFeature.stockRecipes: Refuses(
    ['save_item_composition_v1'],
    'what an item is made of, and how many can still be made',
  ),
  WorkspaceFeature.stockReorder: Refuses(
    ['save_stock_reorder_point_v1'],
    'the minimum of an item, its alert and the list of what to order',
  ),
  WorkspaceFeature.stockReturns: Refuses(
    ['stock_return_v1'],
    'the return of goods against their sale, and the correction of a move',
  ),
  WorkspaceFeature.stockCounts: Refuses(
    [
      'stock_count_decide_v1', 'stock_count_record_v1', 'stock_count_record_with_reason_v1', 'stock_count_tag_read_v1',
      'stock_cycle_count_line_v1',
    ],
    'the count of an item at a place, and its approval',
  ),
  WorkspaceFeature.stockCycleCounts: Refuses(
    ['stock_count_plan_save_v1'],
    'the plans of the spot checks and the tasks they make',
  ),
  WorkspaceFeature.stockItemGroups: Refuses(
    ['item_group_assign_v1', 'item_group_delete_v1', 'item_group_save_v1', 'item_override_save_v1'],
    'the page of the groups that share settings between items',
  ),
  WorkspaceFeature.stockTags: Refuses(
    ['stock_tag_bind_v1', 'stock_tag_retire_v1'],
    'the tags on items, batches and places, and their reading',
  ),
  WorkspaceFeature.stockScanning: ShownNoMore('the scan field and the camera on the sheets of the stock'),
  WorkspaceFeature.counterReceipts: Refuses(
    [
      'counter_board_receipt_draft_v1', 'counter_board_receipt_finalize_v1', 'counter_cash_entry_v1',
      'counter_discount_approve_v1', 'counter_goods_return_v1', 'counter_invoice_payment_reverse_v1',
      'counter_invoice_payment_v1', 'counter_offline_sync_v1', 'counter_receipt_copy_v1', 'counter_receipt_correct_v1',
      'counter_receipt_draft_v1', 'counter_receipt_finalize_v1', 'counter_refund_v1', 'counter_session_open_v1',
      'counter_tender_reconcile_v1', 'counter_tender_request_v1', 'counter_tender_resolve_v1', 'counter_till_save_v3',
      'counter_tse_begin_v1', 'counter_tse_correction_begin_v1', 'counter_tse_lifecycle_v1',
      'counter_tse_transfer_begin_v1',
    ],
    'the till with every sale, its receipts and its tenders',
  ),
  WorkspaceFeature.counterTillSessions: Refuses(
    [
      'counter_cash_entry_v1', 'counter_day_close_v1', 'counter_offline_sync_v1', 'counter_period_close_v1',
      'counter_session_close_v1', 'counter_session_open_v1', 'counter_till_save_v3', 'counter_tse_sweep_v1',
    ],
    'the till with its float, its count and its close of the day',
  ),
  WorkspaceFeature.stockTagReads: Refuses(
    ['stock_count_tag_read_v1'],
    'the button that reads many tags at once',
  ),
  WorkspaceFeature.stockExpiryReport: ShownNoMore('the printed list of the lots that expire'),
  WorkspaceFeature.stockHandlingUnits: Refuses(
    ['stock_hu_make_v1', 'stock_hu_move_v1', 'stock_hu_repack_v1', 'stock_hu_unpack_v1'],
    'the pallets and cartons goods move in, with their page',
  ),
  WorkspaceFeature.counterOfflineCash: Refuses(
    ['counter_offline_sync_v1'],
    'the sale for cash while the connection is lost',
  ),
  WorkspaceFeature.counterTillLayout: Refuses(
    ['till_layout_publish_v1', 'till_layout_reset_v1', 'till_layout_save_v1'],
    'the page that lays out a till; the till shows its built-in keys',
  ),
  WorkspaceFeature.counterReceiptPrinter: Refuses(
    ['counter_till_save_v3'],
    'the printer of a till and the drawer it opens',
  ),
  WorkspaceFeature.counterEmbeddedTerminal: Refuses(
    [
      'counter_board_receipt_draft_v1', 'counter_board_receipt_finalize_v1', 'till_terminal_approve_v1',
      'till_terminal_code_cancel_v1', 'till_terminal_code_create_v1', 'till_terminal_kiosk_set_v1',
      'till_terminal_lease_grant_v1', 'till_terminal_place_set_v1', 'till_terminal_purpose_set_v1',
      'till_terminal_revoke_v1',
    ],
    'the page of the till boards, and every sale on such a board',
  ),
  WorkspaceFeature.counterCashReasons: Refuses(
    ['counter_cash_reason_save_v1'],
    "the business's own reasons for cash in and out; the built-in ones stay",
  ),
  WorkspaceFeature.stockLabels: Refuses(
    ['stock_label_items_v1'],
    'the choice of a label format and the printing of shelf labels',
  ),
  WorkspaceFeature.counterStockOnKeys: Refuses(
    ['counter_till_stock_v1'],
    'the number in stock on a key of the till',
  ),
  WorkspaceFeature.tillCategories: Refuses(
    ['till_category_save_v1'],
    'the page of the categories the keys of the till are grouped by',
  ),
  WorkspaceFeature.stockCountReasons: Refuses(
    ['stock_count_record_with_reason_v1'],
    'the reason chosen from a list for a count that differs',
  ),
  WorkspaceFeature.counterTagSales: ShownNoMore('the reading of tags beside the scan field of the till'),
  WorkspaceFeature.goodsDelivery: Refuses(
    ['deliver_goods_v1', 'set_delivery_tracking_v1'],
    'the delivery of goods apart from their invoice',
  ),
  WorkspaceFeature.counterTseDe: Refuses(
    ['counter_dsfinvk_record_v1'],
    'the signature of a German till by its TSE and the export for the tax office',
  ),
  WorkspaceFeature.counterIscaFr: Refuses(
    ['counter_period_close_v1'],
    'the signed journal of a French till and its close of a month or year',
  ),
};
