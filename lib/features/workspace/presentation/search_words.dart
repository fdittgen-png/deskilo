// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The everyday words of the search: what a person types who does not know the name of a setting or of a function
// ("unpaid", "cash up", "refund"). One text per entry, its words separated by commas, in the reader's language. They
// are searched and never shown.
import '../../../l10n/app_localizations.dart';
import '../domain/workspace_feature.dart';
import 'server_room_setting_words.dart';
import 'take_on_setting_words.dart';

/// The everyday words that lead to the setting [key], or null where its name and its hint are all there is.
String? settingWords(AppLocalizations l10n, String key) => switch (key) {
  'business.first_goal' => l10n.searchWordsSettingBusinessFirstGoal,
  'bank.card_days_offered' || 'bank.card_days_unpaid' => l10n.searchWordsSettingBankCardDaysUnpaid,
  'bank.meal_voucher_days_unpaid' || 'counter.meal_vouchers' => l10n.searchWordsSettingMealVouchers,
  'booking.check_in_leeway_minutes' => l10n.searchWordsSettingBookingCheckInLeewayMinutes,
  'calendar.hours' => l10n.searchWordsSettingCalendarHours,
  'calendar.weekdays' => l10n.searchWordsSettingCalendarWeekdays,
  'client_records.access_window_months' => l10n.searchWordsSettingClientRecordsAccessWindowMonths,
  'counter.blind_count' => l10n.searchWordsSettingCounterBlindCount,
  'counter.customerless_sales' => l10n.searchWordsSettingCounterCustomerlessSales,
  'counter.fiscal_year_start_month' => l10n.searchWordsSettingCounterFiscalYearStartMonth,
  'counter.max_discount_percent' => l10n.searchWordsSettingCounterMaxDiscountPercent,
  'counter.difference_second_person' || 'counter.difference_second_person_limit_minor' => l10n.searchWordsSettingCounterDifferenceSecondPerson,
  'counter.refund_second_person' || 'counter.refund_second_person_limit_minor' => l10n.searchWordsSettingCounterRefundSecondPerson,
  'counter.paid_out_limit_minor' => l10n.searchWordsSettingCounterPaidOutLimitMinor,
  'dunning.first_after_days' => l10n.searchWordsSettingDunningFirstAfterDays,
  'locale.default_currency' => l10n.searchWordsSettingLocaleDefaultCurrency,
  'menu.member_first_activity' => l10n.searchWordsSettingMenuMemberFirstActivity,
  'menu.staff_first_activity' => l10n.searchWordsSettingMenuStaffFirstActivity,
  'purchase.item_cost_method' => l10n.searchWordsSettingPurchaseItemCostMethod,
  'purchase.payment_checker_from_units' => l10n.searchWordsSettingPurchasePaymentCheckerFromUnits,
  'purchase.single_approval_below_units' => l10n.searchWordsSettingPurchaseSingleApprovalBelowUnits,
  'quotes.default_validity_days' => l10n.searchWordsSettingQuotesDefaultValidityDays,
  'quotes.max_validity_days' => l10n.searchWordsSettingQuotesMaxValidityDays,
  _ => serverRoomSettingWords(l10n, key, _settingWordsFromS),
};

