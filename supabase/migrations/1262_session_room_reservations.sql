-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row and the studio kind proposing it; one right; nine settings and nine nullable columns on
--  session_rooms overriding them; one new table; one event type and its validation policy; two commands and two reads;
--  a trigger on sessions; the free times and the timetable's run patched at one anchor each, the place guard and the
--  plan's class spans restated. An app of the last release plans and books as before while nobody reserves a room, and
--  meets a reserved room as a room whose place is booked, which it already says in words)
--
-- A practitioner reserves a room for a time.
--   * session_room_reservations: a room, a start and an end, and the purpose, asked and never worked out from how the
--     practitioner is engaged: for_business (the business's sessions), for_practitioner (their own work) or not_bookable
--     (cleaning, maintenance; no practitioner). The range is half-open and carries no buffers of its own.
--   * A reservation takes the room as a class does: no session (its buffers included), no other reservation and no
--     booking of the room's place overlaps it. The lock order of whoever writes is the place's locks, then the room's.
--   * Inside a reservation for the business its practitioner's own sessions and appointments are taken, when the whole
--     occupied time of the session lies within it. A reservation for the practitioner's own work takes the room and
--     nothing else: no session is given inside it, and the practitioner stays free elsewhere.
--   * reserve_session_room_once: a holder of reserveRooms reserves for themselves, within the rules of the room;
--     whoever manages the services reserves for any practitioner, blocks a room, and is not bound by the rules.
--   * The rules, per business (sessions.room_reserve_*) and overridden per room (session_rooms.reserve_*): whether the
--     room is open to own work and between which times, how far ahead, the notice, the shortest and longest time,
--     cancelling, and approval. The opening and its times bind own work only; the others bind both purposes.
--   * Approval is a validation domain of its own (session_room_reservation). The room is held while the request waits;
--     refused or unanswered, it is free again. No session is given inside a reservation that still waits.
--   * cancel_session_room_reservation_once: the practitioner until the hours set before the start, whoever manages the
--     services until the end. Refused while people are booked in a session inside it. Sessions inside that nobody has
--     booked stay on the timetable, holding the room themselves: a cancelled reservation never takes a class away.
--   * A weekly class that meets a reservation made before its session exists is skipped that week and reported, as it is
--     for a booking of the room's place.
--   * With the feature switched off nobody reserves; what is reserved still holds its room and can still be read and
--     cancelled, so switching it on again never finds a room taken twice.
--   * Every command takes a request id and answers it again unchanged; session_request_outcome reads a lost answer.
-- An assistant is refused both commands.
-- Refusals: DKN01 the feature is off or the right is missing; DKO10 a request id reused for another request; DKO15
-- (room_reserved) a session on a reserved room; DKK37 (place_room_reserved) a booking of a reserved room's place; DKO17
-- (reason: shape, room_unknown, practitioner_unknown, not_own, purpose, times, past, note, own_work_closed, hours,
-- too_early, too_late, too_short, too_long, room_taken; on cancelling unknown, not_live, over, cancel_closed,
-- people_booked), its detail carrying the values the words need.

-- ── 1. the feature and the right ────────────────────────────────────────────────────────────────────────────────────
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('sessionRoomReservations', 'sessions', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS
-- restates 1199
create or replace function public.role_permission_catalog()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select array[
    'manageRoles','manageMembers','manageValidation','workspaceSettings',
    'issueInvoices','viewFinances','manageDocuments','manageServices',
    'approveExpenses','viewNegotiations','manageNegotiations','paymentTermsEdit',
    'manageSites','manageBilling','manageReservations','operateKiosk','exportData',
    'designDocuments','viewPersonalData','manageIntegrations','manageConfiguration',
    'deployToProd','deployToDev','accessProd','viewAnalytics',
    'useMessages','makeReservations','viewCalendar','viewDirectory',
    'viewMyMoney','viewDocuments','managePurchases','recordOutgoingPayments',
    'manageLease','managePrivacy','viewStock','manageStock','approveStockAdjustments',
    'manageBillingCustomers','countStock','configureTill', 'overrideTillPrice', 'approveCounterDiscounts',
    'viewRoster', 'checkInSessions',
    'readClientRecords', 'writeClientRecords', 'recordClientConsent', 'administerClientRecords',
    'bookOwnAppointments', 'reserveRooms'];
$function$;
revoke execute on function public.role_permission_catalog() from public, anon;

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.workspace_roles[].permissions', '{"entity":"workspace_roles","type":"list","portability":"literal","absent":"inherit","key":"key","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms"],"process":"workspaceAccess"}'),
('workspace.feature_flags.sessionRoomReservations', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.sessions"],"process":"membershipCommerce"}'),
('workspace.role_permissions.admin', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms"],"process":"workspaceAccess"}'),
('workspace.role_permissions.co_owner', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms"],"process":"workspaceAccess"}'),
('workspace.role_permissions.member', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms"],"process":"workspaceAccess"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS
-- the builtin association template names every feature, sessionRoomReservations among them (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the money level's invoices step lists sessionRoomReservations (dart run tool/build_setup_steps.dart)
-- restates 1257
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments","oneTimeCustomers","sessionRequests","sessionRoomReservations"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- the studio kind proposes the room reservations with the sessions
update public.business_kinds
   set feature_profile = feature_profile || '{"sessionRoomReservations": true}'::jsonb
 where code = 'studio';

-- ── 2. the rules ────────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.room_reserve_own_work', 'bool', 'false'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room reservations', 'Whether practitioners may reserve rooms for their own work. A room may set its own.'),
('sessions.room_reserve_from_minute', 'int', '480'::jsonb, 0, 1439, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room reservations', 'From when a practitioner may reserve a room for their own work, in minutes after midnight in the time zone of the business. A room may set its own.'),
('sessions.room_reserve_until_minute', 'int', '1200'::jsonb, 1, 1440, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room reservations', 'Until when a practitioner may reserve a room for their own work, in minutes after midnight in the time zone of the business. A room may set its own.'),
('sessions.room_reserve_ahead_days', 'int', '60'::jsonb, 1, 730, 'days', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room reservations', 'How many days ahead a practitioner may reserve a room. A room may set its own.'),
('sessions.room_reserve_notice_minutes', 'int', '120'::jsonb, 0, 43200, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room reservations', 'How many minutes before it starts a practitioner reserves a room at the latest. A room may set its own.'),
('sessions.room_reserve_min_minutes', 'int', '30'::jsonb, 5, 1440, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room reservations', 'The shortest time a practitioner may reserve a room for. A room may set its own.'),
('sessions.room_reserve_max_minutes', 'int', '480'::jsonb, 5, 1440, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room reservations', 'The longest time a practitioner may reserve a room for. A room may set its own.'),
('sessions.room_reserve_cancel_hours', 'int', '24'::jsonb, 0, 720, 'hours', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room reservations', 'Until how many hours before the start a practitioner may cancel their own reservation; whoever manages the services cancels any. A room may set its own.'),
('sessions.room_reserve_approval', 'enum', '"none"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["none","own_work","always"]'::jsonb, 'room reservations', 'Which reservations made by practitioners wait for a validation: none; own_work = those for their own work; always = all of them. The room is held while one waits. A room may set its own.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- audience: all row readers (when a room may be reserved is as readable as its size)
alter table public.session_rooms
  add column if not exists reserve_own_work boolean,
  add column if not exists reserve_from_minute int check (reserve_from_minute between 0 and 1439),
  add column if not exists reserve_until_minute int check (reserve_until_minute between 1 and 1440),
  add column if not exists reserve_ahead_days int check (reserve_ahead_days between 1 and 730),
  add column if not exists reserve_notice_minutes int check (reserve_notice_minutes between 0 and 43200),
  add column if not exists reserve_min_minutes int check (reserve_min_minutes between 5 and 1440),
  add column if not exists reserve_max_minutes int check (reserve_max_minutes between 5 and 1440),
  add column if not exists reserve_cancel_hours int check (reserve_cancel_hours between 0 and 720),
  add column if not exists reserve_approval text check (reserve_approval in ('none', 'own_work', 'always'));
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that session_rooms has new columns
alter function public.system_columns_stamp() cost 100;

-- The rules room [p_room_id] is reserved under: its own where it sets one, else the business's.
create or replace function public.session_room_reserve_rules(p_workspace_id uuid, p_room_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'own_work', coalesce(to_jsonb(r.reserve_own_work), public.setting_value(p_workspace_id, 'sessions.room_reserve_own_work')),
    'from_minute', coalesce(to_jsonb(r.reserve_from_minute), public.setting_value(p_workspace_id, 'sessions.room_reserve_from_minute')),
    'until_minute', coalesce(to_jsonb(r.reserve_until_minute), public.setting_value(p_workspace_id, 'sessions.room_reserve_until_minute')),
    'ahead_days', coalesce(to_jsonb(r.reserve_ahead_days), public.setting_value(p_workspace_id, 'sessions.room_reserve_ahead_days')),
    'notice_minutes', coalesce(to_jsonb(r.reserve_notice_minutes), public.setting_value(p_workspace_id, 'sessions.room_reserve_notice_minutes')),
    'min_minutes', coalesce(to_jsonb(r.reserve_min_minutes), public.setting_value(p_workspace_id, 'sessions.room_reserve_min_minutes')),
    'max_minutes', coalesce(to_jsonb(r.reserve_max_minutes), public.setting_value(p_workspace_id, 'sessions.room_reserve_max_minutes')),
    'cancel_hours', coalesce(to_jsonb(r.reserve_cancel_hours), public.setting_value(p_workspace_id, 'sessions.room_reserve_cancel_hours')),
    'approval', coalesce(to_jsonb(r.reserve_approval), public.setting_value(p_workspace_id, 'sessions.room_reserve_approval')))
    from public.session_rooms r where r.workspace_id = p_workspace_id and r.id = p_room_id
$fn$;
revoke execute on function public.session_room_reserve_rules(uuid, uuid) from public, anon, authenticated;

-- ── 3. the reservations ─────────────────────────────────────────────────────────────────────────────────────────────
create table public.session_room_reservations (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  room_id uuid not null,
  -- whom the room is held for; nobody when it is not bookable
  practitioner_id uuid,
  purpose text not null check (purpose in ('for_business', 'for_practitioner', 'not_bookable')),
  -- requested waits for a validation and holds the room like reserved; the others hold nothing
  state text not null default 'reserved' check (state in ('requested', 'reserved', 'declined', 'lapsed', 'cancelled')),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  note text check (char_length(note) <= 200),
  -- the member who reserved, for themselves or for the practitioner
  reserved_by uuid,
  cancelled_at timestamptz,
  cancelled_by uuid,
  -- the validation it waits or waited for
  event_id uuid references public.events (id) on delete set null,
  check (starts_at < ends_at),
  check (ends_at - starts_at <= case when purpose = 'not_bookable' then interval '31 days' else interval '24 hours' end),
  check ((practitioner_id is null) = (purpose = 'not_bookable')),
  check ((state = 'cancelled') = (cancelled_at is not null)),
  unique (workspace_id, id),
  foreign key (workspace_id, room_id) references public.session_rooms (workspace_id, id),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id),
  foreign key (workspace_id, reserved_by) references public.members (workspace_id, id) on delete set null (reserved_by),
  foreign key (workspace_id, cancelled_by) references public.members (workspace_id, id) on delete set null (cancelled_by),
  constraint session_room_reservations_room_free exclude using gist
    (workspace_id with =, room_id with =, tstzrange(starts_at, ends_at, '[)') with &&) where (state in ('requested', 'reserved'))
);
select public.ensure_system_columns('session_room_reservations');
-- no direct writer: the two commands write
select public.ensure_table_guards('public.session_room_reservations', array['manageServices']);
create index session_room_reservations_practitioner on public.session_room_reservations (practitioner_id, starts_at);

alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check
    check (operation in ('book', 'cancel', 'check_in', 'attendance', 'late_check_in', 'walk_in', 'book_for_client',
                         'substitute', 'give_back', 'reassign', 'join_request', 'join_decide', 'join_withdraw',
                         'room_reserve', 'room_cancel'));

-- ── 4. one room, one use at a time ──────────────────────────────────────────────────────────────────────────────────
-- Whether a reservation keeps practitioner [p_practitioner_id] from giving a session in room [p_room_id] over the
-- occupied time [p_occupied]: any that meets it does, but one held for the business for them with the time inside it.
create or replace function public.session_room_held(
  p_workspace_id uuid, p_room_id uuid, p_practitioner_id uuid, p_occupied tstzrange)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from public.session_room_reservations x
     where x.workspace_id = p_workspace_id and x.room_id = p_room_id and x.state in ('requested', 'reserved')
       and tstzrange(x.starts_at, x.ends_at, '[)') && p_occupied
       and not (x.purpose = 'for_business' and x.state = 'reserved' and x.practitioner_id = p_practitioner_id
                and tstzrange(x.starts_at, x.ends_at, '[)') @> p_occupied))
$fn$;
revoke execute on function public.session_room_held(uuid, uuid, uuid, tstzrange) from public, anon, authenticated;

-- A session takes no room that a reservation holds against it. Only a session that newly takes its room or its time is
-- judged, so a substitute may take over a session already inside its teacher's reservation.
create or replace function public.session_room_reservation_guard()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_hit record;
begin
  if new.room_id is null or not public.session_state_occupies(new.state) then return new; end if;
  if tg_op = 'UPDATE' and old.room_id is not distinct from new.room_id and public.session_state_occupies(old.state)
     and old.occupied = new.occupied then
    return new;
  end if;
  -- shared: sessions exclude each other by their own constraint; only a reservation has to wait for them
  perform pg_advisory_xact_lock_shared(hashtextextended('session-room:' || new.room_id::text, 4353));
  if public.session_room_held(new.workspace_id, new.room_id, new.practitioner_id, new.occupied) then
    select x.starts_at, x.ends_at into v_hit
      from public.session_room_reservations x
     where x.workspace_id = new.workspace_id and x.room_id = new.room_id and x.state in ('requested', 'reserved')
       and tstzrange(x.starts_at, x.ends_at, '[)') && new.occupied
     order by x.starts_at
     limit 1;
    raise exception 'the room is reserved then' using errcode = 'DKO15', detail = 'room_reserved',
          hint = jsonb_build_object('starts_at', v_hit.starts_at, 'ends_at', v_hit.ends_at)::text;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_room_reservation_guard() from public, anon, authenticated;
-- named to fire after sessions_rules, which works out the occupied time, and after sessions_shared_room_guard, which
-- takes the place's locks: the same order as a reservation's
create trigger sessions_shared_room_reservation before insert or update on public.sessions
  for each row execute function public.session_room_reservation_guard();

-- What already holds room [p_room_id] over [p_span], the first in time: a class, an appointment, a reservation or a
-- booking of the room's place, with the time it holds; null when the room is free.
create or replace function public.session_room_hit(p_workspace_id uuid, p_room_id uuid, p_span tstzrange)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('by', h.by, 'starts_at', h.a, 'ends_at', h.z,
                            'from', to_char(h.a at time zone w.timezone, 'HH24:MI'),
                            'until', to_char(h.z at time zone w.timezone, 'HH24:MI'))
    from (
      select case when sv.offered_as = 'appointment' then 'appointment' else 'class' end as by,
             lower(s.occupied) as a, upper(s.occupied) as z
        from public.sessions s
        join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
       where s.workspace_id = p_workspace_id and s.room_id = p_room_id and public.session_state_occupies(s.state)
         and s.occupied && p_span
      union all
      select 'reservation', x.starts_at, x.ends_at
        from public.session_room_reservations x
       where x.workspace_id = p_workspace_id and x.room_id = p_room_id and x.state in ('requested', 'reserved')
         and tstzrange(x.starts_at, x.ends_at, '[)') && p_span
      union all
      select 'booking', b.starts_at, b.ends_at
        from public.session_rooms r
        join public.reservations b on b.workspace_id = r.workspace_id and b.status in ('reserved', 'checked_in')
         and tstzrange(b.starts_at, b.ends_at) && p_span
       where r.workspace_id = p_workspace_id and r.id = p_room_id and r.place_id is not null
         and public.places_meet(case when b.seat_id is not null then 'seat' when b.desk_id is not null then 'desk'
                                     when b.office_id is not null then 'office' else 'level' end,
                                coalesce(b.seat_id, b.desk_id, b.office_id, b.level_id), r.place_kind, r.place_id)) h
    join public.workspaces w on w.id = p_workspace_id
   order by h.a, h.by
   limit 1
$fn$;
revoke execute on function public.session_room_hit(uuid, uuid, tstzrange) from public, anon, authenticated;

-- A booking of a place refuses the time a class or a reservation holds a room on it, above or below it.
-- restates 1105
CREATE OR REPLACE FUNCTION public.reservation_shared_room_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare
  v_kind text;
  v_node uuid;
  c record;
  v_hit record;
begin
  if new.status not in ('reserved', 'checked_in') then return new; end if;
  v_kind := case when new.seat_id is not null then 'seat' when new.desk_id is not null then 'desk'
                 when new.office_id is not null then 'office' when new.level_id is not null then 'level' end;
  v_node := coalesce(new.seat_id, new.desk_id, new.office_id, new.level_id);
  if v_node is null then return new; end if;
  for c in select * from public.place_chain(v_kind, v_node) order by depth loop
    perform pg_advisory_xact_lock_shared(hashtextextended('room-place:' || c.id, 4690));
  end loop;
  select s.starts_at, coalesce(sv.name, '') as name into v_hit
    from public.sessions s
    join public.session_rooms rm on rm.id = s.room_id
    left join public.services sv on sv.id = s.service_id
   where s.workspace_id = new.workspace_id and public.session_state_occupies(s.state) and rm.place_id is not null
     and s.occupied && tstzrange(new.starts_at, new.ends_at)
     and public.places_meet(v_kind, v_node, rm.place_kind, rm.place_id)
   order by s.starts_at
   limit 1;
  if found then
    raise exception 'the place holds a class then' using errcode = 'DKK37', detail = 'place_holds_class',
          hint = jsonb_build_object('class', v_hit.name, 'starts_at', v_hit.starts_at)::text;
  end if;
  -- a practitioner's reservation, or a blocked room, holds the place as a class does
  select x.starts_at into v_hit
    from public.session_room_reservations x
    join public.session_rooms rm on rm.workspace_id = x.workspace_id and rm.id = x.room_id
   where x.workspace_id = new.workspace_id and x.state in ('requested', 'reserved') and rm.place_id is not null
     and tstzrange(x.starts_at, x.ends_at, '[)') && tstzrange(new.starts_at, new.ends_at)
     and public.places_meet(v_kind, v_node, rm.place_kind, rm.place_id)
   order by x.starts_at
   limit 1;
  if found then
    raise exception 'the room on this place is reserved then' using errcode = 'DKK37', detail = 'place_room_reserved',
          hint = jsonb_build_object('class', '', 'starts_at', v_hit.starts_at)::text;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.reservation_shared_room_guard() from public, anon, authenticated;

-- The spans a placed room is taken for, as the floor plan shows them to the members.
-- restates 1109
CREATE OR REPLACE FUNCTION public.place_class_spans(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(place_kind text, place_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone, title text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
begin
  if auth.uid() is null or not public.is_member_of(p_workspace_id) then
    raise exception 'the classes of a business are read by its members' using errcode = 'DKN01', detail = 'not_allowed';
  end if;
  if p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    raise exception 'a window of at most 62 days' using errcode = 'DKN01', detail = 'window';
  end if;
  return query
    select rm.place_kind, rm.place_id, lower(s.occupied), upper(s.occupied), coalesce(sv.name, '')
      from public.sessions s
      join public.session_rooms rm on rm.id = s.room_id
      left join public.services sv on sv.id = s.service_id
     where s.workspace_id = p_workspace_id and rm.place_id is not null
       and public.session_state_occupies(s.state)
       and s.occupied && tstzrange(p_from, p_to)
    union all
    -- a reserved room is taken like a class's, without saying whose it is
    select rm.place_kind, rm.place_id, x.starts_at, x.ends_at, ''::text
      from public.session_room_reservations x
      join public.session_rooms rm on rm.workspace_id = x.workspace_id and rm.id = x.room_id
     where x.workspace_id = p_workspace_id and rm.place_id is not null and x.state in ('requested', 'reserved')
       and tstzrange(x.starts_at, x.ends_at, '[)') && tstzrange(p_from, p_to)
     order by 3;
end;
$fn$;
revoke execute on function public.place_class_spans(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.place_class_spans(uuid, timestamptz, timestamptz) to authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  -- a free time needs a room no reservation keeps from this practitioner
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.session_free_times_core(uuid, uuid, uuid, date)'::regprocedure),
    $o$                                -- a shared room: no booking of its place, or of a place above or below it, meets the range
$o$,
    $n$                                and not public.session_room_held(p_workspace_id, r.id, p.id, v_occ)
                                -- a shared room: no booking of its place, or of a place above or below it, meets the range
$n$);
  if v_def is null then
    raise exception '1262: session_free_times_core anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- an occurrence that meets a reservation is skipped and reported by its own reason
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.session_generate(uuid, date, text)'::regprocedure),
    $o$            v_skipped := v_skipped || jsonb_build_object('date', v_on, 'reason', 'room_place_booked');
$o$,
    $n$            get stacked diagnostics v_detail = pg_exception_detail;
            v_skipped := v_skipped || jsonb_build_object('date', v_on, 'reason',
              case when v_detail = 'room_reserved' then 'room_reserved' else 'room_place_booked' end);
$n$);
  if v_def is null then
    raise exception '1262: session_generate anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── 5. the approval, a validation domain of its own ─────────────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal('session_room_reservation') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'session_room_reservation'));
    end if;
  end loop;
end
$types$;

-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('session_room_reservation', true, '{manageServices}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- the domain is never ungoverned: one validation by an owner or an administrator, seeded where a business has no rule
insert into public.validation_policies
  (workspace_id, event_type, required_count, admins_may_validate, owner_required, validator_scope, sequential)
select w.id, 'session_room_reservation', 1, true, false, 'admins', false
  from public.workspaces w
 where not exists (select 1 from public.validation_policies p
                    where p.workspace_id = w.id and p.event_type = 'session_room_reservation');

-- The decision applied: accepted, the reservation stands; refused or left unanswered, the room is free again. One its
-- practitioner cancelled meanwhile stays cancelled.
create or replace function public.session_room_reservation_decided()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.type <> 'session_room_reservation' or old.status <> 'pending' or new.status = 'pending' then
    return new;
  end if;
  update public.session_room_reservations
     set state = case new.status when 'confirmed' then 'reserved' when 'rejected' then 'declined' else 'lapsed' end
   where workspace_id = new.workspace_id and event_id = new.id and state = 'requested';
  return new;
end;
$fn$;
revoke execute on function public.session_room_reservation_decided() from public, anon, authenticated;
drop trigger if exists events_session_room_reservation on public.events;
create trigger events_session_room_reservation after update of status on public.events
  for each row execute function public.session_room_reservation_decided();

-- ── 6. reserving ────────────────────────────────────────────────────────────────────────────────────────────────────
-- Reserves room [p_room_id] from [p_starts_at] to [p_ends_at] for [p_purpose], held for practitioner
-- [p_practitioner_id] (none named: the caller's own practitioner). [p_note] at most 200 characters.
create or replace function public.reserve_session_room_once(
  p_workspace_id uuid, p_request_id uuid, p_room_id uuid, p_purpose text, p_starts_at timestamptz, p_ends_at timestamptz,
  p_practitioner_id uuid default null, p_note text default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_room public.session_rooms;
  v_practitioner uuid := p_practitioner_id;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_rules jsonb;
  v_zone text;
  v_day timestamp;
  v_minutes numeric;
  v_hit jsonb;
  v_waits boolean := false;
  v_event uuid;
  v_r public.session_room_reservations;
  c record;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  if p_request_id is null or p_purpose is null or p_purpose not in ('for_business', 'for_practitioner', 'not_bookable') then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a reservation has a request id and a known purpose');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_reserve',
    md5(concat_ws('|', auth.uid(), coalesce(p_room_id::text, ''), p_purpose, coalesce(extract(epoch from p_starts_at)::text, ''),
                  coalesce(extract(epoch from p_ends_at)::text, ''), coalesce(p_practitioner_id::text, ''), coalesce(v_note, ''))));
  if v_done is not null then
    return v_done;
  end if;

  select * into v_room from public.session_rooms r
   where r.workspace_id = p_workspace_id and r.id = p_room_id and r.retired_at is null;
  if v_room.id is null then
    perform public.refuse('DKO17', '{"reason": "room_unknown"}'::jsonb, 'no such room');
  end if;
  if p_purpose = 'not_bookable' then
    if not v_any or p_practitioner_id is not null then
      perform public.refuse('DKO17', '{"reason": "purpose"}'::jsonb, 'only whoever manages the services blocks a room, for nobody');
    end if;
  else
    if v_practitioner is null then
      select p.id into v_practitioner from public.session_practitioners p
       where p.workspace_id = p_workspace_id and p.member_id = v_me and p.retired_at is null;
    end if;
    if not v_any and not exists (select 1 from public.session_practitioners p
                                  where p.workspace_id = p_workspace_id and p.id = v_practitioner and p.member_id = v_me
                                    and p.retired_at is null) then
      perform public.refuse('DKO17', '{"reason": "not_own"}'::jsonb, 'a practitioner reserves a room for themselves only');
    end if;
    if not exists (select 1 from public.session_practitioners p
                    where p.workspace_id = p_workspace_id and p.id = v_practitioner and p.retired_at is null) then
      perform public.refuse('DKO17', '{"reason": "practitioner_unknown"}'::jsonb, 'no such practitioner');
    end if;
  end if;
  if char_length(v_note) > 200 then
    perform public.refuse('DKO17', '{"reason": "note", "max": 200}'::jsonb, 'the note is longer than 200 characters');
  end if;
  if p_starts_at is null or p_ends_at is null or p_starts_at >= p_ends_at
     or not isfinite(p_starts_at) or not isfinite(p_ends_at)
     or p_ends_at - p_starts_at > (case when p_purpose = 'not_bookable' then interval '31 days' else interval '24 hours' end) then
    perform public.refuse('DKO17', '{"reason": "times"}'::jsonb, 'a reservation ends after it starts, within a day');
  end if;
  -- a manager may still block a room that is under way
  if (case when v_any then p_ends_at else p_starts_at end) <= now() then
    perform public.refuse('DKO17', '{"reason": "past"}'::jsonb, 'this time has passed');
  end if;

  if not v_any then
    v_rules := public.session_room_reserve_rules(p_workspace_id, p_room_id);
    if p_purpose = 'for_practitioner' then
      if not (v_rules ->> 'own_work')::boolean then
        perform public.refuse('DKO17', '{"reason": "own_work_closed"}'::jsonb, 'this room is not open to own work');
      end if;
      select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
      v_day := date_trunc('day', p_starts_at at time zone v_zone);
      if (p_starts_at at time zone v_zone) < v_day + make_interval(mins => (v_rules ->> 'from_minute')::int)
         or (p_ends_at at time zone v_zone) > v_day + make_interval(mins => (v_rules ->> 'until_minute')::int) then
        perform public.refuse('DKO17', jsonb_build_object('reason', 'hours',
          'from', lpad(((v_rules ->> 'from_minute')::int / 60)::text, 2, '0') || ':' || lpad(((v_rules ->> 'from_minute')::int % 60)::text, 2, '0'),
          'until', lpad(((v_rules ->> 'until_minute')::int / 60)::text, 2, '0') || ':' || lpad(((v_rules ->> 'until_minute')::int % 60)::text, 2, '0')),
          'this room is reserved for own work between its times only');
      end if;
    end if;
    if p_starts_at < now() + make_interval(mins => (v_rules ->> 'notice_minutes')::int) then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'too_late', 'minutes', (v_rules ->> 'notice_minutes')::int),
        'this room is reserved earlier');
    end if;
    if p_starts_at > now() + make_interval(days => (v_rules ->> 'ahead_days')::int) then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'too_early', 'days', (v_rules ->> 'ahead_days')::int),
        'this room is not reserved that far ahead');
    end if;
    v_minutes := extract(epoch from p_ends_at - p_starts_at) / 60;
    if v_minutes < (v_rules ->> 'min_minutes')::int then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'too_short', 'minutes', (v_rules ->> 'min_minutes')::int),
        'this room is reserved for longer');
    end if;
    if v_minutes > (v_rules ->> 'max_minutes')::int then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'too_long', 'minutes', (v_rules ->> 'max_minutes')::int),
        'this room is reserved for a shorter time');
    end if;
    v_waits := v_rules ->> 'approval' = 'always'
               or (v_rules ->> 'approval' = 'own_work' and p_purpose = 'for_practitioner');
  end if;

  -- the place's locks top-down, then the room's: whoever takes the room or its place meanwhile waits, or is seen here
  if v_room.place_id is not null then
    for c in select * from public.place_chain(v_room.place_kind, v_room.place_id) order by depth loop
      perform pg_advisory_xact_lock(hashtextextended('room-place:' || c.id, 4690));
    end loop;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session-room:' || p_room_id::text, 4353));
  v_hit := public.session_room_hit(p_workspace_id, p_room_id, tstzrange(p_starts_at, p_ends_at, '[)'));
  if v_hit is not null then
    perform public.refuse('DKO17', '{"reason": "room_taken"}'::jsonb || v_hit, 'the room is taken then');
  end if;

  if v_waits then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'session_room_reservation', 'submitted', v_me, v_me,
            jsonb_strip_nulls(jsonb_build_object('room_id', v_room.id, 'room', v_room.name, 'purpose', p_purpose,
              'starts_at', p_starts_at, 'ends_at', p_ends_at, 'note', v_note, 'request_id', p_request_id)),
            'pending')
    returning id into v_event;
  end if;
  insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, state, starts_at, ends_at,
                                                note, reserved_by, event_id)
  values (p_workspace_id, p_room_id, v_practitioner, p_purpose, case when v_waits then 'requested' else 'reserved' end,
          p_starts_at, p_ends_at, v_note, v_me, v_event)
  returning * into v_r;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('reservation_id', v_r.id,
    'state', v_r.state, 'pending', v_waits, 'room_id', v_r.room_id, 'practitioner_id', v_r.practitioner_id,
    'purpose', v_r.purpose, 'starts_at', v_r.starts_at, 'ends_at', v_r.ends_at, 'replayed', false));
end;
$fn$;
revoke execute on function public.reserve_session_room_once(uuid, uuid, uuid, text, timestamptz, timestamptz, uuid, text) from public, anon;
grant execute on function public.reserve_session_room_once(uuid, uuid, uuid, text, timestamptz, timestamptz, uuid, text) to authenticated;

-- ── 7. cancelling ───────────────────────────────────────────────────────────────────────────────────────────────────
-- Cancels reservation [p_reservation_id]; the answer's `sessions_left` counts the sessions inside it that stay.
create or replace function public.cancel_session_room_reservation_once(
  p_workspace_id uuid, p_request_id uuid, p_reservation_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_r public.session_room_reservations;
  v_span tstzrange;
  v_hours int;
  v_people int;
  v_left int;
begin
  -- not asked of the feature itself: a room held from before it was switched off can still be freed
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'not allowed to cancel a room reservation');
  end if;
  select * into v_r from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_reservation_id;
  -- anyone but its practitioner and whoever manages the services is told there is no such reservation
  if p_request_id is null or v_r.id is null
     or not (v_any or exists (select 1 from public.session_practitioners p
                               where p.workspace_id = p_workspace_id and p.id = v_r.practitioner_id and p.member_id = v_me)) then
    perform public.refuse('DKO17', '{"reason": "unknown"}'::jsonb, 'no such reservation');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_cancel',
    md5(concat_ws('|', auth.uid(), p_reservation_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_span := tstzrange(v_r.starts_at, v_r.ends_at, '[)');
  -- the sessions first, as whoever books or moves one takes them, then the room; once no session can come in any more,
  -- the sessions again, for one that came in between
  perform 1 from public.sessions s
   where s.workspace_id = p_workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_span
   order by s.starts_at, s.id for update;
  perform pg_advisory_xact_lock(hashtextextended('session-room:' || v_r.room_id::text, 4353));
  perform 1 from public.sessions s
   where s.workspace_id = p_workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_span
   order by s.starts_at, s.id for update;
  select * into v_r from public.session_room_reservations x where x.id = v_r.id for update;
  if v_r.state not in ('requested', 'reserved') then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'not_live', 'state', v_r.state),
      'this reservation no longer holds the room');
  end if;
  if v_r.ends_at <= now() then
    perform public.refuse('DKO17', '{"reason": "over"}'::jsonb, 'this reservation is over');
  end if;
  -- one that still waits for its approval is withdrawn at any time
  if not v_any and v_r.state = 'reserved' then
    v_hours := (public.session_room_reserve_rules(p_workspace_id, v_r.room_id) ->> 'cancel_hours')::int;
    if now() > v_r.starts_at - make_interval(hours => v_hours) then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'cancel_closed', 'hours', v_hours),
        'it is too late to cancel this reservation');
    end if;
  end if;
  select count(distinct s.id)::int, count(b.id)::int into v_left, v_people
    from public.sessions s
    left join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
         and b.state in ('booked', 'held', 'offered', 'attended')
   where s.workspace_id = p_workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_span;
  if v_people > 0 then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'people_booked', 'people', v_people),
      'people are booked in a session of this reservation');
  end if;
  update public.session_room_reservations set state = 'cancelled', cancelled_at = now(), cancelled_by = v_me
   where id = v_r.id returning * into v_r;
  -- nobody decides on a reservation withdrawn
  update public.events set status = 'expired', decided_at = now() where id = v_r.event_id and status = 'pending';
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('reservation_id', v_r.id,
    'state', v_r.state, 'sessions_left', v_left, 'replayed', false));
