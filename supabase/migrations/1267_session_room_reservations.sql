-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row and the studio kind proposing it; one right; nine settings and nine nullable columns on
--  session_rooms overriding them; one new table; one event type and its validation policy; three commands, two reads and
--  one assistant operation; a trigger on sessions; session_room_taken, which no app calls, with two more arguments; the
--  free times and the timetable's run patched at one anchor each, the place guard, the plan's class spans and the list of
--  bookings that meet a room restated.
--  An app of the last release plans and books as before while nobody reserves a room, and meets a reserved room as a
--  room whose place is booked, which it already says in words)
--
-- A practitioner reserves a room for a time, or the business does for anyone, and nothing else takes the room then.
--   * session_room_reservations: a room, a start and an end, buffers of its own, and the purpose, asked and never worked
--     out from how the practitioner is engaged: business (the business's sessions), own_work (their own) or not_bookable
--     (cleaning, maintenance; no practitioner). The time held is half-open and includes the buffers.
--   * What takes a room is answered in one place: session_room_takers names it, session_room_taken says yes or no from
--     it. A session, a reservation and a booking of the room's place all count.
--   * Inside a reservation for the business its practitioner's own sessions and appointments are taken; two of them still
--     exclude each other. One for own work admits no session, one not bookable neither, and the practitioner stays free
--     elsewhere: a reservation takes the room and nothing else.
--   * reserve_session_room_once: a holder of reserveRooms reserves for themselves, within the rules of the room;
--     whoever manages the services reserves for any practitioner, blocks a room, and is not bound by the rules.
--     move_session_room_reservation_v1 moves one by the same rules, cancel_session_room_reservation_v1 cancels it.
--   * The rules, per business (sessions.room_reserve_*) and overridden per room (session_rooms.reserve_*): whether the
--     room is open to own work and between which times, how far ahead, the notice, the shortest and longest time,
--     cancelling, and approval. The opening and its times bind own work only; the others bind both purposes.
--   * Approval is a validation domain of its own (session_room_reservation). The room is held while the request waits;
--     refused or unanswered, the reservation is cancelled with that as its reason and the room is free again. No session
--     is given inside a reservation that still waits. Whoever asks, by reserving or by moving, does not decide; whom the
--     room is for reads the decision.
--   * Moving and cancelling are refused while people are booked in a session inside, and say how many. Sessions inside
--     that nobody has booked stay on the timetable, holding the room themselves: nothing cascades.
--   * A weekly class that meets a reservation made before its session exists is skipped that week and reported, as it is
--     for a booking of the room's place.
--   * With the feature switched off nobody reserves; what is reserved still holds its room and can still be read and
--     cancelled, so switching it on again never finds a room taken twice.
--   * Every command takes a request id and answers it again unchanged; session_request_outcome reads a lost answer.
-- Who comes first is decided by one lock per place and room: whoever writes takes the place's locks, then the room's.
-- An assistant's token is refused the three commands. Its operation reserve_room reserves for the connected person only,
-- after they confirmed it in the app, through the same function as the app.
-- Refusals: DKN01 the feature is off or the right is missing; DKO10 a request id reused for another request; DKO15
-- (room_reserved) a session on a reserved room; DKK37 (place_room_reserved) a booking of a reserved room's place; DKO17
-- (reason: shape, room_unknown, practitioner_unknown, not_own, purpose, times, past, note, own_work_closed, hours,
-- too_early, too_late, too_short, too_long, room_taken; on moving and cancelling also unknown, not_live, over,
-- cancel_closed, people_booked), its detail carrying the values the words need.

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
  purpose text not null check (purpose in ('business', 'own_work', 'not_bookable')),
  -- requested waits for a validation and holds the room like reserved; cancelled holds nothing
  state text not null default 'reserved' check (state in ('requested', 'reserved', 'cancelled')),
  -- why it is cancelled: by a person, or by a validation refused or left unanswered
  state_reason text check (state_reason in ('cancelled', 'declined', 'lapsed')),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  buffer_before_minutes int not null default 0 check (buffer_before_minutes between 0 and 240),
  buffer_after_minutes int not null default 0 check (buffer_after_minutes between 0 and 240),
  -- the time the room is held, buffers included; written by the commands, checked here
  occupied tstzrange not null,
  note text check (char_length(note) <= 200),
  -- the member who reserved, for themselves or for the practitioner
  reserved_by uuid,
  cancelled_at timestamptz,
  cancelled_by uuid,
  -- the validation it waits or waited for
  event_id uuid references public.events (id) on delete set null,
  check (starts_at < ends_at),
  check (ends_at - starts_at <= case when purpose = 'not_bookable' then make_interval(days => 31) else make_interval(hours => 24) end),
  check (occupied = tstzrange(starts_at - make_interval(mins => buffer_before_minutes),
                              ends_at + make_interval(mins => buffer_after_minutes), '[)')),
  check ((practitioner_id is null) = (purpose = 'not_bookable')),
  check ((state = 'cancelled') = (cancelled_at is not null) and (state = 'cancelled') = (state_reason is not null)),
  unique (workspace_id, id),
  foreign key (workspace_id, room_id) references public.session_rooms (workspace_id, id),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id),
  foreign key (workspace_id, reserved_by) references public.members (workspace_id, id) on delete set null (reserved_by),
  foreign key (workspace_id, cancelled_by) references public.members (workspace_id, id) on delete set null (cancelled_by),
  constraint session_room_reservations_room_free exclude using gist
    (workspace_id with =, room_id with =, occupied with &&) where (state in ('requested', 'reserved'))
);
select public.ensure_system_columns('session_room_reservations');
-- no direct writer: the three commands write
select public.ensure_table_guards('public.session_room_reservations', array['manageServices']);
create index session_room_reservations_practitioner on public.session_room_reservations (practitioner_id, starts_at);
create index session_room_reservations_event on public.session_room_reservations (event_id) where event_id is not null;

alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check
    check (operation in ('book', 'cancel', 'check_in', 'attendance', 'late_check_in', 'walk_in', 'book_for_client',
                         'substitute', 'give_back', 'reassign', 'join_request', 'join_decide', 'join_withdraw',
                         'room_reserve', 'room_move', 'room_cancel'));

-- ── 4. one room, one use at a time ──────────────────────────────────────────────────────────────────────────────────
-- Everything that holds room [p_room_id] over [p_span], with its kind (class, appointment, reservation, booking) and the
-- time it holds: the sessions in it, buffers included; its reservations; and, for a room members can also book as a
-- place, the bookings of that place or of one above or below it. [p_except] is the session or the reservation being
-- written, which never stands in its own way. [p_practitioner_id] asks for a session of that practitioner taking
-- [p_time] without its buffers (none given: the whole span): a reservation held for the business for them does not stand
-- in its way when that time lies within it. It reads every booking, also those the person asking may not see, so no
-- client calls it.
create or replace function public.session_room_takers(
  p_workspace_id uuid, p_room_id uuid, p_span tstzrange, p_except uuid default null, p_practitioner_id uuid default null,
  p_time tstzrange default null)
returns table (kind text, starts_at timestamptz, ends_at timestamptz)
language sql stable security definer set search_path = public as $fn$
  select case when sv.offered_as = 'appointment' then 'appointment' else 'class' end, lower(s.occupied), upper(s.occupied)
    from public.sessions s
    left join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where s.workspace_id = p_workspace_id and s.room_id = p_room_id and s.id is distinct from p_except
     and public.session_state_occupies(s.state) and s.occupied && p_span
  union all
  select 'reservation', lower(x.occupied), upper(x.occupied)
    from public.session_room_reservations x
   where x.workspace_id = p_workspace_id and x.room_id = p_room_id and x.id is distinct from p_except
     and x.state in ('requested', 'reserved') and x.occupied && p_span
     -- one that still waits for its approval admits nothing yet
     and not (x.purpose = 'business' and x.state = 'reserved' and x.practitioner_id is not distinct from p_practitioner_id
              and tstzrange(x.starts_at, x.ends_at, '[)') @> coalesce(p_time, p_span))
  union all
  select 'booking', b.starts_at, b.ends_at
    from public.session_rooms r
    join public.reservations b on b.workspace_id = r.workspace_id
   where r.workspace_id = p_workspace_id and r.id = p_room_id and r.place_id is not null
     and b.status in ('reserved', 'checked_in') and tstzrange(b.starts_at, b.ends_at) && p_span
     and public.places_meet(case when b.seat_id is not null then 'seat' when b.desk_id is not null then 'desk'
                                 when b.office_id is not null then 'office' else 'level' end,
                            coalesce(b.seat_id, b.desk_id, b.office_id, b.level_id), r.place_kind, r.place_id)
$fn$;
revoke execute on function public.session_room_takers(uuid, uuid, tstzrange, uuid, uuid, tstzrange) from public, anon, authenticated;

-- Whether [p_room_id] is held over [p_span]: the one answer to "is this room taken", read from what session_room_takers
-- names, with the same arguments.
drop function if exists public.session_room_taken(uuid, uuid, tstzrange, uuid);
-- restates 1263
create or replace function public.session_room_taken(
  p_workspace_id uuid, p_room_id uuid, p_span tstzrange, p_except uuid default null, p_practitioner_id uuid default null,
  p_time tstzrange default null)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.session_room_takers(p_workspace_id, p_room_id, p_span, p_except, p_practitioner_id, p_time))
$fn$;
revoke execute on function public.session_room_taken(uuid, uuid, tstzrange, uuid, uuid, tstzrange) from public, anon, authenticated;

-- Takes the locks of rooms [p_room_ids]: those of the places they stand on, top-down, then the rooms' own. Whoever wants
-- one of the rooms or its place meanwhile waits, or is seen by the one who holds them. Several rooms are locked in one
-- fixed order, so two moves in opposite directions never wait for each other.
create or replace function public.session_room_lock(p_workspace_id uuid, p_room_ids uuid[])
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  c record;
begin
  for c in
    select distinct h.depth, h.id
      from public.session_rooms r
      cross join lateral public.place_chain(r.place_kind, r.place_id) h
     where r.workspace_id = p_workspace_id and r.id = any (p_room_ids) and r.place_id is not null
     order by h.depth, h.id
  loop
    -- the lock session_shared_room_guard and reservation_shared_room_guard take
    perform pg_advisory_xact_lock(hashtextextended('room-place:' || c.id, 4690));
  end loop;
  for c in select distinct i as id from unnest(p_room_ids) i where i is not null order by i loop
    perform pg_advisory_xact_lock(hashtextextended('session-room:' || c.id, 4353));
  end loop;
