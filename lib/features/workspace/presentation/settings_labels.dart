// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2484 -- the words of the registry. A setting's name, its hint and its
// group are user-facing text, so they come from the ARB files; the registry
// row carries only the key. A key with no entry here still shows (as its
// key), so a missing label is visible, never blank -- and
// `settings_labels_test` fails until a seeded key has one.
import '../../../core/settings/setting_group.dart';
import '../../../core/settings/settings.dart';
import '../../../l10n/app_localizations.dart';
import 'calendar_setting_words.dart';
import 'file_limit_setting_words.dart';
import 'quote_setting_words.dart';
import 'server_room_setting_words.dart';
import 'take_on_setting_words.dart';
import 'till_second_person_setting_words.dart';

String settingLabel(AppLocalizations l10n, String key) => switch (key) {
      'messaging.edit_window_minutes' => l10n.settingLabelMessagingEditWindowMinutes,
      'messaging.thread_poll_seconds' => l10n.settingLabelMessagingThreadPollSeconds,
      'messaging.inbox_poll_seconds' => l10n.settingLabelMessagingInboxPollSeconds,
      'messaging.inbox_page_size' => l10n.settingLabelMessagingInboxPageSize,
      'booking.check_in_leeway_minutes' => l10n.settingLabelBookingCheckInLeewayMinutes,
      'booking.check_in_reminder_lead_minutes' => l10n.settingLabelBookingCheckInReminderLeadMinutes,
      'booking.check_in_reminder_lookahead_days' => l10n.settingLabelBookingCheckInReminderLookaheadDays,
      'booking.walk_up_window_minutes' => l10n.settingLabelBookingWalkUpWindowMinutes,
      'booking.walk_up_floor_minutes' => l10n.settingLabelBookingWalkUpFloorMinutes,
      'booking.intent_ledger_cap' => l10n.settingLabelBookingIntentLedgerCap,
      'billing.max_advance_days' => l10n.settingLabelBillingMaxAdvanceDays,
      'directory.upcoming_window_days' => l10n.settingLabelDirectoryUpcomingWindowDays,
      'presence.online_window_minutes' => l10n.settingLabelPresenceOnlineWindowMinutes,
      'dunning.first_after_days' => l10n.settingLabelDunningFirstAfterDays,
      'security.badge_lockout_failures' => l10n.settingLabelSecurityBadgeLockoutFailures,
      'security.badge_lockout_minutes' => l10n.settingLabelSecurityBadgeLockoutMinutes,
      'security.invitation_expiry_days' => l10n.settingLabelSecurityInvitationExpiryDays,
      'mcp.confirmation_expiry_minutes' => l10n.settingLabelMcpConfirmationExpiryMinutes,
      'mcp.probe_freshness_minutes' => l10n.settingLabelMcpProbeFreshnessMinutes,
      'messaging.group_creation_per_hour' => l10n.settingLabelMessagingGroupCreationPerHour,
      'messaging.message_requests_per_day' => l10n.settingLabelMessagingMessageRequestsPerDay,
      _ => _rangeSettingLabel(l10n, key),
    };

/// #2487 -- the export window and the four read-only query-range guardrails.
String _rangeSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'readiness.recent_export_days' => l10n.settingLabelReadinessRecentExportDays,
      'mcp.notice_read_retention_days' => l10n.settingLabelMcpNoticeReadRetentionDays,
      'vat.vies_evidence_days' => l10n.settingLabelVatViesEvidenceDays,
      'retention.us_years' => l10n.settingLabelRetentionUsYears,
      'assets.valuation_max_rows' => l10n.settingLabelAssetsValuationMaxRows,
      'bi.batch_max_requests' => l10n.settingLabelBiBatchMaxRequests,
      'purchase.single_approval_below_units' => l10n.settingLabelPurchaseSingleApproval,
      'purchase.payment_checker_from_units' => l10n.settingLabelPurchasePaymentChecker, 'purchase.variance_tolerance_percent' => l10n.settingLabelPurchaseVarianceTolerance, // #4968
      'purchase.supplier_lookup_timeout_seconds' => l10n.settingLabelPurchaseSupplierLookupTimeoutSeconds,
      'purchase.supplier_lookup_per_minute' => l10n.settingLabelPurchaseSupplierLookupPerMinute,
      'mcp.read_range_days' => l10n.settingLabelMcpReadRangeDays,
      'calendar.range_days' => l10n.settingLabelCalendarRangeDays,
      'kpi.capacity_range_days' => l10n.settingLabelKpiCapacityRangeDays,
      'kpi.finance_range_months' => l10n.settingLabelKpiFinanceRangeMonths,
      'personal.read_concurrency' => l10n.settingLabelPersonalReadConcurrency,
      'personal.read_timeout_seconds' => l10n.settingLabelPersonalReadTimeoutSeconds,
      'personal.reservation_page_size' => l10n.settingLabelPersonalReservationPageSize,
      'personal.reservation_window_days' => l10n.settingLabelPersonalReservationWindowDays,
      'personal.reservation_max_window_days' => l10n.settingLabelPersonalReservationMaxWindowDays,
      'personal.message_directory_page_size' => l10n.settingLabelPersonalMessageDirectoryPageSize,
      'personal.message_directory_query_length' => l10n.settingLabelPersonalMessageDirectoryQueryLength,
      _ => _federationSettingLabel(l10n, key),
    };