/// The everyday words of the settings whose keys begin with the letter s, and of the files from another system.
String? _settingWordsFromS(AppLocalizations l10n, String key) => switch (key) {
  'sales.default_delivery_mode' => l10n.searchWordsSettingSalesDefaultDeliveryMode,
  'sales.delivery_charges' => l10n.searchWordsSettingSalesDeliveryCharges,
  'sales.max_order_discount_percent' => l10n.searchWordsSettingSalesMaxOrderDiscountPercent,
  'sales.open_orders_per_connection' => l10n.searchWordsSettingSalesOpenOrdersPerConnection,
  'sales.partial_delivery' => l10n.searchWordsSettingSalesPartialDelivery,
  'security.badge_lockout_failures' => l10n.searchWordsSettingSecurityBadgeLockoutFailures,
  'security.badge_pin_min_length' => l10n.searchWordsSettingSecurityBadgePinMinLength,
  'security.invitation_expiry_days' => l10n.searchWordsSettingSecurityInvitationExpiryDays,
  'sessions.appointment_deposit_percent' => l10n.searchWordsSettingSessionsAppointmentDepositPercent,
  'sessions.booking_opens_days' => l10n.searchWordsSettingSessionsBookingOpensDays,
  'sessions.cancel_deadline_hours' => l10n.searchWordsSettingSessionsCancelDeadlineHours,
  'sessions.fee_period' => l10n.searchWordsSettingSessionsFeePeriod,
  // the title of the card on which it is chosen
  'sessions.kept_deposit_treatment' => l10n.keptDepositTitle,
  'sessions.late_cancel_cost' => l10n.searchWordsSettingSessionsLateCancelCost,
  'sessions.no_show_cost' => l10n.searchWordsSettingSessionsNoShowCost,
  'sessions.reminder_lead_minutes' => l10n.searchWordsSettingSessionsReminderLeadMinutes,
  'sessions.self_check_in_minutes' => l10n.searchWordsSettingSessionsSelfCheckInMinutes,
  'sessions.waiting_list' => l10n.searchWordsSettingSessionsWaitingList,
  'stock.allow_negative' => l10n.searchWordsSettingStockAllowNegative,
  'stock.price_rounding' => l10n.searchWordsSettingStockPriceRounding,
  'project.member_time_review' => l10n.searchWordsSettingProjectMemberTimeReview,
  'stock.weighed_goods' => l10n.searchWordsSettingStockWeighedGoods,
  _ => _settingWordsOfProposals(l10n, key),
};

/// The everyday words of the settings that say up to where the app proposes or compares something by itself.
String? _settingWordsOfProposals(AppLocalizations l10n, String key) => switch (key) {
  'bank.payout_fee_percent' => l10n.searchWordsSettingBankPayoutFeePercent,
  'kpi.few_days' => l10n.searchWordsSettingKpiFewDays,
  _ => takeOnSettingWords(l10n, key),
};

/// The everyday words that lead to the function [f], or null where its name and its description are all there is.
String? featureWords(AppLocalizations l10n, WorkspaceFeature f) => switch (f) {
  WorkspaceFeature.accountingBook => l10n.searchWordsFunctionAccountingBook,
  WorkspaceFeature.accountingExportProfiles => l10n.searchWordsFunctionAccountingExportProfiles,
  WorkspaceFeature.badgeSignIn => l10n.searchWordsFunctionBadgeSignIn,
  WorkspaceFeature.bankImport => l10n.searchWordsFunctionBankImport,
  WorkspaceFeature.billingCustomers => l10n.searchWordsFunctionBillingCustomers,
  WorkspaceFeature.calendarFileExport => l10n.searchWordsFunctionCalendarFileExport,
  WorkspaceFeature.counterReceipts => l10n.searchWordsFunctionCounterReceipts,
  WorkspaceFeature.counterTillSessions => l10n.searchWordsFunctionCounterTillSessions,
  WorkspaceFeature.customRoles => l10n.searchWordsFunctionCustomRoles,
  WorkspaceFeature.deployments => l10n.searchWordsFunctionDeployments,
  WorkspaceFeature.customerItemCodes => l10n.searchWordsFunctionCustomerItemCodes,
  WorkspaceFeature.customerQuotes => l10n.searchWordsFunctionCustomerQuotes,
  WorkspaceFeature.dataTakeOn => l10n.searchWordsFunctionDataTakeOn,
  WorkspaceFeature.deliveryCharges => l10n.searchWordsFunctionDeliveryCharges,
  WorkspaceFeature.interWorkspaceOrders => l10n.searchWordsFunctionInterWorkspaceOrders,
  WorkspaceFeature.businessesOnOtherServers => l10n.searchWordsFunctionBusinessesOnOtherServers,
  WorkspaceFeature.documents => l10n.searchWordsFunctionDocuments,
  WorkspaceFeature.dunning => l10n.searchWordsFunctionDunning,
  _ => _featureWordsFromE(l10n, f),
};