end;
$fn$;
revoke execute on function public.session_room_lock(uuid, uuid[]) from public, anon, authenticated;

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
  -- only the reservations are refused here: another session and a booking of the place have their own refusals
  select t.starts_at, t.ends_at into v_hit
    from public.session_room_takers(new.workspace_id, new.room_id, new.occupied, new.id, new.practitioner_id,
                                    tstzrange(new.starts_at, new.ends_at, '[)')) t
   where t.kind = 'reservation'
   order by t.starts_at
   limit 1;
  if found then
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
  select lower(x.occupied) as starts_at into v_hit
    from public.session_room_reservations x
    join public.session_rooms rm on rm.workspace_id = x.workspace_id and rm.id = x.room_id
   where x.workspace_id = new.workspace_id and x.state in ('requested', 'reserved') and rm.place_id is not null
     and x.occupied && tstzrange(new.starts_at, new.ends_at)
     and public.places_meet(v_kind, v_node, rm.place_kind, rm.place_id)
   order by lower(x.occupied)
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
    select rm.place_kind, rm.place_id, lower(x.occupied), upper(x.occupied), ''::text
      from public.session_room_reservations x
      join public.session_rooms rm on rm.workspace_id = x.workspace_id and rm.id = x.room_id
     where x.workspace_id = p_workspace_id and rm.place_id is not null and x.state in ('requested', 'reserved')
       and x.occupied && tstzrange(p_from, p_to)
     order by 3;
end;
$fn$;
revoke execute on function public.place_class_spans(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.place_class_spans(uuid, timestamptz, timestamptz) to authenticated;

-- The bookings of room [p_room_id]'s place that meet its planned classes or its reservations: what the business still
-- settles once the room is given its place. A clash with a reservation names no class and no session.
-- restates 1117
CREATE OR REPLACE FUNCTION public.session_room_place_clashes_v1(p_workspace_id uuid, p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare
  v_kind text;
  v_place uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'reading the room''s clashes is not allowed');
  end if;
  select r.place_kind, r.place_id into v_kind, v_place
    from public.session_rooms r where r.workspace_id = p_workspace_id and r.id = p_room_id;
  if v_place is null then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'reservation_id', r.id, 'member_id', r.member_id,
             'person', coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
             'place_kind', k.kind, 'place_id', k.id,
             'place', coalesce((select x.name from public.seats x where k.kind = 'seat' and x.id = k.id),
                               (select x.name from public.desks x where k.kind = 'desk' and x.id = k.id),
                               (select x.name from public.offices x where k.kind = 'office' and x.id = k.id),
                               (select x.name from public.levels x where k.kind = 'level' and x.id = k.id), ''),
             'starts_at', r.starts_at, 'ends_at', r.ends_at,
             'session_id', h.session_id, 'class', h.name, 'class_starts_at', h.starts_at)
           order by r.starts_at, h.starts_at, r.id, h.session_id)
      from (select s.id as session_id, coalesce(sv.name, '') as name, s.starts_at, s.occupied
              from public.sessions s
              left join public.services sv on sv.id = s.service_id
             where s.workspace_id = p_workspace_id and s.room_id = p_room_id and public.session_state_occupies(s.state)
            union all
            select null::uuid, '', x.starts_at, x.occupied
              from public.session_room_reservations x
             where x.workspace_id = p_workspace_id and x.room_id = p_room_id and x.state in ('requested', 'reserved')) h
      join public.reservations r on r.workspace_id = p_workspace_id
      cross join lateral (
        select case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                    when r.office_id is not null then 'office' else 'level' end as kind,
               coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id) as id) k
      left join public.members m on m.id = r.member_id
     where r.status in ('reserved', 'checked_in') and tstzrange(r.starts_at, r.ends_at) && h.occupied
       and k.id is not null and public.places_meet(k.kind, k.id, v_kind, v_place)
       and public.reservation_place_visible(p_workspace_id, r.member_id, r.seat_id, r.desk_id, r.office_id, r.level_id,
                                            r.removed_place_hidden)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_room_place_clashes_v1(uuid, uuid) from public, anon;
grant execute on function public.session_room_place_clashes_v1(uuid, uuid) to authenticated;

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
    $o$                                and not public.session_room_taken(p_workspace_id, r.id, v_occ)$o$,
    $n$                                and not public.session_room_taken(p_workspace_id, r.id, v_occ, null, p.id,
                                                                     tstzrange(w.instant, v_end, '[)'))$n$);
  if v_def is null then
    raise exception 'session_free_times_core anchor is not found exactly once' using errcode = 'P0001';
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
    raise exception 'session_generate anchor is not found exactly once' using errcode = 'P0001';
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

-- The decision applied: accepted, the reservation stands; refused or left unanswered, it is cancelled with that as its
-- reason and the room is free again. One its practitioner cancelled or moved meanwhile stays as they left it.
create or replace function public.session_room_reservation_decided()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.type <> 'session_room_reservation' or old.status <> 'pending' or new.status = 'pending' then
    return new;
  end if;
  update public.session_room_reservations
     set state = case when new.status = 'confirmed' then 'reserved' else 'cancelled' end,
         state_reason = case new.status when 'confirmed' then null when 'rejected' then 'declined' else 'lapsed' end,
         cancelled_at = case when new.status = 'confirmed' then null else now() end
   where workspace_id = new.workspace_id and event_id = new.id and state = 'requested';
  return new;
end;
$fn$;
revoke execute on function public.session_room_reservation_decided() from public, anon, authenticated;
drop trigger if exists events_session_room_reservation on public.events;
create trigger events_session_room_reservation after update of status on public.events
  for each row execute function public.session_room_reservation_decided();

-- ── 6. reserving ────────────────────────────────────────────────────────────────────────────────────────────────────
-- Refuses a time that breaks a rule, with the values its words need, and answers whether the reservation then waits for
-- an approval. [p_any] is whoever manages the services: only the shape of the time binds them. The room's hours and its
-- longest time are judged with the buffers, so that nobody holds a room longer by calling a part of the time a buffer.
create or replace function public.session_room_reservation_check(
  p_workspace_id uuid, p_room_id uuid, p_purpose text, p_starts_at timestamptz, p_ends_at timestamptz, p_occupied tstzrange,
  p_any boolean)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
declare
  v_rules jsonb;
  v_zone text;
  v_from timestamp;
  v_until timestamp;
  v_day timestamp;
  v_minutes numeric;