/// #2562/#2563 -- the identity freshness, the backchannel retention and answer wait.
String _federationSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'identity.status_assertion_lifetime_seconds' => l10n.settingLabelIdentityStatusAssertionLifetimeSeconds,
      'identity.status_reconcile_seconds' => l10n.settingLabelIdentityStatusReconcileSeconds,
      'identity.clock_skew_seconds' => l10n.settingLabelIdentityClockSkewSeconds,
      'federation.retention_hours' => l10n.settingLabelFederationRetentionHours,
      'federation.answer_wait_seconds' => l10n.settingLabelFederationAnswerWaitSeconds,
      'federation.fact_drain_batch' => l10n.settingLabelFederationFactDrainBatch,
      _ => _biReportSettingLabel(l10n, key),
    };

/// #2579 -- the bounds of a saved report.
String _biReportSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'bi.batch_time_budget_ms' => l10n.settingLabelBiBatchTimeBudgetMs,
      'bi.series_months' => l10n.settingLabelBiSeriesMonths,
      'bi.series_quarters' => l10n.settingLabelBiSeriesQuarters,
      'bi.series_years' => l10n.settingLabelBiSeriesYears,
      'bi.report_max_pages' => l10n.settingLabelBiReportMaxPages,
      'bi.report_max_visuals' => l10n.settingLabelBiReportMaxVisuals,
      'bi.report_max_bytes' => l10n.settingLabelBiReportMaxBytes,
      'bi.detail_page_size' => l10n.settingLabelBiDetailPageSize,
      _ => _counterSettingLabel(l10n, key),
    };

/// #4184 -- the counter receipt settings.
String _counterSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'counter.fiscal_obligation' => l10n.settingLabelCounterFiscalObligation,
      'counter.document_channel' => l10n.settingLabelCounterDocumentChannel,
      'counter.layout_max_cells' => l10n.settingLabelCounterLayoutMaxCells,
      'counter.max_discount_percent' => l10n.settingLabelCounterMaxDiscount,
      'counter.terminal_pair_minutes' => l10n.settingLabelCounterTerminalPairMinutes,
      'counter.terminal_pair_attempts' => l10n.settingLabelCounterTerminalPairAttempts,
      'counter.terminal_operator_minutes' => l10n.settingLabelCounterTerminalOperatorMinutes,
      'counter.layout_cashier_reorder' => l10n.settingLabelCounterLayoutCashierReorder,
      'counter.customerless_sales' => l10n.settingLabelCounterCustomerlessSales,
      'counter.blind_count' => l10n.settingLabelCounterBlindCount,
      'counter.count_by_denomination' => l10n.settingLabelCounterCountByDenomination,
      'counter.offline_max_minutes' => l10n.settingLabelCounterOfflineMaxMinutes,
      'counter.offline_max_sales' => l10n.settingLabelCounterOfflineMaxSales,
      'counter.offline_price_tolerance_percent' => l10n.settingLabelCounterOfflinePriceTolerance,
      'counter.selling_place' => l10n.settingLabelCounterSellingPlace,
      'counter.tse_outage_cutoff_hours' => l10n.settingLabelCounterTseOutageCutoffHours, 'counter.commissioning_mode' => l10n.settingLabelCounterCommissioningMode, 'counter.fiscal_year_start_month' => l10n.settingLabelCounterFiscalYearStartMonth, // #4932, #4929
      _ => tillCashSettingLabel(l10n, key, (l, k) => takeOnSettingLabel(l, k, _itemGroupSettingLabel)),
    };

/// #4361 -- the defaults an item group falls back to.
String _itemGroupSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'stock.group_default_tag_mode' => l10n.settingLabelStockGroupDefaultTagMode,
      'stock.group_default_count_days' => l10n.settingLabelStockGroupDefaultCountDays,
      'stock.price_rounding' => l10n.settingLabelStockPriceRounding,
      'stock.tag_rebind_grace_days' => l10n.settingLabelStockTagRebindGraceDays,
      'stock.repeated_scan' => l10n.settingLabelStockRepeatedScan,
      'stock.invoice_sale_place' => l10n.settingLabelStockInvoiceSalePlace,
      'stock.tag_read_max_tags' => l10n.settingLabelStockTagReadMaxTags,
      'stock.tag_read_unit_as_quantity' => l10n.settingLabelStockTagReadUnitAsQuantity,
      _ => _bankSettingLabel(l10n, key),
    };

