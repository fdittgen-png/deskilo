-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three settings; one feature row with its template field, the builtin template and the setup levels naming it; three
--  nullable service columns; the free times and the booking of an appointment; nothing stored changes)
--
-- #3637 (v3, studio S8, first slice) -- an appointment: a person picks a service offered as one, a practitioner or anyone,
-- a day, and one of the free times; booking it makes a session of capacity one and the person's booking in it, at once.
--   * The times: a service's duration; the minutes it keeps its practitioner and its room free before and after it (to
--     prepare, to clean up); the step between two free times offered. Business defaults in the settings registry
--     (sessions.appointment_*), overridden per service by nullable columns (services.session_buffer_*,
--     session_step_minutes).
--   * session_free_times_core: ONE calculation for every surface (the person's picker now, the desk later), in the
--     business's time zone. For each practitioner who gives the service (one, or anyone in a fixed order: by name, then
--     id), the day's hours (the weekly pattern and the dated exceptions; an unavailable span is taken out), less every
--     session that occupies the practitioner, buffers included ([start - before, end + after), the occupied range S1
--     keeps), with a room of the kind the service needs free for the same range (none for an online service). A free
--     time starts on the step from the start of an available span, the service itself fits inside the span, and it lies
--     inside the booking window of the service's rules (opens days before, closes minutes before). A wall time the clock
--     change skips is never offered; one it repeats is offered once, at its earlier instant. A closure day offers none.
--   * session_free_times_v1: what a member of the business reads: one free time per start (the first practitioner in the
--     fixed order who has it), while the appointments are on.
--   * book_appointment_once: the person themselves, or whoever books for others or manages the services. The asked time
--     must be a free time of the same calculation; then, practitioner by practitioner in the fixed order (one when asked
--     for), room by room (by name), the session is written, and the exclusions S1 keeps on the occupied range decide:
--     of two people asking for one free time, one session is written and the other's attempt is refused by the
--     constraint (or waits for the first and is refused when it commits), and goes on to the next practitioner or
--     room. The person's booking is made in the same transaction through S3's booking core (the person's lock, the
--     rules, a clash with another of their sessions). Nothing free: refused with the next free times. One request id
--     answers once (S3's session_requests). No price is frozen and nothing is paid here: the deposit is a later slice.
-- Refusals: DKO08 a booking is refused (reason: taken, with `next` the next free times; not_allowed; and S3's reasons);
-- DKO10 a request id already holds another request; DKN01 the appointments are off.

-- ── 1. the times and the feature ────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.appointment_step_minutes', 'int', '15'::jsonb, 5, 240, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session appointments (#3637)', 'The step between two free times offered for an appointment: 15 offers 9:00, 9:15, 9:30. A service may set its own.'),
('sessions.appointment_buffer_before_minutes', 'int', '0'::jsonb, 0, 240, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session appointments (#3637)', 'How many minutes an appointment keeps its practitioner and its room free before it starts (to prepare). A service may set its own.'),
('sessions.appointment_buffer_after_minutes', 'int', '0'::jsonb, 0, 240, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session appointments (#3637)', 'How many minutes an appointment keeps its practitioner and its room free after it ends (to clean up). A service may set its own.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('sessionAppointments', 'sessions', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.sessionAppointments', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.sessions"],"process":"membershipCommerce"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the studio, salon and practice kinds propose the appointments with the sessions
update public.business_kinds
   set feature_profile = feature_profile || '{"sessionAppointments": true}'::jsonb
 where code in ('studio', 'salon', 'practice');

-- the builtin association template names every feature, sessionAppointments among them (dart run tool/build_builtin_templates.dart)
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionNotices":false,"sessionPasses":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- the setup levels name sessionAppointments in the money process, beside the session notices (dart run tool/build_setup_steps.dart)
-- restates 1166
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- ── 2. a service's own times ────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (a service's appointment times are as readable as its duration)
alter table public.services
  add column if not exists session_buffer_before_minutes int check (session_buffer_before_minutes between 0 and 240),
  add column if not exists session_buffer_after_minutes int check (session_buffer_after_minutes between 0 and 240),
  add column if not exists session_step_minutes int check (session_step_minutes between 5 and 240);
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that services has new columns
alter function public.system_columns_stamp() cost 100;

-- An appointment of [service]: its duration, its buffers and its step; the service's own value, else the business's. No
-- row for a service not offered as an appointment.
create or replace function public.session_appointment_times(p_workspace_id uuid, p_service_id uuid)
returns table (duration_minutes int, buffer_before int, buffer_after int, step int)
language sql stable security definer set search_path = public as $fn$
  select s.duration_minutes,
         coalesce(s.session_buffer_before_minutes,
                  (public.setting_value(p_workspace_id, 'sessions.appointment_buffer_before_minutes') #>> '{}')::int),
         coalesce(s.session_buffer_after_minutes,
                  (public.setting_value(p_workspace_id, 'sessions.appointment_buffer_after_minutes') #>> '{}')::int),
         coalesce(s.session_step_minutes, (public.setting_value(p_workspace_id, 'sessions.appointment_step_minutes') #>> '{}')::int)
    from public.services s
   where s.workspace_id = p_workspace_id and s.id = p_service_id and s.offered_as = 'appointment' and s.active
     and s.duration_minutes is not null
$fn$;
revoke execute on function public.session_appointment_times(uuid, uuid) from public, anon, authenticated;

-- ── 3. the free times ───────────────────────────────────────────────────────────────────────────────────────────────
-- The free times of [service] on [day] (the business's calendar day), for [practitioner] or, null, every practitioner who
-- gives it; [rank] is the practitioner's place in the fixed order. Read by the free times a person sees and by the booking.
create or replace function public.session_free_times_core(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid,
                                                          p_day date)
returns table (practitioner_id uuid, starts_at timestamptz, ends_at timestamptz, rank int)
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_t record;
  v_service public.services;
  v_zone text;
  v_rules jsonb;
  v_earliest timestamptz;
  v_latest timestamptz;
  v_rank int := 0;
  p record;
  h record;
  v_open tstzmultirange;
  v_shut tstzmultirange;
  v_from timestamptz;
  v_to timestamptz;
  v_span tstzrange;
  v_wall timestamp;
  w record;
  v_end timestamptz;
  v_occ tstzrange;
begin
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null or p_day is null
     or exists (select 1 from public.closure_days c where c.workspace_id = p_workspace_id and c.day = p_day) then
    return;
  end if;
  select * into v_service from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id;
  select w0.timezone into v_zone from public.workspaces w0 where w0.id = p_workspace_id;
  v_rules := public.session_booking_rules(p_workspace_id, p_service_id);
  v_earliest := now() + make_interval(mins => (v_rules ->> 'closes_minutes')::int);
  v_latest := now() + make_interval(days => (v_rules ->> 'opens_days')::int);
  for p in
    select sp.id
      from public.session_practitioners sp
      join public.session_practitioner_services ps on ps.practitioner_id = sp.id and ps.service_id = p_service_id
     where sp.workspace_id = p_workspace_id and sp.retired_at is null
       and (p_practitioner_id is null or sp.id = p_practitioner_id)
     order by lower(sp.display_name), sp.id
  loop
    v_rank := v_rank + 1;
    v_open := '{}';
    v_shut := '{}';
    -- the day's hours: the weekly pattern and the dated exceptions; what is not available is taken out of what is
    for h in
      select x.starts, x.ends, x.available from public.session_practitioner_hours x
       where x.workspace_id = p_workspace_id and x.practitioner_id = p.id
         and (x.on_date = p_day or x.weekday = extract(isodow from p_day)::int)
    loop
      v_from := (public.session_wall_instant(p_day, h.starts, v_zone, 'earlier')).instant;
      v_to := (public.session_wall_instant(p_day, h.ends, v_zone, 'later')).instant;
      if v_from < v_to then
        if h.available then
          v_open := v_open + tstzmultirange(tstzrange(v_from, v_to, '[)'));
        else
          v_shut := v_shut + tstzmultirange(tstzrange(v_from, v_to, '[)'));
        end if;
      end if;
    end loop;
    v_open := v_open - v_shut;
    for v_span in select u from unnest(v_open) u order by lower(u) loop
      -- on the step from the span's start, in wall time: a skipped wall time is not offered, a repeated one once
      v_wall := lower(v_span) at time zone v_zone;
      loop
        select * into w from public.session_wall_instant(v_wall::date, v_wall::time, v_zone, 'earlier');
        v_end := w.instant + make_interval(mins => v_t.duration_minutes);
        exit when v_end > upper(v_span) or v_wall::date > p_day;
        if w.note is distinct from 'gap' and w.instant >= lower(v_span)
           and w.instant >= v_earliest and w.instant <= v_latest then
          v_occ := tstzrange(w.instant - make_interval(mins => v_t.buffer_before),
                             v_end + make_interval(mins => v_t.buffer_after), '[)');
          if not exists (select 1 from public.sessions o
                          where o.workspace_id = p_workspace_id and o.practitioner_id = p.id
                            and public.session_state_occupies(o.state) and o.occupied && v_occ)
             and (coalesce(v_service.delivery, 'on_site') = 'online'
                  or exists (select 1 from public.session_rooms r
                              where r.workspace_id = p_workspace_id and r.retired_at is null
                                and (v_service.room_kind is null or lower(btrim(r.kind)) = lower(btrim(v_service.room_kind)))
                                and not exists (select 1 from public.sessions o
                                                 where o.workspace_id = p_workspace_id and o.room_id = r.id
                                                   and public.session_state_occupies(o.state) and o.occupied && v_occ))) then
            practitioner_id := p.id;
            starts_at := w.instant;
            ends_at := v_end;
            rank := v_rank;
            return next;
          end if;
        end if;
        v_wall := v_wall + make_interval(mins => v_t.step);
      end loop;
    end loop;
  end loop;
end;
$fn$;
revoke execute on function public.session_free_times_core(uuid, uuid, uuid, date) from public, anon, authenticated;

-- What a member of the business reads: one free time per start, the first practitioner in the fixed order who has it.
create or replace function public.session_free_times_v1(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid,
                                                        p_day date)
returns table (practitioner_id uuid, starts_at timestamptz, ends_at timestamptz)
language sql stable security definer set search_path = public as $fn$
  select distinct on (f.starts_at) f.practitioner_id, f.starts_at, f.ends_at
    from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id, p_day) f
   where public.feature_effective(p_workspace_id, 'sessionAppointments')
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                   and m.status = 'active')
   order by f.starts_at, f.rank
$fn$;
revoke execute on function public.session_free_times_v1(uuid, uuid, uuid, date) from public, anon;
grant execute on function public.session_free_times_v1(uuid, uuid, uuid, date) to authenticated;

-- The next free times of [service] after [after], for [practitioner] or anyone: at most [n], from that day on, over the
-- booking window at most. Told with a refusal, so the person picks another at once.
create or replace function public.session_next_free_times(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid,
                                                          p_after timestamptz, p_n int)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_zone text;
  v_day date;
  v_last date;
  v_out jsonb := '[]'::jsonb;
begin
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  v_day := (p_after at time zone v_zone)::date;
  v_last := v_day + least(coalesce((public.session_booking_rules(p_workspace_id, p_service_id) ->> 'opens_days')::int, 0), 60);
  while v_day <= v_last and jsonb_array_length(v_out) < p_n loop
    select v_out || coalesce(jsonb_agg(jsonb_build_object('practitioner_id', x.practitioner_id, 'starts_at', x.starts_at,
                                                          'ends_at', x.ends_at) order by x.starts_at), '[]'::jsonb)
      into v_out
      from (select distinct on (f.starts_at) f.practitioner_id, f.starts_at, f.ends_at
              from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id, v_day) f
             where f.starts_at > p_after
             order by f.starts_at, f.rank
             limit p_n - jsonb_array_length(v_out)) x;
    v_day := v_day + 1;
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.session_next_free_times(uuid, uuid, uuid, timestamptz, int) from public, anon, authenticated;

-- ── 4. booking an appointment ───────────────────────────────────────────────────────────────────────────────────────
-- [member]'s appointment for [service] at [starts_at] with [practitioner] or, null, anyone: the session of capacity one and
-- the booking in it, in one transaction; or a refusal with the next free times.
create or replace function public.book_appointment_once(p_workspace_id uuid, p_request_id uuid, p_service_id uuid,
                                                        p_practitioner_id uuid, p_starts_at timestamptz, p_member_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_zone text;
  v_t record;
  f record;
  r record;
  v_s public.sessions;
  v_b public.session_bookings;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  if p_request_id is null or p_service_id is null or p_starts_at is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', 'appointment', auth.uid(), p_service_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at,
                  p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this service is not booked as an appointment');
  end if;
  <<practitioners>>
  for f in
    select x.practitioner_id, x.starts_at, x.ends_at
      from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id,
                                          (p_starts_at at time zone v_zone)::date) x
     where x.starts_at = p_starts_at
     order by x.rank
  loop
    for r in
      select rm.id, rm.name from public.session_rooms rm join public.services s on s.workspace_id = rm.workspace_id and s.id = p_service_id
       where rm.workspace_id = p_workspace_id and rm.retired_at is null and coalesce(s.delivery, 'on_site') <> 'online'
         and (s.room_kind is null or lower(btrim(rm.kind)) = lower(btrim(s.room_kind)))
      union all
      select null::uuid, null::text from public.services s
       where s.workspace_id = p_workspace_id and s.id = p_service_id and s.delivery = 'online'
      order by 2 nulls first, 1
    loop
      begin
        insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                                     buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin, state)
        values (p_workspace_id, p_service_id, f.practitioner_id, r.id, f.starts_at, f.ends_at, v_t.buffer_before,
                v_t.buffer_after, tstzrange(f.starts_at, f.starts_at, '[)'), 1, 'appointment', 'scheduled')
        returning * into v_s;
        exit practitioners;
      exception when exclusion_violation or sqlstate 'DKO02' or sqlstate 'DKO15' then
        -- taken meanwhile (another booking committed first, or a place booking holds the room): the next one
        v_s := null;
      end;
    end loop;
  end loop;
  if v_s.id is null then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'taken',
      'next', public.session_next_free_times(p_workspace_id, p_service_id, p_practitioner_id, p_starts_at, 5)),
      'this time is not free');
  end if;
  v_b := public.session_book_core(p_workspace_id, v_s.id, p_member_id, false);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id, 'state', v_b.state,
    'session_id', v_s.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id, 'starts_at', v_s.starts_at,
    'ends_at', v_s.ends_at, 'rule_version', v_b.rule_version, 'cancel_deadline', v_b.cancel_deadline, 'replayed', false));
end;
$fn$;
revoke execute on function public.book_appointment_once(uuid, uuid, uuid, uuid, timestamptz, uuid) from public, anon;
grant execute on function public.book_appointment_once(uuid, uuid, uuid, uuid, timestamptz, uuid) to authenticated;

select public.set_deskilo_schema_version(1176);