begin
  -- a manager may still block a room that is under way
  if (case when p_any then p_ends_at else p_starts_at end) <= now() then
    perform public.refuse('DKO17', '{"reason": "past"}'::jsonb, 'this time has passed');
  end if;
  if p_any then
    return false;
  end if;
  v_rules := public.session_room_reserve_rules(p_workspace_id, p_room_id);
  if p_purpose = 'own_work' then
    if not (v_rules ->> 'own_work')::boolean then
      perform public.refuse('DKO17', '{"reason": "own_work_closed"}'::jsonb, 'this room is not open to own work');
    end if;
    -- on the business's clock, so the hours mean the same on the days the clocks change
    select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
    v_from := lower(p_occupied) at time zone v_zone;
    v_until := upper(p_occupied) at time zone v_zone;
    v_day := date_trunc('day', v_from);
    if v_from < v_day + make_interval(mins => (v_rules ->> 'from_minute')::int)
       or v_until > v_day + make_interval(mins => (v_rules ->> 'until_minute')::int) then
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
  -- the time that passes, not the difference of two wall times
  v_minutes := extract(epoch from p_ends_at - p_starts_at) / 60;
  if v_minutes < (v_rules ->> 'min_minutes')::int then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'too_short', 'minutes', (v_rules ->> 'min_minutes')::int),
      'this room is reserved for longer');
  end if;
  v_minutes := extract(epoch from upper(p_occupied) - lower(p_occupied)) / 60;
  if v_minutes > (v_rules ->> 'max_minutes')::int then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'too_long', 'minutes', (v_rules ->> 'max_minutes')::int),
      'this room is reserved for a shorter time');
  end if;
  return v_rules ->> 'approval' = 'always' or (v_rules ->> 'approval' = 'own_work' and p_purpose = 'own_work');
end;
$fn$;
revoke execute on function public.session_room_reservation_check(uuid, uuid, text, timestamptz, timestamptz, tstzrange, boolean) from public, anon, authenticated;

-- The time a reservation from [p_starts_at] to [p_ends_at] holds its room, buffers included; a time that is none, or too
-- long for its purpose, is refused.
create or replace function public.session_room_reservation_span(
  p_purpose text, p_starts_at timestamptz, p_ends_at timestamptz, p_buffer_before int, p_buffer_after int)
returns tstzrange language plpgsql stable security definer set search_path = public as $fn$
begin
  if p_starts_at is null or p_ends_at is null or p_starts_at >= p_ends_at
     or not isfinite(p_starts_at) or not isfinite(p_ends_at)
     or p_ends_at - p_starts_at > (case when p_purpose = 'not_bookable' then make_interval(days => 31) else make_interval(hours => 24) end) then
    perform public.refuse('DKO17', '{"reason": "times"}'::jsonb, 'a reservation ends after it starts, within a day');
  end if;
  if p_buffer_before is null or p_buffer_after is null or p_buffer_before not between 0 and 240
     or p_buffer_after not between 0 and 240 then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a buffer lasts at most 240 minutes');
  end if;
  return tstzrange(p_starts_at - make_interval(mins => p_buffer_before), p_ends_at + make_interval(mins => p_buffer_after), '[)');
end;
$fn$;
revoke execute on function public.session_room_reservation_span(text, timestamptz, timestamptz, int, int) from public, anon, authenticated;

-- Refuses a room that is taken over [p_occupied], naming what takes it first and from when to when. Called under the
-- room's lock; [p_except] is the reservation being moved.
create or replace function public.session_room_reservation_free(
  p_workspace_id uuid, p_room_id uuid, p_occupied tstzrange, p_except uuid)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_hit jsonb;
begin
  if not public.session_room_taken(p_workspace_id, p_room_id, p_occupied, p_except) then
    return;
  end if;
  select jsonb_build_object('reason', 'room_taken', 'by', t.kind, 'starts_at', t.starts_at, 'ends_at', t.ends_at,
                            'from', to_char(t.starts_at at time zone w.timezone, 'HH24:MI'),
                            'until', to_char(t.ends_at at time zone w.timezone, 'HH24:MI'))
    into v_hit
    from public.session_room_takers(p_workspace_id, p_room_id, p_occupied, p_except) t
    join public.workspaces w on w.id = p_workspace_id
   order by t.starts_at, t.kind
   limit 1;
  perform public.refuse('DKO17', v_hit, 'the room is taken then');
end;
$fn$;
revoke execute on function public.session_room_reservation_free(uuid, uuid, tstzrange, uuid) from public, anon, authenticated;

-- Puts reservation [p_id] to the validators and ties it to its request; the room stays held meanwhile. [p_asker_id] is the
-- member who asks now: the one who reserves, or who moves it. They never decide on what they ask. The event is about
-- whom the room is for, who so reads the decision whoever asked; about the asker when that practitioner has no account.
create or replace function public.session_room_reservation_ask(p_id uuid, p_request_id uuid, p_asker_id uuid)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_r public.session_room_reservations;
  v_for uuid;
  v_event uuid;
begin
  select * into v_r from public.session_room_reservations x where x.id = p_id;
  select p.member_id into v_for from public.session_practitioners p
   where p.workspace_id = v_r.workspace_id and p.id = v_r.practitioner_id;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_r.workspace_id, 'session_room_reservation', 'submitted', p_asker_id, coalesce(v_for, p_asker_id),
          jsonb_strip_nulls(jsonb_build_object('room_id', v_r.room_id,
            'room', (select r.name from public.session_rooms r where r.id = v_r.room_id), 'purpose', v_r.purpose,
            'starts_at', v_r.starts_at, 'ends_at', v_r.ends_at, 'note', v_r.note, 'request_id', p_request_id)),
          'pending')
  returning id into v_event;
  update public.session_room_reservations set event_id = v_event where id = p_id;