/// #2380 -- the bank statement import's bounds and suggestion window.
String _bankSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'bank.import_max_bytes' => l10n.settingLabelBankImportMaxBytes,
      'bank.import_max_lines' => l10n.settingLabelBankImportMaxLines,
      'bank.match_window_days' => l10n.settingLabelBankMatchWindowDays,
      _ => fileLimitSettingLabel(
          l10n, key, (l, k) => quoteSettingLabel(l, k, (l2, k2) => clientRecordSettingLabel(l2, k2, _recordsSettingLabel))),
    };

/// #2378 -- where the records are kept: the operator's declaration and the
/// CRA authorisation of a Canadian space.
String _recordsSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'records.hosting_country' => l10n.settingLabelRecordsHostingCountry,
      'records.invoice_originals_sweep' =>
        l10n.settingLabelRecordsInvoiceOriginalsSweep,
      'business.kind' => l10n.settingLabelBusinessKind,
      'business.more_kinds' => l10n.settingLabelBusinessMoreKinds,
      'records.cra_authorisation_reference' => l10n.settingLabelRecordsCraReference,
      'security.badge_pin_min_length' => l10n.settingLabelSecurityBadgePinMinLength,
      'security.badge_workspace_failure_limit' => l10n.settingLabelSecurityBadgeWorkspaceFailureLimit,
      'security.badge_signin_where' => l10n.settingLabelSecurityBadgeSigninWhere, 'kiosk.form_quiet_seconds' => l10n.settingLabelKioskFormQuietSeconds, 'kiosk.form_answer_seconds' => l10n.settingLabelKioskFormAnswerSeconds,
      'stock.allow_negative' => l10n.settingLabelStockAllowNegative,
      'stock.address_separator' => l10n.settingLabelStockAddressSeparator,
      'business.shop_type' => l10n.settingLabelBusinessShopType,
      'stock.weighed_goods' => l10n.settingLabelStockWeighedGoods,
      'stock.cycle_count_high_value_minor' => l10n.settingLabelStockCycleCountHighValueMinor,
      'stock.cycle_count_overdue_days' => l10n.settingLabelStockCycleCountOverdueDays,
      'stock.expiry_horizon_days' => l10n.settingLabelStockExpiryHorizonDays,
      'security.badge_identify_per_tag_limit' => l10n.settingLabelSecurityBadgeIdentifyPerTagLimit,
      'security.badge_identify_per_source_limit' => l10n.settingLabelSecurityBadgeIdentifyPerSourceLimit,
      'privacy.member_self_service' => l10n.settingLabelPrivacyMemberSelfService,
      'purchase.item_cost_method' => l10n.settingLabelPurchaseItemCostMethod,
      _ => _liveUpdateSettingLabel(l10n, key),
    };

/// #2488 -- the map's tile server and the directory's geocoder.
String _regionSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'directory.geocoder_url' => l10n.settingLabelDirectoryGeocoderUrl,
      'directory.tile_url_template' => l10n.settingLabelDirectoryTileUrlTemplate,
      'locale.default_currency' => l10n.settingLabelLocaleDefaultCurrency,
      'locale.default_country' => l10n.settingLabelLocaleDefaultCountry,
      'locale.default_locale' => l10n.settingLabelLocaleDefaultLocale,
      'locale.default_week_start' => l10n.settingLabelLocaleDefaultWeekStart,
      _ => serverRoomSettingLabel(l10n, key, _paymentSettingLabel),
    };

/// #3098, #3099 -- how often the app re-reads: after an absence, and the
/// inbox's timeout sweep.
String _liveUpdateSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'presence.resync_after_away_minutes' => l10n.settingLabelPresenceResyncAfterAwayMinutes,
      'messaging.inbox_sweep_interval_seconds' => l10n.settingLabelMessagingInboxSweepIntervalSeconds,
      _ => _sessionSettingLabel(l10n, key),
    };