/// The everyday words of the functions whose names begin with the letters e to o.
String? _featureWordsFromE(AppLocalizations l10n, WorkspaceFeature f) => switch (f) {
  WorkspaceFeature.einvoiceCustomerDelivery => l10n.searchWordsFunctionEinvoiceCustomerDelivery,
  WorkspaceFeature.environmentPairs => l10n.searchWordsFunctionEnvironmentPairs,
  WorkspaceFeature.employees => l10n.searchWordsFunctionEmployees,
  WorkspaceFeature.goodsDelivery => l10n.searchWordsFunctionGoodsDelivery,
  WorkspaceFeature.invoiceCreditNotes => l10n.searchWordsFunctionInvoiceCreditNotes,
  WorkspaceFeature.memberDataExport => l10n.searchWordsFunctionMemberDataExport,
  WorkspaceFeature.memberEnvironments => l10n.searchWordsFunctionMemberEnvironments,
  WorkspaceFeature.multiSite => l10n.searchWordsFunctionMultiSite,
  WorkspaceFeature.nfcBadges => l10n.searchWordsFunctionNfcBadges,
  WorkspaceFeature.onlinePayments => l10n.searchWordsFunctionOnlinePayments,
  _ => _featureWordsFromP(l10n, f),
};

/// The everyday words of the functions whose names begin with the letters p to r.
String? _featureWordsFromP(AppLocalizations l10n, WorkspaceFeature f) => switch (f) {
  WorkspaceFeature.parking => l10n.searchWordsFunctionParking,
  WorkspaceFeature.paymentReminders => l10n.searchWordsFunctionPaymentReminders,
  WorkspaceFeature.premisesLease => l10n.searchWordsFunctionPremisesLease,
  WorkspaceFeature.projectMilestones => l10n.searchWordsFunctionProjectMilestones,
  WorkspaceFeature.projectSchedule => l10n.searchWordsFunctionProjectSchedule,
  WorkspaceFeature.projectTime => l10n.searchWordsFunctionProjectTime,
  WorkspaceFeature.promotions => l10n.searchWordsFunctionPromotions,
  WorkspaceFeature.publicHolidays => l10n.searchWordsFunctionPublicHolidays,
  WorkspaceFeature.purchaseOrders => l10n.searchWordsFunctionPurchaseOrders,
  WorkspaceFeature.roleManagement => l10n.searchWordsFunctionRoleManagement,
  _ => _featureWordsFromS(l10n, f),
};

/// The everyday words of the functions whose names begin with the letters from s on.
String? _featureWordsFromS(AppLocalizations l10n, WorkspaceFeature f) => switch (f) {
  WorkspaceFeature.salesOrders => l10n.searchWordsFunctionSalesOrders,
  WorkspaceFeature.scheduledExpenses => l10n.searchWordsFunctionScheduledExpenses,
  WorkspaceFeature.sessionAppointments => l10n.searchWordsFunctionSessionAppointments,
  WorkspaceFeature.sessionPasses => l10n.searchWordsFunctionSessionPasses,
  WorkspaceFeature.standaloneInvoicing => l10n.searchWordsFunctionStandaloneInvoicing,
  WorkspaceFeature.sessionRoomHire => l10n.searchWordsFunctionSessionRoomHire,
  WorkspaceFeature.sessions => l10n.searchWordsFunctionSessions,
  WorkspaceFeature.spaceRental => l10n.searchWordsFunctionSpaceRental,
  WorkspaceFeature.stockManagement => l10n.searchWordsFunctionStockManagement,
  WorkspaceFeature.stockRecipes => l10n.searchWordsFunctionStockRecipes,
  WorkspaceFeature.stockReorder => l10n.searchWordsFunctionStockReorder,
  WorkspaceFeature.subscriptionInvoices => l10n.searchWordsFunctionSubscriptionInvoices,
  WorkspaceFeature.supplyExpenses => l10n.searchWordsFunctionSupplyExpenses,
  WorkspaceFeature.systemDate => l10n.searchWordsFunctionSystemDate,
  WorkspaceFeature.workingHours => l10n.searchWordsFunctionWorkingHours,
  WorkspaceFeature.workspaceBranding => l10n.searchWordsFunctionWorkspaceBranding,
  _ => null,
};