end;
$fn$;
revoke execute on function public.session_room_reservation_ask(uuid, uuid, uuid) from public, anon, authenticated;

-- Reserves a room for the person signed in, whoever calls it: the app's command and, once the person confirmed it, the
-- assistant's operation. The right is asked first, before any replay: a person who lost it learns nothing from a request
-- they sent before. Never callable by anyone signed in.
create or replace function public.session_room_reserve_core(
  p_workspace_id uuid, p_request_id uuid, p_room_id uuid, p_purpose text, p_starts_at timestamptz, p_ends_at timestamptz,
  p_practitioner_id uuid, p_note text, p_buffer_before int, p_buffer_after int)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_practitioner uuid := p_practitioner_id;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_span tstzrange;
  v_waits boolean;
  v_r public.session_room_reservations;
begin
  if v_me is null or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  if p_request_id is null or p_purpose is null or p_purpose not in ('business', 'own_work', 'not_bookable') then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a reservation has a request id and a known purpose');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_reserve',
    md5(concat_ws('|', auth.uid(), coalesce(p_room_id::text, ''), p_purpose, coalesce(extract(epoch from p_starts_at)::text, ''),
                  coalesce(extract(epoch from p_ends_at)::text, ''), coalesce(p_practitioner_id::text, ''),
                  coalesce(p_buffer_before::text, ''), coalesce(p_buffer_after::text, ''), coalesce(v_note, ''))));
  if v_done is not null then
    return v_done;
  end if;

  if not exists (select 1 from public.session_rooms r
                  where r.workspace_id = p_workspace_id and r.id = p_room_id and r.retired_at is null) then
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
  v_span := public.session_room_reservation_span(p_purpose, p_starts_at, p_ends_at, p_buffer_before, p_buffer_after);
  v_waits := public.session_room_reservation_check(p_workspace_id, p_room_id, p_purpose, p_starts_at, p_ends_at, v_span, v_any);

  perform public.session_room_lock(p_workspace_id, array[p_room_id]);
  perform public.session_room_reservation_free(p_workspace_id, p_room_id, v_span, null);
  insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, state, starts_at, ends_at,
                                                buffer_before_minutes, buffer_after_minutes, occupied, note, reserved_by)
  values (p_workspace_id, p_room_id, v_practitioner, p_purpose, case when v_waits then 'requested' else 'reserved' end,
          p_starts_at, p_ends_at, p_buffer_before, p_buffer_after, v_span, v_note, v_me)
  returning * into v_r;
  if v_waits then
    perform public.session_room_reservation_ask(v_r.id, p_request_id, v_me);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, public.session_room_reservation_answer(v_r.id));
end;
$fn$;
revoke execute on function public.session_room_reserve_core(uuid, uuid, uuid, text, timestamptz, timestamptz, uuid, text, int, int) from public, anon, authenticated;

-- What reserving and moving answer: reservation [p_id] as it now stands.
create or replace function public.session_room_reservation_answer(p_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('reservation_id', x.id, 'state', x.state, 'pending', x.state = 'requested', 'room_id', x.room_id,
    'practitioner_id', x.practitioner_id, 'purpose', x.purpose, 'starts_at', x.starts_at, 'ends_at', x.ends_at,
    'buffer_before_minutes', x.buffer_before_minutes, 'buffer_after_minutes', x.buffer_after_minutes, 'replayed', false)
    from public.session_room_reservations x where x.id = p_id
$fn$;
revoke execute on function public.session_room_reservation_answer(uuid) from public, anon, authenticated;

-- Reserves room [p_room_id] from [p_starts_at] to [p_ends_at] for [p_purpose], held for practitioner
-- [p_practitioner_id] (none named: the caller's own practitioner). [p_note] at most 200 characters, for the planner. The
-- buffers hold the room before and after, without a session in them.
create or replace function public.reserve_session_room_once(
  p_workspace_id uuid, p_request_id uuid, p_room_id uuid, p_purpose text, p_starts_at timestamptz, p_ends_at timestamptz,
  p_practitioner_id uuid default null, p_note text default null, p_buffer_before_minutes int default 0,
  p_buffer_after_minutes int default 0)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'an assistant reserves through its own operation');
  end if;
  return public.session_room_reserve_core(p_workspace_id, p_request_id, p_room_id, p_purpose, p_starts_at, p_ends_at,
                                          p_practitioner_id, p_note, p_buffer_before_minutes, p_buffer_after_minutes);
end;
$fn$;
revoke execute on function public.reserve_session_room_once(uuid, uuid, uuid, text, timestamptz, timestamptz, uuid, text, int, int) from public, anon;
grant execute on function public.reserve_session_room_once(uuid, uuid, uuid, text, timestamptz, timestamptz, uuid, text, int, int) to authenticated;

-- ── 7. moving and cancelling ────────────────────────────────────────────────────────────────────────────────────────
-- Locks reservation [p_id] and what lies inside it for whoever moves or cancels it, and answers it as it then stands.
-- [p_to_room_id] is the room it moves to, null when it is cancelled. Refused: one that no longer holds the room or is
-- over, one too close to its start for its practitioner, and one with people booked in a session inside, saying how many.
-- One order for everybody: the reservation's own lock, the sessions inside (as whoever books or moves one takes them),
-- the places and rooms, the validation, the row.
create or replace function public.session_room_reservation_release(p_id uuid, p_to_room_id uuid, p_any boolean)
returns public.session_room_reservations language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_r public.session_room_reservations;
  v_hours int;
  v_people int;
begin
  perform pg_advisory_xact_lock(hashtextextended('session-room-reservation:' || p_id::text, 4353));
  -- from here on only a validation can change it, and never its room or its time
  select * into v_r from public.session_room_reservations x where x.id = p_id;
  perform 1 from public.sessions s
   where s.workspace_id = v_r.workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_r.occupied
   order by s.starts_at, s.id for update;
  perform public.session_room_lock(v_r.workspace_id, array[v_r.room_id, p_to_room_id]);
  -- once no session can come in any more, the sessions again, for one that came in between
  perform 1 from public.sessions s
   where s.workspace_id = v_r.workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_r.occupied
   order by s.starts_at, s.id for update;
  -- the validation before the row, the order in which a decision takes them
  perform 1 from public.events e where e.id = v_r.event_id for update;
  select * into v_r from public.session_room_reservations x where x.id = p_id for update;
  if v_r.state not in ('requested', 'reserved') then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'not_live', 'state', v_r.state),
      'this reservation no longer holds the room');
  end if;
  if v_r.ends_at <= now() then
    perform public.refuse('DKO17', '{"reason": "over"}'::jsonb, 'this reservation is over');
  end if;
  -- one that still waits for its approval is moved or withdrawn at any time
  if not p_any and v_r.state = 'reserved' then
    v_hours := (public.session_room_reserve_rules(v_r.workspace_id, v_r.room_id) ->> 'cancel_hours')::int;
    if now() > v_r.starts_at - make_interval(hours => v_hours) then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'cancel_closed', 'hours', v_hours),
        'it is too late to give this reservation up');
    end if;
  end if;
  select count(*)::int into v_people
    from public.sessions s
    join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
         and b.state in ('booked', 'held', 'offered', 'attended')
   where s.workspace_id = v_r.workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_r.occupied;
  if v_people > 0 then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'people_booked', 'people', v_people),
      'people are booked in a session of this reservation');
  end if;
  return v_r;