/// #3632 -- the booking rules of the sessions (1078).
String _sessionSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'sessions.booking_opens_days' => l10n.settingLabelSessionsBookingOpensDays,
      'sessions.booking_closes_minutes' => l10n.settingLabelSessionsBookingClosesMinutes,
      'sessions.cancel_deadline_hours' => l10n.settingLabelSessionsCancelDeadlineHours,
      'sessions.late_cancel_cost' => l10n.settingLabelSessionsLateCancelCost,
      'sessions.no_show_cost' => l10n.settingLabelSessionsNoShowCost,
      'sessions.check_in_opens_minutes' => l10n.settingLabelSessionsCheckInOpensMinutes,
      'sessions.self_check_in_minutes' => l10n.settingLabelSessionsSelfCheckInMinutes,
      'sessions.attendance_close_minutes' => l10n.settingLabelSessionsAttendanceCloseMinutes,
      'sessions.max_places_per_person' => l10n.settingLabelSessionsMaxPlacesPerPerson,
      'sessions.waiting_list' => l10n.settingLabelSessionsWaitingList,
      'sessions.waiting_promote_until_minutes' => l10n.settingLabelSessionsWaitingPromoteUntilMinutes,
      'sessions.offer_hold_minutes' => l10n.settingLabelSessionsOfferHoldMinutes,
      'sessions.reminder_lead_minutes' => l10n.settingLabelSessionsReminderLeadMinutes,
      'sessions.pass_ending_lead_days' => l10n.settingLabelSessionsPassEndingLeadDays,
      'sessions.min_participants' => l10n.settingLabelSessionsMinParticipants,
      'sessions.min_participants_check_hours' => l10n.settingLabelSessionsMinParticipantsCheckHours,
      'menu.staff_first_activity' => l10n.settingLabelMenuStaffFirstActivity, // #4620
      'menu.member_first_activity' => l10n.settingLabelMenuMemberFirstActivity,
      _ => calendarSettingLabel(l10n, key, _regionSettingLabel),
    };

String? settingHint(AppLocalizations l10n, String key) => switch (key) {
      'messaging.edit_window_minutes' => l10n.settingHintMessagingEditWindowMinutes,
      'messaging.thread_poll_seconds' => l10n.settingHintMessagingThreadPollSeconds,
      'messaging.inbox_poll_seconds' => l10n.settingHintMessagingInboxPollSeconds,
      'messaging.inbox_page_size' => l10n.settingHintMessagingInboxPageSize,
      'booking.check_in_leeway_minutes' => l10n.settingHintBookingCheckInLeewayMinutes,
      'booking.check_in_reminder_lead_minutes' => l10n.settingHintBookingCheckInReminderLeadMinutes,
      'booking.check_in_reminder_lookahead_days' => l10n.settingHintBookingCheckInReminderLookaheadDays,
      'booking.walk_up_window_minutes' => l10n.settingHintBookingWalkUpWindowMinutes,
      'booking.walk_up_floor_minutes' => l10n.settingHintBookingWalkUpFloorMinutes,
      'booking.intent_ledger_cap' => l10n.settingHintBookingIntentLedgerCap,
      'billing.max_advance_days' => l10n.settingHintBillingMaxAdvanceDays,
      'directory.upcoming_window_days' => l10n.settingHintDirectoryUpcomingWindowDays,
      'presence.online_window_minutes' => l10n.settingHintPresenceOnlineWindowMinutes,
      'dunning.first_after_days' => l10n.settingHintDunningFirstAfterDays,
      'security.badge_lockout_failures' => l10n.settingHintSecurityBadgeLockoutFailures,
      'security.badge_lockout_minutes' => l10n.settingHintSecurityBadgeLockoutMinutes,
      'security.invitation_expiry_days' => l10n.settingHintSecurityInvitationExpiryDays,
      'mcp.confirmation_expiry_minutes' => l10n.settingHintMcpConfirmationExpiryMinutes,
      'mcp.probe_freshness_minutes' => l10n.settingHintMcpProbeFreshnessMinutes,
      'messaging.group_creation_per_hour' => l10n.settingHintMessagingGroupCreationPerHour,
      'messaging.message_requests_per_day' => l10n.settingHintMessagingMessageRequestsPerDay,
      _ => _rangeSettingHint(l10n, key),
    };

String? _rangeSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'readiness.recent_export_days' => l10n.settingHintReadinessRecentExportDays,
      'mcp.notice_read_retention_days' => l10n.settingHintMcpNoticeReadRetentionDays,
      'vat.vies_evidence_days' => l10n.settingHintVatViesEvidenceDays,
      'retention.us_years' => l10n.settingHintRetentionUsYears,
      'assets.valuation_max_rows' => l10n.settingHintAssetsValuationMaxRows,
      'bi.batch_max_requests' => l10n.settingHintBiBatchMaxRequests,
      'purchase.single_approval_below_units' => l10n.settingHintPurchaseSingleApproval,
      'purchase.payment_checker_from_units' => l10n.settingHintPurchasePaymentChecker, 'purchase.variance_tolerance_percent' => l10n.settingHintPurchaseVarianceTolerance, // #4968
      'purchase.supplier_lookup_timeout_seconds' => l10n.settingHintPurchaseSupplierLookupTimeoutSeconds,
      'purchase.supplier_lookup_per_minute' => l10n.settingHintPurchaseSupplierLookupPerMinute,
      'mcp.read_range_days' => l10n.settingHintMcpReadRangeDays,
      'calendar.range_days' => l10n.settingHintCalendarRangeDays,
      'kpi.capacity_range_days' => l10n.settingHintKpiCapacityRangeDays,
      'kpi.finance_range_months' => l10n.settingHintKpiFinanceRangeMonths,
      'personal.read_concurrency' => l10n.settingHintPersonalReadConcurrency,
      'personal.read_timeout_seconds' => l10n.settingHintPersonalReadTimeoutSeconds,
      'personal.reservation_page_size' => l10n.settingHintPersonalReservationPageSize,
      'personal.reservation_window_days' => l10n.settingHintPersonalReservationWindowDays,
      'personal.reservation_max_window_days' => l10n.settingHintPersonalReservationMaxWindowDays,
      'personal.message_directory_page_size' => l10n.settingHintPersonalMessageDirectoryPageSize,
      'personal.message_directory_query_length' => l10n.settingHintPersonalMessageDirectoryQueryLength,
      _ => _federationSettingHint(l10n, key),
    };

