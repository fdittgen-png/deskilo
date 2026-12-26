-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new columns that may be empty, new operations and new keys in answers; an app of the last release sees no time that waits, and closing a
--  project tells it that work is open)
-- audience: all row readers (no app role reads project_entries itself, project_work_v1 answers for it; the words of a decline are read by who reads the request)
--
-- A member of a project's team records their own time, and somebody entitled accepts it.
--
--   * Who: an active member with the right recordProjectTime, while the function projectTime is on, on a project whose team names them.
--     They choose the day, the hour, the length and the words. Who worked is the caller, the price is the one on their team row, and
--     nothing in an answer to them holds a price, a customer or somebody else's time.
--   * Their time waits ('awaiting') with one request of the kind project_time. Accepted, it is an entry like any other. Declined, expired
--     or taken back, it is theirs to correct and send again, or to take out ('returned'). Without the review it is posted at once.
--   * Waiting and returned time is no work of the project yet: it stands in no total, choice, draft or calendar, and a project does not
--     close while time waits.
--   * Whoever may invoice says what an hour of a member on the team is invoiced at, also on a team that is there already. What was
--     recorded before keeps its price.
--   * A decline may say why (decline_event_v1), for every kind of request.
--   * Whether a rule finds enough deciders is asked for each person who might ask: nobody decides their own request.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── the registries ──────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('project.member_time_review', 'bool', 'true'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'project_member_time', 'Whether the time a member records on a project waits until somebody entitled accepts it. Off, it counts at once.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('projectTime', 'standaloneInvoicing', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- restates 1356
create or replace function public.role_permission_catalog()
 returns text[]
 language sql
 immutable
as $function$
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
    'bookOwnAppointments', 'reserveRooms', 'auditClientRecords', 'viewPay', 'managePay', 'recordProjectTime'];
