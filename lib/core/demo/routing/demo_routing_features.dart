// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the door of the Demo's space routing: the features' providers it overrides per space and the domain words
// those overrides read, exported once so every routing unit reaches the features through this one file.
export 'package:deskilo/features/calendar/providers/calendar_providers.dart';
export 'package:deskilo/features/events/providers/event_providers.dart';
export 'package:deskilo/features/me/providers/me_providers.dart'
    show
        BusinessWaiting,
        MyWaitingPort,
        OtherServersPart,
        OtherServersSide,
        OtherServersWaiting,
        linkedMeRepositoryProvider,
        meCalendarFeedRepositoryProvider,
        meCalendarRepositoryProvider,
        meFunctionsRepositoryProvider,
        meMeetingRepositoryProvider,
        meRepositoryProvider,
        myReservationsSourcesFromMe,
        mySessionsFromMe,
        myWaitingPortProvider,
        pendingAdmissionsFromMe,
        workspaceAccessRepositoryProvider,
        workspaceExportRepositoryProvider;
export 'package:deskilo/features/money/domain/hmrc_submission.dart';
export 'package:deskilo/features/money/domain/payment_term_profile.dart' show offeredDueOn, profileInForce;
export 'package:deskilo/features/money/providers/bank_statement_providers.dart';
export 'package:deskilo/features/money/providers/billing_customer_providers.dart'
    show
        InMemoryCustomerContacts,
        billingAccessRepositoryProvider,
        billingCustomerRepositoryProvider,
        billingPartyLinkRepositoryProvider,
        businessLinkRepositoryProvider,
        customerContactRepositoryProvider,
        linkedInvoiceRepositoryProvider,
        partyLinkRepositoryProvider,
        personalBillingAccessRepositoryProvider,
        supplierToldRepositoryProvider;
export 'package:deskilo/features/money/providers/counter_book_providers.dart';
export 'package:deskilo/features/money/providers/counter_hanging_providers.dart';
export 'package:deskilo/features/money/providers/credit_move_providers.dart';
export 'package:deskilo/features/money/providers/credit_providers.dart';
export 'package:deskilo/features/money/providers/guest_pass_providers.dart';
export 'package:deskilo/features/money/providers/hmrc_providers.dart';
export 'package:deskilo/features/money/providers/invoice_original_providers.dart';
export 'package:deskilo/features/money/providers/money_providers.dart';
export 'package:deskilo/features/money/providers/payment_term_profile_providers.dart'
    show documentPaymentTermProfilesProvider, paymentTermProfileRepositoryProvider;
export 'package:deskilo/features/money/providers/provider_fee_providers.dart';
export 'package:deskilo/features/money/providers/purchase_order_providers.dart';
export 'package:deskilo/features/money/providers/purchase_providers.dart';
export 'package:deskilo/features/money/providers/recorded_payments_providers.dart';
export 'package:deskilo/features/money/providers/settlement_review_providers.dart';
export 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
export 'package:deskilo/features/money/providers/supplier_providers.dart'
    show InMemorySupplierContacts, supplierContactRepositoryProvider, supplierRepositoryProvider;
export 'package:deskilo/features/money/providers/till_drawer_providers.dart';
export 'package:deskilo/features/money/providers/till_providers.dart';
export 'package:deskilo/features/money/providers/till_second_person_providers.dart';
export 'package:deskilo/features/plan/providers/accessory_providers.dart';
export 'package:deskilo/features/plan/providers/charging_station_providers.dart';
export 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
export 'package:deskilo/features/profile/providers/profile_providers.dart'
    show
        InMemoryPrivacyRecords,
        captureReaderNameFromProfile,
        memberProfileRepositoryProvider,
        myProfileProvider,
        privacyRecordRepositoryProvider,
        profileRepositoryProvider;
export 'package:deskilo/features/reservations/providers/reservation_providers.dart';
export 'package:deskilo/features/stock/providers/goods_to_count_providers.dart';
export 'package:deskilo/features/stock/providers/item_composition_providers.dart';
export 'package:deskilo/features/stock/providers/stock_providers.dart';
export 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
export 'package:deskilo/features/workspace/domain/member.dart';
export 'package:deskilo/features/workspace/domain/workspace_permission.dart';
export 'package:deskilo/features/workspace/providers/kpi_providers.dart';
export 'package:deskilo/features/workspace/providers/settings_providers.dart'
    show activeSettingsFromWorkspace, currentSettingsProvider, settingsSourceProvider;
export 'package:deskilo/features/workspace/providers/workspace_fields_providers.dart';
export 'package:deskilo/features/workspace/providers/workspace_providers.dart';
export 'package:deskilo/features/workspace/providers/workspace_roles_providers.dart';