/// #2562/#2563 -- the identity freshness, the backchannel retention and answer wait.
String? _federationSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'identity.status_assertion_lifetime_seconds' => l10n.settingHintIdentityStatusAssertionLifetimeSeconds,
      'identity.status_reconcile_seconds' => l10n.settingHintIdentityStatusReconcileSeconds,
      'identity.clock_skew_seconds' => l10n.settingHintIdentityClockSkewSeconds,
      'federation.retention_hours' => l10n.settingHintFederationRetentionHours,
      'federation.answer_wait_seconds' => l10n.settingHintFederationAnswerWaitSeconds,
      'federation.fact_drain_batch' => l10n.settingHintFederationFactDrainBatch,
      _ => _biReportSettingHint(l10n, key),
    };

/// #2579 -- the bounds of a saved report.
String? _biReportSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'bi.batch_time_budget_ms' => l10n.settingHintBiBatchTimeBudgetMs,
      'bi.series_months' => l10n.settingHintBiSeriesMonths,
      'bi.series_quarters' => l10n.settingHintBiSeriesQuarters,
      'bi.series_years' => l10n.settingHintBiSeriesYears,
      'bi.report_max_pages' => l10n.settingHintBiReportMaxPages,
      'bi.report_max_visuals' => l10n.settingHintBiReportMaxVisuals,
      'bi.report_max_bytes' => l10n.settingHintBiReportMaxBytes,
      'bi.detail_page_size' => l10n.settingHintBiDetailPageSize,
      _ => _counterSettingHint(l10n, key),
    };

/// #4184 -- the counter receipt settings.
String? _counterSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'counter.fiscal_obligation' => l10n.settingHintCounterFiscalObligation,
      'counter.document_channel' => l10n.settingHintCounterDocumentChannel,
      'counter.layout_max_cells' => l10n.settingHintCounterLayoutMaxCells,
      'counter.max_discount_percent' => l10n.settingHintCounterMaxDiscount,
      'counter.terminal_pair_minutes' => l10n.settingHintCounterTerminalPairMinutes,
      'counter.terminal_pair_attempts' => l10n.settingHintCounterTerminalPairAttempts,
      'counter.terminal_operator_minutes' => l10n.settingHintCounterTerminalOperatorMinutes,
      'counter.layout_cashier_reorder' => l10n.settingHintCounterLayoutCashierReorder,
      'counter.customerless_sales' => l10n.settingHintCounterCustomerlessSales,
      'counter.blind_count' => l10n.settingHintCounterBlindCount,
      'counter.count_by_denomination' => l10n.settingHintCounterCountByDenomination,
      'counter.offline_max_minutes' => l10n.settingHintCounterOfflineMaxMinutes,
      'counter.offline_max_sales' => l10n.settingHintCounterOfflineMaxSales,
      'counter.offline_price_tolerance_percent' => l10n.settingHintCounterOfflinePriceTolerance,
      'counter.selling_place' => l10n.settingHintCounterSellingPlace, 'counter.tse_outage_cutoff_hours' => l10n.settingHintCounterTseOutageCutoffHours, 'counter.commissioning_mode' => l10n.settingHintCounterCommissioningMode, 'counter.fiscal_year_start_month' => l10n.settingHintCounterFiscalYearStartMonth, // #4932, #4929
      _ => tillCashSettingHint(l10n, key, (l, k) => takeOnSettingHint(l, k, _itemGroupSettingHint)),
    };

/// #4361 -- the defaults an item group falls back to.
String? _itemGroupSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'stock.group_default_tag_mode' => l10n.settingHintStockGroupDefaultTagMode,
      'stock.group_default_count_days' => l10n.settingHintStockGroupDefaultCountDays,
      'stock.price_rounding' => l10n.settingHintStockPriceRounding,
      'stock.tag_rebind_grace_days' => l10n.settingHintStockTagRebindGraceDays,
      'stock.repeated_scan' => l10n.settingHintStockRepeatedScan,
      'stock.invoice_sale_place' => l10n.settingHintStockInvoiceSalePlace,
      'stock.tag_read_max_tags' => l10n.settingHintStockTagReadMaxTags,
      'stock.tag_read_unit_as_quantity' => l10n.settingHintStockTagReadUnitAsQuantity,
      _ => _bankSettingHint(l10n, key),
    };