end;
$fn$;
revoke execute on function public.session_room_reservation_release(uuid, uuid, boolean) from public, anon, authenticated;

-- Reservation [p_id] when the caller may move or cancel it; anyone but its practitioner and whoever manages the services
-- is told there is no such reservation.
create or replace function public.session_room_reservation_of(p_workspace_id uuid, p_id uuid, p_me uuid, p_any boolean)
returns public.session_room_reservations language plpgsql stable security definer set search_path = public as $fn$
declare
  v_r public.session_room_reservations;
begin
  select * into v_r from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_id;
  if v_r.id is null
     or not (p_any or exists (select 1 from public.session_practitioners p
                               where p.workspace_id = p_workspace_id and p.id = v_r.practitioner_id and p.member_id = p_me)) then
    perform public.refuse('DKO17', '{"reason": "unknown"}'::jsonb, 'no such reservation');
  end if;
  return v_r;
end;
$fn$;
revoke execute on function public.session_room_reservation_of(uuid, uuid, uuid, boolean) from public, anon, authenticated;

-- Moves reservation [p_reservation_id] to another time and, when [p_room_id] is given, another room. Its holder, purpose
-- and note stay; a buffer not given stays too. The new time is judged as a new reservation's is, the old one as when it
-- is cancelled. Where an approval is needed the moved reservation waits for one again, holding its new time only.
create or replace function public.move_session_room_reservation_v1(
  p_workspace_id uuid, p_request_id uuid, p_reservation_id uuid, p_starts_at timestamptz, p_ends_at timestamptz,
  p_room_id uuid default null, p_buffer_before_minutes int default null, p_buffer_after_minutes int default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_r public.session_room_reservations;
  v_room uuid;
  v_before int;
  v_after int;
  v_span tstzrange;
  v_waits boolean;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to move a room reservation');
  end if;
  if p_request_id is null then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a move has a request id');
  end if;
  v_r := public.session_room_reservation_of(p_workspace_id, p_reservation_id, v_me, v_any);
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_move',
    md5(concat_ws('|', auth.uid(), p_reservation_id, coalesce(p_room_id::text, 'kept'),
                  coalesce(extract(epoch from p_starts_at)::text, ''), coalesce(extract(epoch from p_ends_at)::text, ''),
                  coalesce(p_buffer_before_minutes::text, 'kept'), coalesce(p_buffer_after_minutes::text, 'kept'))));
  if v_done is not null then
    return v_done;
  end if;
  -- a room kept may have been retired since; a room moved to is one in use
  if p_room_id is not null and p_room_id <> v_r.room_id
     and not exists (select 1 from public.session_rooms r
                      where r.workspace_id = p_workspace_id and r.id = p_room_id and r.retired_at is null) then
    perform public.refuse('DKO17', '{"reason": "room_unknown"}'::jsonb, 'no such room');
  end if;
  v_r := public.session_room_reservation_release(p_reservation_id, p_room_id, v_any);
  v_room := coalesce(p_room_id, v_r.room_id);
  v_before := coalesce(p_buffer_before_minutes, v_r.buffer_before_minutes);
  v_after := coalesce(p_buffer_after_minutes, v_r.buffer_after_minutes);
  v_span := public.session_room_reservation_span(v_r.purpose, p_starts_at, p_ends_at, v_before, v_after);
  v_waits := public.session_room_reservation_check(p_workspace_id, v_room, v_r.purpose, p_starts_at, p_ends_at, v_span, v_any)
             -- whoever manages the services moves a request, they do not decide it
             or (v_any and v_r.state = 'requested');
  perform public.session_room_reservation_free(p_workspace_id, v_room, v_span, v_r.id);
  update public.session_room_reservations
     set room_id = v_room, starts_at = p_starts_at, ends_at = p_ends_at, buffer_before_minutes = v_before,
         buffer_after_minutes = v_after, occupied = v_span, state = case when v_waits then 'requested' else 'reserved' end,
         event_id = null
   where id = v_r.id;
  -- nobody decides on the time it left; untied first, so that this does not cancel the reservation
  update public.events set status = 'expired', decided_at = now() where id = v_r.event_id and status = 'pending';
  if v_waits then
    perform public.session_room_reservation_ask(v_r.id, p_request_id, v_me);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, public.session_room_reservation_answer(v_r.id));