$function$;
revoke execute on function public.role_permission_catalog() from public, anon;

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.workspace_roles[].permissions', '{"entity":"workspace_roles","type":"list","portability":"literal","absent":"inherit","key":"key","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords","viewPay","managePay","recordProjectTime"],"process":"workspaceAccess"}'),
('workspace.feature_flags.projectTime', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.standaloneInvoicing"],"process":"billingPayments"}'),
('workspace.role_permissions.admin', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords","viewPay","managePay","recordProjectTime"],"process":"workspaceAccess"}'),
('workspace.role_permissions.co_owner', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords","viewPay","managePay","recordProjectTime"],"process":"workspaceAccess"}'),
('workspace.role_permissions.member', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords","viewPay","managePay","recordProjectTime"],"process":"workspaceAccess"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin template association_fr names every feature (dart run tool/build_builtin_templates.dart)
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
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

-- the setup levels name the function in the group of the projects (dart run tool/build_setup_steps.dart)
-- restates 1400
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","meetingRooms","parking","externalRooms","spaceRental"],"ends":["guestParticipation"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary","dataTakeOn"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers","deliveryCharges","customerItemCodes"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule","projectTime"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- both checks of the event kinds learn the new one, whatever else they list by now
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
    if position(quote_literal('project_time') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'project_time'));
    end if;
  end loop;
end
$types$;

-- read by the member, by whoever the rule names and by who reads the project book; the default rule names nobody, so without that right
-- not even the owner would find the request
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('project_time', true, '{issueInvoices}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- one yes by an owner or an administrator, seeded where a business has no rule for it
insert into public.validation_policies
  (workspace_id, event_type, required_count, admins_may_validate, owner_required, validator_scope, sequential)
select w.id, 'project_time', 1, true, false, 'admins', false
  from public.workspaces w
 where not exists (select 1 from public.validation_policies p
                    where p.workspace_id = w.id and p.event_type = 'project_time');

create unique index events_project_time_pending on public.events ((payload ->> 'entry_id'))
  where type = 'project_time' and status = 'pending';

-- restates 1342
CREATE OR REPLACE FUNCTION public.request_withdrawable(p_type text, p_payload jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select p_type in ('commitment_variance', 'expense_repartition', 'invoice_issue', 'invoice_void', 'invoice_writeoff',
                    'lease_change', 'matrix_change', 'member_absence', 'payment', 'payment_terms_change', 'price_negotiation', 'project_time',
                    'quota', 'refund', 'reservation_delete', 'role_change', 'service_charge', 'session_late_check_in',
                    'session_substitute', 'usage_correction', 'usage_record_delete')
      or (p_type in ('member_status_change', 'subscription_change') and not p_payload ? 'change_id');
$function$;
revoke execute on function public.request_withdrawable(text, jsonb) from public, anon;

-- ── the columns ─────────────────────────────────────────────────────────────────────────────────────────────
-- 'event' has no foreign key: an entry outlives its request, also when old requests are taken out
alter table public.project_entries
  add column review text,
  add column event uuid,
  add constraint project_entries_review check (review is null or (review in ('awaiting', 'returned') and kind = 'Time' and worker is not null)),
  -- what an hour of a member on the team is sold for; their own hours cost no bill, so the row holds no cost
  drop constraint project_entries_check4,
  add constraint project_entries_price check (kind in ('Time', 'Sale') or sell is null or (kind = 'Partner' and worker is not null));
comment on column public.project_entries.review is 'How far a member''s own time is: empty is posted, awaiting a decision, or returned to the member.';
comment on column public.project_entries.event is 'The request of the last time the entry was sent for a decision.';

alter table public.event_decisions
  add column reason text constraint event_decisions_reason check (char_length(btrim(reason)) between 1 and 500);
comment on column public.event_decisions.reason is 'Why somebody declined, in their own words; read by whoever reads the request.';

-- ── the readers ─────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1398
CREATE OR REPLACE FUNCTION public.project_entry_state(w uuid, only_project uuid DEFAULT NULL::uuid)
 RETURNS TABLE(entry uuid, state text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
 -- the lines of the drafts are read once for all entries, not once for each: 'in', not a join, which a planner without figures runs line by line
 with work as materialized (
  select x.id,x.billable,x.review,x.invoice_line,d.id draft,d.status from public.project_entries x
   left join public.standalone_invoice_drafts d on d.workspace_id=w and d.id=x.invoice
   where x.workspace_id=w and x.kind in ('Time','Sale') and (only_project is null or x.project=only_project)
 )
 select x.id,case when x.review is not null then x.review when x.draft is not null and (x.invoice_line is null or (x.draft,x.invoice_line::text) in (
   -- compared as text: a caller's own line id need not be a uuid
   select d.id,lower(l->>'line_id') from public.standalone_invoice_drafts d cross join lateral jsonb_array_elements(d.lines) l
    where d.workspace_id=w and d.id in (select draft from work where invoice_line is not null))) then case x.status when 'issued' then 'invoiced' else 'in_review' end
   when x.billable then 'ready' else 'not_billable' end from work x
$function$;
revoke execute on function public.project_entry_state(uuid, uuid) from public, anon, authenticated;

-- the overview counts what is posted, and the calendar of who reads the project book shows it
do $readers$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.project_overview(uuid, uuid)'::regprocedure),
    'where x.workspace_id=w and x.project=p.id', 'where x.workspace_id=w and x.project=p.id and x.review is null');
  if v_def is null then raise exception 'project_overview is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer)'::regprocedure),
    'where e.kind <> ''Partner'' and (e.supplier is null or b.purchases)', 'where e.kind <> ''Partner'' and e.review is null and (e.supplier is null or b.purchases)');
  if v_def is null then raise exception 'me_calendar_page is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end
$readers$;

-- ── a member's own time ─────────────────────────────────────────────────────────────────────────────────────
-- What a member does with their own time: reads it with their projects, adds it, takes it back, sends it again, takes it out. Asked by
-- project_work_v1 alone, which holds the rights this function does not have.
create function public.project_member_time(w uuid, op text, data jsonb)
returns jsonb language plpgsql set search_path = public as $fn$
declare
  me public.members;
  p public.freelance_projects;
  was public.project_entries;
  e public.project_entries;
  key_id uuid := (data->>'id')::uuid;
  asked uuid := md5('add:'||key_id)::uuid; -- the request an issuer's add would be
  zone_name text := (select coalesce(nullif(timezone,''),'UTC') from public.workspaces where id=w);
begin
  select * into me from public.members m where m.workspace_id=w and m.user_id=auth.uid() and m.status='active';
  if me.id is null or me.is_kiosk or not public.has_permission(w,'recordProjectTime') or (op<>'mine' and public.mcp_is_delegated()) then
    perform public.refuse('DKN01', '{"reason": "right"}'::jsonb, 'not allowed to record time');
  end if;
  if not public.feature_effective(w,'standaloneInvoicing') or not public.feature_effective(w,'projectTime') then
    perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'members'' time is off');
  end if;
  if op='mine' then
    return (with team as materialized (
        select x.* from public.freelance_projects x where x.workspace_id=w
          and exists(select from public.project_entries t where t.workspace_id=w and t.project=x.id and t.kind='Partner' and t.worker=me.id))
      select jsonb_build_object(
        'projects',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'title',t.title,'starts',t.starts,'ends',t.ends,'closed_on',t.closed_on)
          order by t.starts desc,t.id),'[]') from team t),
        'entries',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'project',x.project,'day',x.day,'at_time',x.at_time,'minutes',x.minutes,
            'label',x.label,'state',coalesce(x.review,'posted'),
            'reason',case when x.review='returned' then (select d.reason from public.event_decisions d where d.event_id=x.event and d.reason is not null limit 1) end)
          order by x.day desc,x.at_time,x.id),'[]')
          from public.project_entries x where x.workspace_id=w and x.kind='Time' and x.worker=me.id),
        'events',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'project',x.project,'day',x.day,'at_time',x.at_time,'minutes',x.minutes,
            'label',x.label,'done_on',x.done_on) order by x.day,x.at_time nulls first,x.id),'[]')
          from public.project_entries x where x.workspace_id=w and x.kind='Event' and x.worker=me.id and x.project in (select t.id from team t))));
  end if;
  if key_id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required'); end if;
  select * into was from public.project_entries x
   where x.workspace_id=w and x.project=(data->>'project')::uuid and x.id=key_id and x.kind='Time' and x.worker=me.id;
  -- what is theirs stays theirs to take back or out after they left the team; everything else asks for the team, and a project that is
  -- not theirs answers as one that does not exist
  if was.id is null or op in ('add','submit') then
    select * into p from public.freelance_projects x where x.workspace_id=w and x.id=(data->>'project')::uuid
      and exists(select from public.project_entries t where t.workspace_id=w and t.project=x.id and t.kind='Partner' and t.worker=me.id) for update;
    if p.id is null then perform public.refuse('DKN01', '{"reason": "team"}'::jsonb, 'not on the team of this project'); end if;
  end if;
  if op='withdraw' and was.review='awaiting' then
    -- without a lock on the entry: a decision takes the request first and the entry after it, and so does this
    if exists(select from public.events x where x.id=was.event and x.status='pending') then
      perform public.withdraw_event_v1(w,md5('withdraw:'||was.event)::uuid,was.event);
    else -- the request is gone, and with it everybody who could decide it
      update public.project_entries set review='returned' where id=was.id and event is not distinct from was.event and review='awaiting';
    end if;
    return '{}';
  end if;
  if op='add' then
    if data->>'kind' is distinct from 'Time' then perform public.refuse('DKG11', '{"field": "kind", "reason": "unexpected"}'::jsonb, 'a member records time'); end if;
    if public.command_request_begin(w,asked,'project_add',md5(data::text)) is not null then return '{"replayed": true}'; end if;
    e.id:=key_id; e.workspace_id:=w; e.project:=p.id; e.kind:='Time'; e.worker:=me.id;
    e.sell:=(select t.sell from public.project_entries t where t.workspace_id=w and t.project=p.id and t.kind='Partner' and t.worker=me.id
      order by t.sell is null,t.created_datetime desc,t.id limit 1);
    -- the member is told that something is missing on the team, never what
    if e.sell is null then perform public.refuse('DKG11', '{"field": "team", "reason": "no_rate"}'::jsonb, 'the team row has no rate yet'); end if;
  else
    if was.id is null and op='remove' and not exists(select from public.project_entries x where x.workspace_id=w and x.project=p.id and x.id=key_id) then
      return '{"replayed": true}'; -- it is out already
    end if;
    select * into e from public.project_entries x where x.id=was.id for update;
    if e.id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "unknown"}'::jsonb, 'no time of yours'); end if;
    was:=e;
  end if;
  if op in ('add','submit') then
    if data ? 'label' then e.label:=data->>'label'; end if;
    if data ? 'day' then e.day:=(data->>'day')::date; end if;
    if data ? 'at_time' then e.at_time:=(data->>'at_time')::timestamptz; end if;
    if data ? 'minutes' then e.minutes:=(data->>'minutes')::int; end if;
    -- the first answer was lost: what is sent stands already
    if op='submit' and e.review is distinct from 'returned' and e is not distinct from was then return '{"replayed": true}'; end if;
  end if;
  if op in ('submit','remove','withdraw') and e.review is null then
    perform public.refuse('DKG11', '{"field": "id", "reason": "posted"}'::jsonb, 'the time was accepted');
  elsif op in ('submit','remove') and e.review='awaiting' then
    perform public.refuse('DKG11', '{"field": "id", "reason": "not_ready", "state": "awaiting"}'::jsonb, 'the time awaits a decision: take it back first');
  elsif op='withdraw' then
    return '{"replayed": true}'; -- it is back already
  elsif op='remove' then
    delete from public.project_entries where id=e.id;
    return '{}';
  end if;
  if p.closed_on is not null then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
  perform public.project_fields_check(w,'add',jsonb_build_object('kind','Time','label',e.label,'day',e.day,'minutes',e.minutes,'sell',e.sell,'worker',me.id));
  if e.minutes>1440 then perform public.refuse('DKG11', '{"field": "minutes", "reason": "too_large"}'::jsonb, 'a day has 24 hours'); end if;
  if e.day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  e.review:=null;
  e.event:=null;
  if (public.setting_value(w,'project.member_time_review')#>>'{}')::boolean then
    e.review:='awaiting';
    e.event:=gen_random_uuid();
  end if;
  if op='add' then
    insert into public.project_entries(id,workspace_id,project,kind,label,worker,day,at_time,minutes,sell,review,event)
      values(e.id,w,p.id,'Time',e.label,me.id,e.day,e.at_time,e.minutes,e.sell,e.review,e.event) on conflict do nothing;
    if not found then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
  else
    update public.project_entries set label=e.label,day=e.day,at_time=e.at_time,minutes=e.minutes,review=e.review,event=e.event where id=e.id;
  end if;
  if e.event is not null then
    -- 'submitted' expires after seven days; what is 'created' would be accepted by then
    insert into public.events(id,workspace_id,type,action,actor_member_id,subject_member_id,payload,status)
      values(e.event,w,'project_time','submitted',me.id,me.id,jsonb_build_object('project_id',p.id,'project',p.title,'entry_id',e.id,
        'day',e.day,'minutes',e.minutes,'description',e.label),'pending');
  end if;
  return case when op='add' then public.command_request_end(w,asked,'{}') else '{}' end;
end $fn$;
revoke execute on function public.project_member_time(uuid, text, jsonb) from public, anon, authenticated;
comment on function public.project_member_time(uuid, text, jsonb) is
  'A member''s own time on the projects whose team names them: read, added, taken back, sent again and taken out. Called by project_work_v1 alone.';

-- Carries a decision on a member's time to the entry it is about: a yes posts it, every other end gives it back. Only the entry that still
-- waits for this very request follows; whether the project was closed or the member left meanwhile does not matter.
create function public.apply_project_time_decision()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.type = 'project_time' and old.status = 'pending' and new.status in ('confirmed', 'rejected', 'expired', 'withdrawn') then
    update public.project_entries x set review = case when new.status = 'confirmed' then null else 'returned' end
     where x.workspace_id = new.workspace_id and x.id = (new.payload ->> 'entry_id')::uuid and x.event = new.id and x.review = 'awaiting';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.apply_project_time_decision() from public, anon, authenticated;
create trigger events_apply_project_time after update of status on public.events
  for each row execute function public.apply_project_time_decision();

-- restates 1402: 31 of 201 lines change
CREATE OR REPLACE FUNCTION public.project_work_v1(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects;
 n public.freelance_projects;
 seen int := (data->>'expected_revision')::int;
 buys boolean := public.has_permission(w,'managePurchases'); -- asked once, also for a book of thousands of entries
 e public.project_entries;
 me public.members;
 sid uuid := (data->>'supplier')::uuid;
 wid uuid := (data->>'worker')::uuid;
 employed boolean := exists(select from public.members m where m.workspace_id=w and m.id=wid and m.status='active' and not m.is_kiosk);
 key_id uuid := (data->>'id')::uuid;
 zone_name text;
 last_day date;
 state text; -- how far a time or a sale is; other kinds have none
 -- what was sent, and the request it is: an app that lost the answer sends both again. The id of the row alone would not do:
 -- a converted event keeps the id its own 'add' was asked with. A convert names its content too, so somebody who converts
 -- the same event with other values is told that it changed, not that the request is another one.
 content text := md5(data::text);
 asked uuid := case op when 'convert' then md5(op||':'||key_id||':'||content)::uuid else md5(op||':'||key_id)::uuid end;
begin
 -- a member's own time has rules of its own; whoever may invoice goes on below, also when they are on the team, unless they record time
 -- without a word of its price, as the page of a member does: that is their own time like everybody's
 if op in ('mine','submit','withdraw') or (op in ('add','remove') and not public.has_permission(w,'issueInvoices'))
  or (op='add' and data->>'kind'='Time' and not data ?| array['sell','worker','supplier']
   and public.has_permission(w,'recordProjectTime') and public.feature_effective(w,'projectTime')) then
  return public.project_member_time(w,op,data);
 end if;
 me:=public.issuing_member(w);
 if not public.feature_effective(w,'standaloneInvoicing') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'invoicing is off'); end if;
 if op not in ('list','draft','overview') then perform public.command_actor(w,'issueInvoices','standaloneInvoicing'); end if;
 if op in ('create','update') and data ? 'cost_budget' and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('create','add','convert','remove') and key_id is null then
  perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required');
 end if;
 if op='list' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(case when buys then to_jsonb(a)
      else to_jsonb(a)-'cost_budget' end order by starts desc),'[]') from public.freelance_projects a where workspace_id=w),
   -- an entry whose line was taken out of its draft names no draft: an app that knows no state offers it again too
   'entries',(select coalesce(jsonb_agg((case when buys then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end)-'invoice_line'-'review'-'event'||case when s.state is null then '{}'
       when s.state in ('ready','not_billable') then jsonb_build_object('state',s.state,'invoice',null) else jsonb_build_object('state',s.state) end order by day desc,at_time),'[]')
     from public.project_entries b left join public.project_entry_state(w) s on s.entry=b.id where workspace_id=w and (b.supplier is null or buys)
      -- an app that does not ask for them would add these hours up as posted ones
      and (b.review is null or (data->>'states')::boolean)));
 elsif op='overview' then
  return public.project_overview(w,(data->>'project')::uuid);
 elsif op='documents' then -- not for an assistant, who reads none of these documents elsewhere: command_actor refused them above
  return public.project_documents(w,(data->>'project')::uuid);
 elsif op='create' then
  if public.command_request_begin(w,asked,'project_create',content) is not null then return '{"replayed": true}'; end if;
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id,lead,supply,vat_rate_id,cost_budget) values(key_id,w,(data->>'customer')::uuid,data->>'title',nullif(btrim(data->>'category'),''),
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid,
   (data->>'lead')::uuid,data->>'supply',(data->>'vat_rate_id')::uuid,(data->>'cost_budget')::numeric)
   on conflict do nothing;
  if not found then perform public.refuse('DKG30', null, 'this id already holds another project'); end if;
  return public.command_request_end(w,asked,'{}');
 elsif op='update' then
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  select * into p from public.freelance_projects where workspace_id=w and id=key_id for update;
  if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
  -- the project as this save leaves it: what every app sends, and of the newer facts only those that were sent
  n:=p;
  n.customer:=(data->>'customer')::uuid; n.title:=data->>'title'; n.category:=nullif(btrim(data->>'category'),'');
  n.category_id:=nullif(data->>'category_id','')::uuid; n.starts:=(data->>'starts')::date; n.ends:=(data->>'ends')::date;
  n.hours:=(data->>'hours')::numeric; n.budget:=(data->>'budget')::numeric;
  if data ? 'lead' then n.lead:=(data->>'lead')::uuid; end if;
  if data ? 'supply' then n.supply:=data->>'supply'; end if;
  if data ? 'vat_rate_id' then n.vat_rate_id:=(data->>'vat_rate_id')::uuid; end if;
  if data ? 'cost_budget' then n.cost_budget:=(data->>'cost_budget')::numeric; end if;
  if seen<>p.revision then
   -- a category is kept under its name in the list: one that was typed stands there with its id, one that was picked with its label
   if n.category_id=p.category_id or (n.category_id is null and lower(n.category)=lower(btrim(p.category))) then
    n.category_id:=p.category_id; n.category:=p.category;
   end if;
   if p.revision=seen+1 and n is not distinct from p then return jsonb_build_object('replayed',true,'revision',p.revision); end if;
   raise exception 'the project changed' using errcode = 'DK409', detail = '{"reason": "project_changed"}';
  end if;
  update public.freelance_projects set customer=n.customer,title=n.title,category=n.category,category_id=n.category_id,starts=n.starts,ends=n.ends,
   hours=n.hours,budget=n.budget,lead=n.lead,supply=n.supply,vat_rate_id=n.vat_rate_id,cost_budget=n.cost_budget,revision=revision+1
   where id=p.id returning * into p;
  perform public.refuse('DKG11', jsonb_build_object('field','day','reason','outside_project','entries',o.n),
   'entries lie outside the project dates')
   from (select count(*) n from public.project_entries x where x.workspace_id=w and x.project=p.id
    and (x.day<p.starts or x.day>p.ends)) o where o.n>0;
  return case when seen is null then '{}' else jsonb_build_object('revision',p.revision) end;
 end if;
 select * into strict p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid for update;
 -- a request that was answered before the project was closed gets its answer again
 if p.closed_on is not null and (op in ('add','convert','rate','invoice','bill') or op='set_billable' and (data->>'billable')::boolean)
   and not exists(select from public.command_request r where r.workspace_id=w and r.request_id=coalesce(asked,(data->>'request_id')::uuid)) then
  perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed');
 end if;
 if op in ('close_project','reopen_project') then
  if (p.closed_on is null)=(op='reopen_project') then return '{"replayed": true}'; end if; -- the first day stays
  if op='close_project' then
   last_day:=coalesce((data->>'day')::date,public.workspace_today(w));
   if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
   perform public.refuse('DKG11', jsonb_build_object('field','project','reason','open_work','ready',o.ready,'in_review',o.in_review,'awaiting',o.awaiting), 'work is still to be invoiced')
    from (select count(*) filter (where s.state='ready') ready,count(*) filter (where s.state='in_review') in_review,
      count(*) filter (where s.state='awaiting') awaiting from public.project_entry_state(w,p.id) s) o
    where o.ready+o.in_review+o.awaiting>0;
  end if;
  update public.freelance_projects set closed_on=last_day where id=p.id; -- not a new revision: it is no change of what the form shows
  return '{}';
 end if;
 if op='invoice' then
  return public.project_invoice_entries(w,op,data,p,buys);
 end if;
 if op in ('add','convert') then
  if sid is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
  if public.command_request_begin(w,asked,'project_'||op,content) is not null then return '{"replayed": true}'; end if;
  if op='convert' then
   delete from public.project_entries where workspace_id=w and project=p.id and id=key_id and kind='Event' and supplier is null and data->>'kind'='Time' returning * into e;
   if not found then raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}'; end if;
  end if;
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  -- a worker who left may stay on the time their event becomes
  if wid is not null and wid is distinct from e.worker and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
  if data->>'kind' in ('Time','Event') and sid is null and not data ? 'worker' then wid:=coalesce(e.worker,case when not me.is_kiosk then me.id end); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,worker,day,at_time,minutes,sell,cost,cost_net,quantity,unit,item,variant)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric,(data->>'quantity')::numeric,
    -- the unit the price was said for stays, also when the item gets another one
    coalesce(nullif(btrim(data->>'unit'),''),(select i.inventory_unit from public.services i where i.workspace_id=w and i.id=(data->>'item')::uuid)),
    (data->>'item')::uuid,(data->>'variant')::uuid)
   on conflict do nothing returning * into e;
  if e.id is null then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
  select timezone into strict zone_name from public.workspaces where id=w;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  return public.command_request_end(w,asked,'{}');
 end if;
 if op='remove' and not exists(select from public.project_entries where workspace_id=w and project=p.id and id=key_id) then
  return '{"replayed": true}'; -- somebody already took it out
 end if;
 select * into strict e from public.project_entries where workspace_id=w and project=p.id and id=key_id for update;
 if e.supplier is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('assign','done','reopen') then
  if e.kind<>'Event' then perform public.refuse('DKG11', '{"field": "id", "reason": "not_an_event"}'::jsonb, 'not an event'); end if;
  if op='assign' then
   if not data ? 'worker' then perform public.refuse('DKG11', '{"field": "worker", "reason": "missing"}'::jsonb, 'a worker, or nobody, is required'); end if;
   -- first what stands already: a request sent again finds its own answer, also after the event was done or the member left
   if wid is not distinct from e.worker then return '{"replayed": true}'; end if;
   if e.done_on is not null then perform public.refuse('DKG11', '{"field": "id", "reason": "done"}'::jsonb, 'the event is done'); end if;
   if data ? 'expected_worker' and (data->>'expected_worker')::uuid is distinct from e.worker then
    raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}';
   end if;
   if wid is not null and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
   update public.project_entries set worker=wid where id=e.id;
   return '{}';
  end if;
  last_day:=case when op='done' then coalesce((data->>'day')::date,public.workspace_today(w)) end;
  if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if (e.done_on is null)=(last_day is null) then return '{"replayed": true}'; end if; -- the first day stays
  update public.project_entries set done_on=last_day where id=e.id;
  return '{}';
 end if;
 if op='rate' then
  -- what an hour of this member is invoiced at from now on: what they recorded before keeps the price it was recorded with
  if e.kind<>'Partner' or e.worker is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_a_member"}'::jsonb, 'not a member of the team'); end if;
  if not data ? 'sell' then perform public.refuse('DKG11', '{"field": "sell", "reason": "missing"}'::jsonb, 'a rate, or none, is required'); end if;
  perform public.project_fields_check(w,'add',jsonb_build_object('kind','Partner','label','rate','day',e.day,'minutes',1,'worker',e.worker,'sell',data->'sell'));
  if e.sell is not distinct from (data->>'sell')::numeric then return '{"replayed": true}'; end if;
  update public.project_entries set sell=(data->>'sell')::numeric where id=e.id;
  return '{}';
 end if;
 if op in ('remove','set_billable','bill') then state:=(select s.state from public.project_entry_state(w,p.id) s where s.entry=e.id); end if;
 -- time that nobody accepted is not work of the project yet; the member's returned time may only be taken out
 if state='awaiting' or (state='returned' and op<>'remove') then
  perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the time was not accepted');
 end if;
 if op='set_billable' then
  if state is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_billable_kind"}'::jsonb, 'only time and sales are invoiced'); end if;
  if data->>'billable' is null then perform public.refuse('DKG11', '{"field": "billable", "reason": "missing"}'::jsonb, 'billable or not is required'); end if;
  if e.billable=(data->>'billable')::boolean then return '{"replayed": true}'; end if;
  if state in ('in_review','invoiced') then perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the work is on an invoice or its draft'); end if;
  update public.project_entries set billable=not e.billable where id=e.id;
  return '{}';
 end if;
 if op='remove' and e.bill is null and coalesce(state,'ready') in ('ready','not_billable','returned') then
  delete from public.project_entries where id=e.id;
  return '{}';
 end if;
 if op='draft' and e.invoice is not null then
  return public.project_draft_answer(w,e.invoice);
 end if;
 if op is distinct from 'bill' or e.kind not in ('Time','Sale','Purchase') then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid project action'); end if;
 return public.project_invoice_entries(w,op,data,p,buys);