String? _bankSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'bank.import_max_bytes' => l10n.settingHintBankImportMaxBytes,
      'bank.import_max_lines' => l10n.settingHintBankImportMaxLines,
      'bank.match_window_days' => l10n.settingHintBankMatchWindowDays,
      'records.hosting_country' => l10n.settingHintRecordsHostingCountry,
      'records.invoice_originals_sweep' => l10n.settingHintRecordsInvoiceOriginalsSweep,
      'business.kind' => l10n.settingHintBusinessKind,
      'business.more_kinds' => l10n.settingHintBusinessMoreKinds,
      'records.cra_authorisation_reference' => l10n.settingHintRecordsCraReference,
      'security.badge_pin_min_length' => l10n.settingHintSecurityBadgePinMinLength,
      'security.badge_workspace_failure_limit' => l10n.settingHintSecurityBadgeWorkspaceFailureLimit,
      'security.badge_signin_where' => l10n.settingHintSecurityBadgeSigninWhere, 'kiosk.form_quiet_seconds' => l10n.settingHintKioskFormQuietSeconds, 'kiosk.form_answer_seconds' => l10n.settingHintKioskFormAnswerSeconds,
      'stock.allow_negative' => l10n.settingHintStockAllowNegative,
      'stock.address_separator' => l10n.settingHintStockAddressSeparator,
      'stock.cycle_count_high_value_minor' => l10n.settingHintStockCycleCountHighValueMinor,
      'stock.cycle_count_overdue_days' => l10n.settingHintStockCycleCountOverdueDays,
      'stock.expiry_horizon_days' => l10n.settingHintStockExpiryHorizonDays,
      'security.badge_identify_per_tag_limit' => l10n.settingHintSecurityBadgeIdentifyPerTagLimit,
      'security.badge_identify_per_source_limit' => l10n.settingHintSecurityBadgeIdentifyPerSourceLimit,
      'privacy.member_self_service' => l10n.settingHintPrivacyMemberSelfService,
      'purchase.item_cost_method' => l10n.settingHintPurchaseItemCostMethod,
      _ => fileLimitSettingHint(
          l10n, key, (l, k) => quoteSettingHint(l, k, (l2, k2) => clientRecordSettingHint(l2, k2, _shopSettingHint))),
    };

/// #2488 -- the map's tile server and the directory's geocoder.
String? _regionSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'directory.geocoder_url' => l10n.settingHintDirectoryGeocoderUrl,
      'directory.tile_url_template' => l10n.settingHintDirectoryTileUrlTemplate,
      'locale.default_currency' => l10n.settingHintLocaleDefaultCurrency,
      'locale.default_country' => l10n.settingHintLocaleDefaultCountry,
      'locale.default_locale' => l10n.settingHintLocaleDefaultLocale,
      'locale.default_week_start' => l10n.settingHintLocaleDefaultWeekStart,
      _ => serverRoomSettingHint(l10n, key, _paymentSettingHint),
    };

/// #4365 -- the shop's settings.
String? _shopSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'business.shop_type' => l10n.settingHintBusinessShopType,
      'stock.weighed_goods' => l10n.settingHintStockWeighedGoods,
      _ => _liveUpdateSettingHint(l10n, key),
    };

String? _liveUpdateSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'presence.resync_after_away_minutes' => l10n.settingHintPresenceResyncAfterAwayMinutes,
      'messaging.inbox_sweep_interval_seconds' => l10n.settingHintMessagingInboxSweepIntervalSeconds,
      _ => _sessionSettingHint(l10n, key),
    };

/// #3632 -- the booking rules of the sessions (1078).
String? _sessionSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'sessions.booking_opens_days' => l10n.settingHintSessionsBookingOpensDays,
      'sessions.booking_closes_minutes' => l10n.settingHintSessionsBookingClosesMinutes,
      'sessions.cancel_deadline_hours' => l10n.settingHintSessionsCancelDeadlineHours,
      'sessions.late_cancel_cost' => l10n.settingHintSessionsLateCancelCost,
      'sessions.no_show_cost' => l10n.settingHintSessionsNoShowCost,
      'sessions.check_in_opens_minutes' => l10n.settingHintSessionsCheckInOpensMinutes,
      'sessions.self_check_in_minutes' => l10n.settingHintSessionsSelfCheckInMinutes,
      'sessions.attendance_close_minutes' => l10n.settingHintSessionsAttendanceCloseMinutes,
      'sessions.max_places_per_person' => l10n.settingHintSessionsMaxPlacesPerPerson,
      'sessions.waiting_list' => l10n.settingHintSessionsWaitingList,
      'sessions.waiting_promote_until_minutes' => l10n.settingHintSessionsWaitingPromoteUntilMinutes,
      'sessions.offer_hold_minutes' => l10n.settingHintSessionsOfferHoldMinutes,
      'sessions.reminder_lead_minutes' => l10n.settingHintSessionsReminderLeadMinutes,
      'sessions.pass_ending_lead_days' => l10n.settingHintSessionsPassEndingLeadDays,
      'sessions.min_participants' => l10n.settingHintSessionsMinParticipants,
      'sessions.min_participants_check_hours' => l10n.settingHintSessionsMinParticipantsCheckHours,
      'menu.staff_first_activity' => l10n.settingHintMenuStaffFirstActivity, // #4620
      'menu.member_first_activity' => l10n.settingHintMenuMemberFirstActivity,
      _ => calendarSettingHint(l10n, key, _regionSettingHint),
    };