end;
$fn$;
revoke execute on function public.move_session_room_reservation_v1(uuid, uuid, uuid, timestamptz, timestamptz, uuid, int, int) from public, anon;
grant execute on function public.move_session_room_reservation_v1(uuid, uuid, uuid, timestamptz, timestamptz, uuid, int, int) to authenticated;

-- Cancels reservation [p_reservation_id]; the answer's sessions_left counts the sessions inside it that stay.
create or replace function public.cancel_session_room_reservation_v1(
  p_workspace_id uuid, p_request_id uuid, p_reservation_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_r public.session_room_reservations;
  v_left int;
begin
  -- not asked of the feature itself, nor of reserveRooms: a room held from before can still be freed by whom it is for
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'not allowed to cancel a room reservation');
  end if;
  if p_request_id is null then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a cancelling has a request id');
  end if;
  v_r := public.session_room_reservation_of(p_workspace_id, p_reservation_id, v_me, v_any);
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_cancel',
    md5(concat_ws('|', auth.uid(), p_reservation_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_r := public.session_room_reservation_release(p_reservation_id, null, v_any);
  select count(*)::int into v_left from public.sessions s
   where s.workspace_id = p_workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_r.occupied;
  update public.session_room_reservations
     set state = 'cancelled', state_reason = 'cancelled', cancelled_at = now(), cancelled_by = v_me
   where id = v_r.id;
  -- nobody decides on a reservation withdrawn
  update public.events set status = 'expired', decided_at = now() where id = v_r.event_id and status = 'pending';
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('reservation_id', v_r.id,
    'state', 'cancelled', 'sessions_left', v_left, 'replayed', false));
end;
$fn$;
revoke execute on function public.cancel_session_room_reservation_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.cancel_session_room_reservation_v1(uuid, uuid, uuid) to authenticated;

-- ── 8. reading ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- The reservations holding a room of business [p_workspace_id] between [p_from] and [p_to], at most 62 days. Whoever
-- manages the services sees whom each is for and what for; a practitioner sees that of their own. Of every other one a
-- reader of the roster or a practitioner learns only which room is taken and from when to when.
create or replace function public.session_room_reservations_v1(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessions')
     or not (v_any or public.has_permission(p_workspace_id, 'viewRoster') or public.has_permission(p_workspace_id, 'reserveRooms')
             or exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id and p.member_id = v_me)) then
    perform public.refuse('DKN01', null, 'not allowed to read the room reservations');
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    perform public.refuse('DKO17', '{"reason": "times"}'::jsonb, 'a window of at most 62 days');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('room_id', x.room_id, 'room', r.name, 'held_from', lower(x.occupied),
                                        'held_until', upper(x.occupied), 'mine', o.mine)
             || case when v_any or o.mine then jsonb_build_object('reservation_id', x.id, 'state', x.state,
                  'purpose', x.purpose, 'practitioner_id', x.practitioner_id, 'practitioner', p.display_name,
                  'starts_at', x.starts_at, 'ends_at', x.ends_at, 'buffer_before_minutes', x.buffer_before_minutes,
                  'buffer_after_minutes', x.buffer_after_minutes, 'note', x.note)
                else '{}'::jsonb end
             order by lower(x.occupied), r.name, x.id)
      from public.session_room_reservations x
      join public.session_rooms r on r.workspace_id = x.workspace_id and r.id = x.room_id
      left join public.session_practitioners p on p.workspace_id = x.workspace_id and p.id = x.practitioner_id
      cross join lateral (select coalesce(p.member_id = v_me, false) as mine) o
     where x.workspace_id = p_workspace_id and x.state in ('requested', 'reserved')
       and x.occupied && tstzrange(p_from, p_to, '[)')), '[]'::jsonb);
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

-- ── 9. the assistant ────────────────────────────────────────────────────────────────────────────────────────────────
-- The arguments an assistant reserves a room with, read once for the confirmation and for the reservation: the room by
-- its name, among the rooms in use. Null when no room carries the name.
create or replace function public.mcp_room_asked(p_workspace_id uuid, p_args jsonb)
returns public.session_rooms language plpgsql stable security definer set search_path = public as $fn$
declare
  v_room public.session_rooms;
begin
  perform public.mcp_setup_arguments(p_args, array['workspace_id', 'request_id', 'room', 'purpose', 'starts_at', 'ends_at', 'note']);
  -- the purpose is asked of the person, never assumed; a blocked room is not an assistant's to make
  if coalesce(p_args ->> 'purpose', '') not in ('business', 'own_work') then
    perform public.refuse('DKS02', '{"reason": "purpose"}'::jsonb, 'purpose');
  end if;
  if btrim(coalesce(p_args ->> 'room', '')) = '' then
    perform public.refuse('DKS02', '{"reason": "room"}'::jsonb, 'room');
  end if;
  select * into v_room from public.session_rooms r
   where r.workspace_id = p_workspace_id and r.retired_at is null and lower(btrim(r.name)) = lower(btrim(p_args ->> 'room'));
  return v_room;
end;
$fn$;
revoke execute on function public.mcp_room_asked(uuid, jsonb) from public, anon, authenticated;