end $function$;
revoke execute on function public.project_work_v1(uuid, text, jsonb) from public, anon;

-- ── a decline with its reason ───────────────────────────────────────────────────────────────────────────────
-- Declines a request of any kind and keeps why, in the words of who declined. Who may, and what a decline does, respond_to_event decides.
create function public.decline_event_v1(p_event_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_words text := btrim(coalesce(p_reason, ''), E' \t\r\n');
begin
  if v_words = '' then
    perform public.refuse('DKG11', '{"field": "reason", "reason": "missing"}'::jsonb, 'a decline says why');
  elsif char_length(v_words) > 500 then
    perform public.refuse('DKG11', '{"field": "reason", "reason": "too_long", "most": 500}'::jsonb, 'at most 500 characters');
  end if;
  perform public.respond_to_event(p_event_id, false);
  update public.event_decisions d set reason = v_words
    from public.members m
   where d.event_id = p_event_id and m.id = d.member_id and m.user_id = auth.uid() and d.decision = 'reject';
end;
$fn$;
revoke execute on function public.decline_event_v1(uuid, text) from public, anon;
grant execute on function public.decline_event_v1(uuid, text) to authenticated;
comment on function public.decline_event_v1(uuid, text) is
  'Declines a request with the reason, 1 to 500 characters. The reason is read by whoever may read the request.';

-- ── who is left to decide ───────────────────────────────────────────────────────────────────────────────────
-- Whether a rule leaves the request of some member without enough people to decide it. Each active member with an account is taken as the
-- one who asks, and is not counted: nobody decides their own request. The exceptions are those of respond_to_event: an owner whom one yes
-- satisfies decides alone where nobody else can, and an owner who may validate their own counts for one.
create function public.validation_rule_short(p public.validation_policies)
returns boolean language sql stable set search_path = public as $fn$
  with pool as (
    select m.id from public.members m
     where m.workspace_id = p.workspace_id and m.status = 'active'
       and (m.is_owner
            or coalesce(p.validator_scope, 'admins') = 'members'
            or (coalesce(p.validator_scope, 'admins') = 'listed' and m.id = any(p.eligible_admin_ids))
            or (coalesce(p.validator_scope, 'admins') = 'admins' and m.is_admin and p.admins_may_validate
                and (cardinality(p.eligible_admin_ids) = 0 or m.id = any(p.eligible_admin_ids))))
  )
  select p.required_count > (select count(*) from pool)
      or exists (
        select 1 from public.members a
         where a.workspace_id = p.workspace_id and a.status = 'active' and a.user_id is not null and not a.is_kiosk
           and not (a.is_owner and p.required_count <= 1)
           and p.required_count > (select count(*) from pool where pool.id <> a.id)
               + case when a.is_owner and coalesce(p.owner_may_self_validate, false) and not coalesce(p.sequential, false) then 1 else 0 end)
$fn$;
revoke execute on function public.validation_rule_short(public.validation_policies) from public, anon, authenticated;

do $readiness$
declare
  v_def text := pg_temp.anchor_replace(pg_get_functiondef('public.workspace_readiness(uuid)'::regprocedure),
$a$     and p.required_count > (
       select count(*) from public.members m
        where m.workspace_id = p_workspace_id and m.status = 'active'
          and (m.is_owner
               or coalesce(p.validator_scope, 'admins') = 'members'
               or (coalesce(p.validator_scope, 'admins') = 'listed'
                   and m.id = any(p.eligible_admin_ids))
               or (coalesce(p.validator_scope, 'admins') = 'admins'
                   and m.is_admin and p.admins_may_validate
                   and (cardinality(p.eligible_admin_ids) = 0
                        or m.id = any(p.eligible_admin_ids)))));$a$,
$b$     and public.validation_rule_short(p);$b$);
begin
  if v_def is null then raise exception 'workspace_readiness is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end
$readiness$;

select public.set_deskilo_schema_version(1407);