String settingGroupLabel(AppLocalizations l10n, String group) => switch (SettingGroup.fromWire(group)) {
      SettingGroup.dunning => l10n.settingGroupDunning,
      SettingGroup.security => l10n.settingGroupSecurity,
      SettingGroup.booking => l10n.settingGroupBooking, SettingGroup.calendar => l10n.settingGroupCalendar,
      SettingGroup.billing => l10n.settingGroupBilling,
      SettingGroup.directory => l10n.settingGroupDirectory,
      SettingGroup.presence => l10n.settingGroupPresence,
      SettingGroup.messaging => l10n.settingGroupMessaging,
      SettingGroup.readiness => l10n.settingGroupReadiness,
      SettingGroup.vat => l10n.settingGroupVat,
      SettingGroup.kpi => l10n.settingGroupKpi,
      SettingGroup.personal => l10n.settingGroupPersonal,
      SettingGroup.records => l10n.settingGroupRecords,
      SettingGroup.business => l10n.settingGroupBusiness,
      SettingGroup.region => l10n.settingGroupRegion,
      SettingGroup.compatibility => l10n.settingGroupCompatibility,
      SettingGroup.diagnostics => l10n.settingGroupDiagnostics,
      SettingGroup.unknown => group,
    };

/// The name of each unit a setting is counted in, in the number of its count; an unknown unit is shown as the server wrote it.
final Map<String, String Function(AppLocalizations, num count)> _unitLabels = {
  'seconds': (l, n) => l.settingUnitSeconds(n),
  'milliseconds': (l, _) => l.settingUnitMilliseconds, 'ms': (l, n) => l.settingUnitMs(n), // #4731 trace.timing_min_ms
  'minutes': (l, n) => l.settingUnitMinutes(n),
  'hours': (l, n) => l.settingUnitHours(n),
  'days': (l, n) => l.settingUnitDays(n),
  'months': (l, n) => l.settingUnitMonths(n),
  'quarters': (l, n) => l.settingUnitQuarters(n),
  'years': (l, n) => l.settingUnitYears(n),
  'currency units': (l, n) => l.settingUnitCurrencyUnits(n),
  'rows': (l, n) => l.settingUnitRows(n),
  'place code': (l, _) => l.settingUnitPlaceCode,
  'requests': (l, n) => l.settingUnitRequests(n),
  'attempts': (l, n) => l.settingUnitAttempts(n),
  'per hour': (l, _) => l.settingUnitPerHour,
  'per day': (l, _) => l.settingUnitPerDay,
  'entries': (l, n) => l.settingUnitEntries(n),
  'characters': (l, n) => l.settingUnitCharacters(n),
  'pages': (l, n) => l.settingUnitPages(n),
  'cards': (l, n) => l.settingUnitCards(n),
  'tags': (l, n) => l.settingUnitTags(n), 'visits': (l, n) => l.settingUnitVisits(n),
  'cells': (l, n) => l.settingUnitCells(n), 'spans': (l, n) => l.settingUnitSpans(n), // #4731 trace.timings_batch_max
  'bytes': (l, n) => l.settingUnitBytes(n), 'percent': (l, _) => l.settingUnitPercent, // #4968
  'url': (l, _) => l.settingUnitUrl,
  'url template': (l, _) => l.settingUnitUrlTemplate,
};

/// How [unit] reads behind the number [count] ("1 day", "14 days"); with no number to stand behind, as for several.
String settingUnitLabel(AppLocalizations l10n, String unit, [num? count]) => _unitLabels[unit]?.call(l10n, count ?? 2) ?? unit;