-- What the person confirms in the app: the room, the times on the business's clock, the purpose and the note. A person
-- who may not reserve is told the operation is not there, before anything is put to them.
create or replace function public.mcp_target_reserve_room(p_workspace_id uuid, p_args jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_room public.session_rooms;
  v_zone text;
begin
  if not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (public.has_permission(p_workspace_id, 'reserveRooms') or public.has_permission(p_workspace_id, 'manageServices')) then
    -- the confirmation reads this condition as an operation that is not offered here
    raise exception 'no room is reserved here' using errcode = 'insufficient_privilege';
  end if;
  v_room := public.mcp_room_asked(p_workspace_id, p_args);
  if v_room.id is null then
    return null;
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  return jsonb_strip_nulls(jsonb_build_object('kind', 'room_reservation', 'room', v_room.name, 'purpose', p_args ->> 'purpose',
    'starts_local', to_char(public.mcp_time_arg(p_args, 'starts_at') at time zone v_zone, 'YYYY-MM-DD"T"HH24:MI'),
    'ends_local', to_char(public.mcp_time_arg(p_args, 'ends_at') at time zone v_zone, 'YYYY-MM-DD"T"HH24:MI'),
    'note', nullif(btrim(coalesce(p_args ->> 'note', '')), ''),
    -- a name given to another room since is another room
    'revision', v_room.id::text));
end;
$fn$;
revoke execute on function public.mcp_target_reserve_room(uuid, jsonb) from public, anon, authenticated;

-- The assistant reserves a room for the connected person, who confirmed it in the app: the same function as the app's
-- command, with nobody else named as the holder.
create or replace function public.mcp_op_reserve_room(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_room public.session_rooms;
  v_done jsonb;
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessionRoomReservations') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not (public.has_permission(c.workspace_id, 'reserveRooms') or public.has_permission(c.workspace_id, 'manageServices')) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  v_room := public.mcp_room_asked(c.workspace_id, p_args);
  if v_room.id is null then
    return public.mcp_outcome('not_found', null, 'not_found');
  end if;
  begin
    v_done := public.session_room_reserve_core(c.workspace_id, c.request_id, v_room.id, p_args ->> 'purpose',
      public.mcp_time_arg(p_args, 'starts_at'), public.mcp_time_arg(p_args, 'ends_at'), null, p_args ->> 'note', 0, 0);
  exception when sqlstate 'DKO17' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    -- the reason with the values the person needs to choose another time
    return jsonb_set(public.mcp_session_refused(v_state, v_detail), '{data}',
      (public.mcp_session_refused(v_state, v_detail) -> 'data')
      || case when v_state = 'DKO17' then coalesce(nullif(v_detail, ''), '{}')::jsonb else '{}'::jsonb end);
  end;
  return public.mcp_outcome(case when (v_done ->> 'pending')::boolean then 'pending_validation' else 'completed' end,
                            v_done || jsonb_build_object('room', v_room.name));
end;
$fn$;
revoke execute on function public.mcp_op_reserve_room(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- the operation reserve_room (dart run tool/build_mcp_contract.dart)
-- restates 1262
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","confirmation_id","estimate_minutes","expires_at","group","level","levels","manual","milestone","milestones","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","current","expires_at","features","level","levels","needs","preset","presets","process","processes","reason","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["changes","confirmation_id","expires_at","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]},"book_appointment":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","duration_minutes","ends_at","expires_at","held_until","next","practitioner_id","reason","replayed","service","service_id","services","starts_at","state","unchanged"],"optional":[]},"list_roster_sessions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["attended","booked","capacity","confirmation_id","ends_at","expires_at","items","reason","room","service","session_id","starts_at","state","unchanged"],"optional":[]},"get_session_roster":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["booking_id","capacity","checked_in_at","checked_in_via","closes_at","confirmation_id","ends_at","expires_at","member_id","places","reason","room","service","session_id","starts_at","state","unchanged"],"optional":["name"]},"check_in_participant":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"mark_not_come":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"add_walk_in":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","member_id","reason","replayed","state","unchanged"],"optional":["name"]},"find_clients":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","items","last_with_me","member_id","reason","unchanged"],"optional":["name"]},"book_appointment_for_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","held_until","member_id","next","reason","replayed","starts_at","state","unchanged"],"optional":["name"]},"create_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","member_id","reason","unchanged"],"optional":["name"]},"request_to_join_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","hours","join_request_id","lapses_at","reason","replayed","state","unchanged"],"optional":[]},"withdraw_join_request":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","join_request_id","reason","replayed","state","unchanged"],"optional":[]},"reserve_room":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionRoomReservations"],"scope":"own","mutation":"write","confirmation":"native","output":["by","confirmation_id","days","ends_at","expires_at","from","max","minutes","pending","purpose","reason","replayed","reservation_id","room","starts_at","state","unchanged","until"],"optional":[]}}}$json$::jsonb
$catalogue$;
revoke execute on function public.mcp_operation_catalogue() from public, anon;
grant execute on function public.mcp_operation_catalogue() to authenticated;

-- a lost answer of a command is read again by whoever sent it
-- restates 1257
create or replace function public.session_request_outcome(p_workspace_id uuid, p_request_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select r.outcome || '{"replayed": true}'::jsonb from public.session_requests r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id
     and r.operation in ('join_request', 'join_decide', 'join_withdraw', 'room_reserve', 'room_move', 'room_cancel')
     and r.created_by_user = auth.uid() and r.outcome is not null
$fn$;
revoke execute on function public.session_request_outcome(uuid, uuid) from public, anon;
grant execute on function public.session_request_outcome(uuid, uuid) to authenticated;

-- ── 10. the exports ──────────────────────────────────────────────────────────────────────────────────────────────────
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

select public.set_deskilo_schema_version(1267);