end;
$fn$;
revoke execute on function public.cancel_session_room_reservation_once(uuid, uuid, uuid) from public, anon;
grant execute on function public.cancel_session_room_reservation_once(uuid, uuid, uuid) to authenticated;

-- ── 8. reading ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- The reservations holding a room of business [p_workspace_id] between [p_from] and [p_to], at most 62 days. Whoever
-- manages the services or reads the roster sees whom each is for; a practitioner sees that of their own ones, and of
-- the others only that the room is taken.
create or replace function public.session_room_reservations_v1(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_named boolean := v_any or public.has_permission(p_workspace_id, 'viewRoster');
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessions')
     or not (v_named or public.has_permission(p_workspace_id, 'reserveRooms')
             or exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id and p.member_id = v_me)) then
    perform public.refuse('DKN01', null, 'not allowed to read the room reservations');
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    perform public.refuse('DKO17', '{"reason": "times"}'::jsonb, 'a window of at most 62 days');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('reservation_id', x.id, 'room_id', x.room_id, 'room', r.name, 'state', x.state,
                                        'starts_at', x.starts_at, 'ends_at', x.ends_at, 'mine', o.mine)
             || case when v_named or o.mine then jsonb_build_object('purpose', x.purpose, 'practitioner_id', x.practitioner_id,
                                                                    'practitioner', p.display_name)
                else '{}'::jsonb end
             || case when v_any or o.mine then jsonb_build_object('note', x.note) else '{}'::jsonb end
             order by x.starts_at, r.name, x.id)
      from public.session_room_reservations x
      join public.session_rooms r on r.workspace_id = x.workspace_id and r.id = x.room_id
      left join public.session_practitioners p on p.workspace_id = x.workspace_id and p.id = x.practitioner_id
      cross join lateral (select coalesce(p.member_id = v_me, false) as mine) o
     where x.workspace_id = p_workspace_id and x.state in ('requested', 'reserved')
       and tstzrange(x.starts_at, x.ends_at, '[)') && tstzrange(p_from, p_to, '[)')), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_room_reservations_v1(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.session_room_reservations_v1(uuid, timestamptz, timestamptz) to authenticated;

-- What the caller may reserve in business [p_workspace_id]: whether for anyone, their own practitioner (null when they
-- are none), and each room in use with the rules it is reserved under.
create or replace function public.session_room_reserve_options_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  return jsonb_build_object(
    'for_anyone', v_any,
    'practitioner_id', (select p.id from public.session_practitioners p
                         where p.workspace_id = p_workspace_id and p.member_id = v_me and p.retired_at is null),
    'rooms', coalesce((select jsonb_agg(jsonb_build_object('room_id', r.id, 'name', r.name, 'kind', r.kind,
                                'capacity', r.capacity, 'rules', public.session_room_reserve_rules(p_workspace_id, r.id))
                                order by lower(r.name), r.id)
                         from public.session_rooms r
                        where r.workspace_id = p_workspace_id and r.retired_at is null), '[]'::jsonb));
end;
$fn$;
revoke execute on function public.session_room_reserve_options_v1(uuid) from public, anon;
grant execute on function public.session_room_reserve_options_v1(uuid) to authenticated;

-- a lost answer of either command is read again by whoever sent it
-- restates 1257
create or replace function public.session_request_outcome(p_workspace_id uuid, p_request_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select r.outcome || '{"replayed": true}'::jsonb from public.session_requests r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id
     and r.operation in ('join_request', 'join_decide', 'join_withdraw', 'room_reserve', 'room_cancel')
     and r.created_by_user = auth.uid() and r.outcome is not null
$fn$;
revoke execute on function public.session_request_outcome(uuid, uuid) from public, anon;
grant execute on function public.session_request_outcome(uuid, uuid) to authenticated;

-- ── 9. the exports ──────────────────────────────────────────────────────────────────────────────────────────────────
-- whole under the services' right; a person's own export reads the reservations they made
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_room_reservations', 'manageServices');
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('session_room_reservations', 'session_room_reservations', 'reserved_by', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1262);