String settingProblemLabel(AppLocalizations l10n, SettingProblem p) => switch (p) {
      SettingProblem.notANumber => l10n.settingProblemNotANumber,
      SettingProblem.belowMin => l10n.settingProblemBelowMin,
      SettingProblem.aboveMax => l10n.settingProblemAboveMax,
      SettingProblem.belowFloor => l10n.settingProblemBelowFloor,
      SettingProblem.wrongType => l10n.settingProblemWrongType,
      SettingProblem.notAChoice => l10n.settingProblemNotAChoice,
      SettingProblem.notAnEndpoint => l10n.settingProblemNotAnEndpoint,
    };

String settingOriginLabel(AppLocalizations l10n, SettingOrigin o) => switch (o) {
      SettingOrigin.workspace => l10n.settingOriginWorkspace,
      SettingOrigin.platform => l10n.settingOriginPlatform,
      SettingOrigin.registryDefault => l10n.settingOriginDefault,
    };

/// "Between 1 and 365 days", "At least 1 day"... for a numeric definition.
String? settingRangeLabel(AppLocalizations l10n, SettingDefinition d) {
  if (d.type != SettingType.integer && d.type != SettingType.duration) return null;
  String unit(num bound) => settingUnitLabel(l10n, d.shownUnit, bound);
  final min = d.min, max = d.max;
  if (min != null && max != null) return l10n.settingRange('$min', '$max', unit(max));
  if (min != null) return l10n.settingMinOnly('$min', unit(min));
  if (max != null) return l10n.settingMaxOnly('$max', unit(max));
  return null;
}

/// The window to send a checkout again, per provider; how long a prepared e-invoice may wait for its dispatch before the
/// owner is told; how long an older app stays accepted and the channels the installation promises its apps on; the error
/// reports apps send to the installation.
String _paymentSettingLabel(AppLocalizations l10n, String key) => switch (key) {
      'payments.resend_window_mollie_minutes' => l10n.settingLabelPaymentsResendWindowMollieMinutes,
      'payments.resend_window_paypal_minutes' => l10n.settingLabelPaymentsResendWindowPaypalMinutes,
      'payments.resend_window_stripe_minutes' => l10n.settingLabelPaymentsResendWindowStripeMinutes,
      'einvoice.stuck_attempt_minutes' => l10n.settingLabelEinvoiceStuckAttemptMinutes,
      'apps.support_window_days' => l10n.settingLabelAppsSupportWindowDays,
      'apps.promises_web' => l10n.settingLabelAppsPromisesWeb,
      'apps.promises_android_play' => l10n.settingLabelAppsPromisesAndroidPlay,
      'apps.promises_android_fdroid' => l10n.settingLabelAppsPromisesAndroidFdroid,
      'apps.promises_ios' => l10n.settingLabelAppsPromisesIos,
      'apps.promises_macos' => l10n.settingLabelAppsPromisesMacos,
      'apps.promises_windows' => l10n.settingLabelAppsPromisesWindows,
      'trace.reports_per_hour' => l10n.settingLabelTraceReportsPerHour,
      'trace.report_max_bytes' => l10n.settingLabelTraceReportMaxBytes,
      'trace.report_retention_days' => l10n.settingLabelTraceReportRetentionDays,
      'trace.timings_per_hour' => l10n.settingLabelTraceTimingsPerHour, 'trace.timing_min_ms' => l10n.settingLabelTraceTimingMinMs,
      'trace.timings_retention_days' => l10n.settingLabelTraceTimingsRetentionDays,
      'trace.timings_batch_max' => l10n.settingLabelTraceTimingsBatchMax,
      _ => key,
    };

String? _paymentSettingHint(AppLocalizations l10n, String key) => switch (key) {
      'payments.resend_window_mollie_minutes' => l10n.settingHintPaymentsResendWindowMollieMinutes,
      'payments.resend_window_paypal_minutes' => l10n.settingHintPaymentsResendWindowPaypalMinutes,
      'payments.resend_window_stripe_minutes' => l10n.settingHintPaymentsResendWindowStripeMinutes,
      'einvoice.stuck_attempt_minutes' => l10n.settingHintEinvoiceStuckAttemptMinutes,
      'apps.support_window_days' => l10n.settingHintAppsSupportWindowDays,
      'apps.promises_web' || 'apps.promises_android_play' || 'apps.promises_android_fdroid' || 'apps.promises_ios' ||
          'apps.promises_macos' || 'apps.promises_windows' => l10n.settingHintAppsPromises,
      'trace.reports_per_hour' => l10n.settingHintTraceReportsPerHour,
      'trace.report_max_bytes' => l10n.settingHintTraceReportMaxBytes,
      'trace.report_retention_days' => l10n.settingHintTraceReportRetentionDays,
      'trace.timings_per_hour' => l10n.settingHintTraceTimingsPerHour, 'trace.timing_min_ms' => l10n.settingHintTraceTimingMinMs,
      'trace.timings_retention_days' => l10n.settingHintTraceTimingsRetentionDays,
      'trace.timings_batch_max' => l10n.settingHintTraceTimingsBatchMax,
      _ => null,
    };
