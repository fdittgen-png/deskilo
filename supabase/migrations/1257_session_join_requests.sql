-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row and the studio kind proposing it; five settings; one nullable column on services and one on
--  sessions; one new table; two notice kinds and one event type; five new commands and two reads; the booking core, the
--  notice judge and the dispatcher patched at one anchor each; the request operations widened. An app of the last
--  release books as before: with the feature off, or a class left to be booked directly, every booking path answers what
--  it answered, and it reads the new entries as types it does not know)
--
-- A class or a course one joins on request: the person sends a request, the business accepts or declines it.
--   * The way to join: `direct` (a place is booked) or `request` (a request is sent), the business's default in
--     sessions.join_mode, overridden per service (services.session_join) and per session (sessions.join_mode). With
--     sessionRequests off every class is joined directly. A course follows its first occurrence to come.
--   * session_join_requests: one request of one person for one session, or for one course and all its occurrences.
--     States requested -> accepted | declined | withdrawn | lapsed; one open request per person and session or course.
--     A request holds no place while it waits (the owner's decision): nothing is counted against
--     the capacity until it is accepted, so direct bookings are never overfilled by requests.
--   * session_join_request_send_v1: the person themselves or whoever books for them (session_may_act_for), with an
--     optional message of at most sessions.request_message_max characters, until sessions.request_close_hours before
--     the start. The request lapses then.
--   * session_join_request_decide_v1: accepted, the person is booked by the booking core in the same transaction, its
--     capacity, entitlement and deadlines judged again; a full class refuses the acceptance or puts the person on the
--     waiting list (sessions.request_when_full). A course is booked whole or not at all. Declined, with an optional
--     reason. Who decides: whoever books for anyone (manageReservations or manageServices, the right a booking for
--     another person needs), and, where sessions.request_deciders says so, the practitioner of the session (of every
--     occurrence of a course) for their own sessions only. Nobody decides a request they sent or a request for
--     themselves; an assistant never decides. Who decided and when is kept by the decision audit: an event of type
--     session_join_request, decided as it is written, and its event_decisions row.
--   * session_join_request_withdraw_v1: the person, or whoever books for them, while the request waits.
--   * session_join_requests_lapse_tick (every minute, on the server clock): a request still waiting at its lapse time
--     lapses once; the audit records the system's decision.
--   * The person is told each decision through the session notices: session_request_accepted (naming the place or the
--     waiting entry it gave) and session_request_declined (with the reason). The booked notice of a place given by an
--     accepted request is not sent besides.
--   * Every command takes a request id and answers it again unchanged (session_requests); session_request_outcome reads
--     the answer of a request whose answer was lost.
-- Lock order of every command: the person's lock, then the sessions (in start order), then the request.
-- Refusals: DKN01 the feature is off; DKO08 send and decide (reason: not_allowed, not_bookable, request_direct,
-- request_needed, requests_closed, already_booked, request_waiting, message_too_long, own_request, request_decided,
-- request_full, reason_too_long, and the booking core's own); DKO09 withdraw (reason: unknown, request_decided); DKO10 a
-- request id already holds another request; DKO01 a way to join that does not exist.

-- ── 1. the feature ──────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('sessionRequests', 'sessions', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.sessionRequests', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.sessions"],"process":"membershipCommerce"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin association template names every feature, sessionRequests among them (dart run tool/build_builtin_templates.dart)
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- the money level's invoices step lists sessionRequests (dart run tool/build_setup_steps.dart)
-- restates 1253
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments","oneTimeCustomers","sessionRequests"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- the studio kind proposes the classes on request with the sessions
update public.business_kinds
   set feature_profile = feature_profile || '{"sessionRequests": true}'::jsonb
 where code = 'studio';

-- ── 2. the settings ─────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.join_mode', 'enum', '"direct"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["direct","request"]'::jsonb, 'class requests', 'How a person joins a class or a course whose service sets no way of its own: direct = they book a place; request = they send a request the business accepts or declines. A session may set its own.'),
('sessions.request_close_hours', 'int', '24'::jsonb, 0, 720, 'hours', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'class requests', 'How many hours before the start no request is sent any more; a request still waiting then lapses.'),
('sessions.request_message_max', 'int', '280'::jsonb, 0, 2000, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'class requests', 'How many characters the message sent with a request may hold. 0 sends no message.'),
('sessions.request_deciders', 'enum', '"staff"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["staff","staff_and_practitioner"]'::jsonb, 'class requests', 'Who accepts or declines a request: staff = whoever books for anyone; staff_and_practitioner = also the practitioner of the session, for their own sessions.'),
('sessions.request_when_full', 'enum', '"refuse"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["refuse","waiting"]'::jsonb, 'class requests', 'What accepting a request does when the class is full: refuse = the acceptance is refused and the request keeps waiting; waiting = the person goes on the waiting list.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- audience: all row readers (how a service's classes are joined is as readable as its duration)
alter table public.services
  add column if not exists session_join text check (session_join in ('direct', 'request'));
-- audience: all row readers (how a session is joined is as readable as its start)
alter table public.sessions
  add column if not exists join_mode text check (join_mode in ('direct', 'request'));
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that both tables have a new column
alter function public.system_columns_stamp() cost 100;

-- How [p_s] is joined: its own way, else its service's, else the business's; `direct` while the requests are off.
create or replace function public.session_join_mode(p_s public.sessions)
returns text language sql stable security definer set search_path = public as $fn$
  select case when not public.feature_effective(p_s.workspace_id, 'sessionRequests') then 'direct'
              else coalesce(p_s.join_mode, sv.session_join,
                            public.setting_value(p_s.workspace_id, 'sessions.join_mode') #>> '{}', 'direct') end
    from public.services sv where sv.workspace_id = p_s.workspace_id and sv.id = p_s.service_id
$fn$;
revoke execute on function public.session_join_mode(public.sessions) from public, anon, authenticated;

-- Sets how session [p_session_id] is joined: `direct`, `request`, or null to follow its service. Whoever manages the
-- services sets it, as they set the session itself.
create or replace function public.session_join_mode_set_v1(p_workspace_id uuid, p_session_id uuid, p_mode text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_s public.sessions;
begin
  if not public.feature_effective(p_workspace_id, 'sessionRequests') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'not allowed to change how this session is joined');
  end if;
  if p_mode is not null and p_mode not in ('direct', 'request') then
    perform public.refuse('DKO01', '{"reason": "join_mode"}'::jsonb, 'a session is joined directly or on request');
  end if;
  update public.sessions set join_mode = p_mode
   where workspace_id = p_workspace_id and id = p_session_id
  returning * into v_s;
  if v_s.id is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'no such session');
  end if;
  return jsonb_build_object('session_id', v_s.id, 'join_mode', v_s.join_mode, 'effective', public.session_join_mode(v_s));
end;
$fn$;
revoke execute on function public.session_join_mode_set_v1(uuid, uuid, text) from public, anon;
grant execute on function public.session_join_mode_set_v1(uuid, uuid, text) to authenticated;

-- ── 3. the requests ─────────────────────────────────────────────────────────────────────────────────────────────────
create table public.session_join_requests (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  -- one session, or one course and all its occurrences
  session_id uuid,
  course_series_id uuid,
  -- the person who would join, and the member who sent the request for them (themselves or staff)
  member_id uuid not null,
  requested_by uuid,
  state text not null default 'requested' check (state in ('requested', 'accepted', 'declined', 'withdrawn', 'lapsed')),
  message text check (char_length(message) <= 2000),
  -- when a request still waiting lapses: the setting's hours before the start, fixed when it is sent
  lapses_at timestamptz not null,
  decided_at timestamptz,
  decided_by uuid,
  decline_reason text check (char_length(decline_reason) <= 500),
  -- what an accepted request gave: the place (or the waiting entry) of a session, the enrolment of a course
  booking_id uuid,
  enrolment_id uuid,
  outcome text check (outcome in ('booked', 'waiting')),
  -- the decision's audit entry
  event_id uuid,
  check ((session_id is null) <> (course_series_id is null)),
  check ((state = 'requested') = (decided_at is null)),
  check ((state = 'accepted') = (outcome is not null)),
  unique (workspace_id, id),
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id),
  foreign key (workspace_id, course_series_id) references public.session_course_series (workspace_id, id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id),
  foreign key (workspace_id, requested_by) references public.members (workspace_id, id),
  foreign key (workspace_id, decided_by) references public.members (workspace_id, id),
  foreign key (workspace_id, booking_id) references public.session_bookings (workspace_id, id),
  foreign key (workspace_id, enrolment_id) references public.session_enrolments (workspace_id, id),
  foreign key (event_id) references public.events (id) on delete set null
);
select public.ensure_system_columns('session_join_requests');
select public.ensure_table_guards('public.session_join_requests', array['manageReservations', 'manageServices']);
-- one open request per person and session, and per person and course
create unique index session_join_requests_one_open_session
  on public.session_join_requests (workspace_id, session_id, member_id) where state = 'requested' and session_id is not null;
create unique index session_join_requests_one_open_course
  on public.session_join_requests (workspace_id, course_series_id, member_id)
  where state = 'requested' and course_series_id is not null;
create index session_join_requests_lapse on public.session_join_requests (lapses_at) where state = 'requested';

alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check
    check (operation in ('book', 'cancel', 'check_in', 'attendance', 'late_check_in', 'walk_in', 'book_for_client',
                         'substitute', 'give_back', 'reassign', 'join_request', 'join_decide', 'join_withdraw'));

-- The sessions request [p_r] is about: its session, or its course's scheduled occurrences still to start, in start
-- order.
create or replace function public.session_join_request_sessions(p_r public.session_join_requests)
returns setof public.sessions language sql stable security definer set search_path = public as $fn$
  select s.* from public.sessions s
   where s.workspace_id = p_r.workspace_id
     and (s.id = p_r.session_id
          or (p_r.course_series_id is not null and s.course_series_id = p_r.course_series_id and s.state = 'scheduled'
              and s.starts_at > now()))
   order by s.starts_at, s.id
$fn$;
revoke execute on function public.session_join_request_sessions(public.session_join_requests) from public, anon, authenticated;

-- Whether the caller decides request [p_r]: whoever books for anyone, or, where the business lets the practitioner
-- decide, the member who teaches the session (every occurrence of a course). An assistant never decides.
create or replace function public.session_join_decider(p_r public.session_join_requests)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not public.mcp_is_delegated()
     and (public.session_books_for_anyone(p_r.workspace_id)
          or (public.setting_value(p_r.workspace_id, 'sessions.request_deciders') #>> '{}' = 'staff_and_practitioner'
              and (select coalesce(bool_and(coalesce(m.user_id = auth.uid() and m.status = 'active' and p.retired_at is null,
                                                     false)), false)
                     from public.session_join_request_sessions(p_r) s
                     join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = s.practitioner_id
                     left join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id)))
$fn$;
revoke execute on function public.session_join_decider(public.session_join_requests) from public, anon, authenticated;

-- Takes the person's lock, then the sessions of request [p_r], then the request itself; answers the request as it is.
create or replace function public.session_join_request_lock(p_r public.session_join_requests)
returns public.session_join_requests language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_r public.session_join_requests;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_r.member_id::text, 0));
  perform 1 from public.sessions s
   where s.id in (select x.id from public.session_join_request_sessions(p_r) x)
   order by s.starts_at, s.id for update;
  select * into v_r from public.session_join_requests r where r.id = p_r.id for update;
  return v_r;
end;
$fn$;
revoke execute on function public.session_join_request_lock(public.session_join_requests) from public, anon, authenticated;

-- ── 4. telling the person ───────────────────────────────────────────────────────────────────────────────────────────
-- audience: the person told, and whoever manages the services (as session_notices since 1078)
alter table public.session_notices drop constraint if exists session_notices_kind_check;
alter table public.session_notices drop constraint if exists session_notices_booking_named;
alter table public.session_notices
  add constraint session_notices_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                    'session_request_accepted', 'session_request_declined')),
  -- a declined request gave no place: its notice names none
  add constraint session_notices_booking_named
    check (booking_id is not null
           or kind in ('session_below_minimum', 'session_pass_ending', 'session_request_declined'));

alter table public.session_notice_deliveries drop constraint if exists session_notice_deliveries_kind_check;
alter table public.session_notice_deliveries
  add constraint session_notice_deliveries_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                    'session_request_accepted', 'session_request_declined'));

do $types$
declare
  r record;
  v_def text;
  v_type text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    foreach v_type in array array['session_request_accepted', 'session_request_declined', 'session_join_request'] loop
      select pg_get_constraintdef(oid) into v_def from pg_constraint
       where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
      if v_def is null or position('CHECK (' in v_def) <> 1 then
        raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
      end if;
      if position(quote_literal(v_type) in v_def) = 0 then
        execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
        execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
          || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, v_type));
      end if;
    end loop;
  end loop;
end
$types$;

-- the two notices are told, never decided, and read by the person told alone; the audit entry is written decided and
-- read, beyond the person it is about and who decided, by whoever books for anyone
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('session_join_request', false, '{manageReservations,manageServices}'),
('session_request_accepted', false, '{}'),
('session_request_declined', false, '{}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- one account entry per notice, whatever its kind
drop index if exists public.events_session_notice_once;
create unique index events_session_notice_once on public.events ((payload ->> 'notice_id'))
  where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved',
                 'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                 'session_request_accepted', 'session_request_declined');

-- Queues the notice of the decision on request [p_r] for its person, once per request, while the notices are on: an
-- accepted request names the place or the waiting entry it gave, a declined one its reason.
create or replace function public.session_join_notice(p_r public.session_join_requests)
returns void language sql volatile security definer set search_path = public as $fn$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion, revision, due_at,
                                      facts)
  select p_r.workspace_id,
         case p_r.state when 'accepted' then 'session_request_accepted' else 'session_request_declined' end,
         case when p_r.state = 'accepted' then p_r.booking_id end,
         s.id, p_r.member_id, p_r.id::text, s.revision, now(),
         jsonb_strip_nulls(jsonb_build_object('join_request_id', p_r.id, 'outcome', p_r.outcome,
                                              'reason', p_r.decline_reason, 'course_series_id', p_r.course_series_id))
    from public.sessions s
   where s.workspace_id = p_r.workspace_id
     -- the session the place was given in, else the request's (a course's first occurrence)
     and s.id = coalesce((select b.session_id from public.session_bookings b where b.id = p_r.booking_id),
                         p_r.session_id,
                         (select x.id from public.sessions x
                           where x.workspace_id = p_r.workspace_id and x.course_series_id = p_r.course_series_id
                           order by x.starts_at, x.id limit 1))
     and p_r.state in ('accepted', 'declined')
     and public.feature_effective(p_r.workspace_id, 'sessionNotices')
  on conflict do nothing
$fn$;
revoke execute on function public.session_join_notice(public.session_join_requests) from public, anon, authenticated;

-- Writes the audit entry of the decision on request [p_r] (a decided event and its decision row) and answers its id.
-- [p_decider] null: the system decided (a lapse).
create or replace function public.session_join_audit(p_r public.session_join_requests, p_decider uuid)
returns uuid language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_event uuid;
begin
  select * into v_s from public.session_join_request_sessions(p_r) limit 1;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values (p_r.workspace_id, 'session_join_request', case when p_r.state = 'accepted' then 'approved' else 'rejected' end,
          coalesce(p_decider, p_r.requested_by, p_r.member_id), p_r.member_id,
          jsonb_strip_nulls(jsonb_build_object(
            'join_request_id', p_r.id, 'session_id', p_r.session_id, 'course_series_id', p_r.course_series_id,
            'service', (select v.name from public.services v where v.workspace_id = p_r.workspace_id and v.id = v_s.service_id),
            'starts_at', v_s.starts_at, 'state', p_r.state, 'outcome', p_r.outcome, 'reason', p_r.decline_reason)),
          case p_r.state when 'accepted' then 'confirmed' when 'declined' then 'rejected' else 'expired' end, now())
  returning id into v_event;
  insert into public.event_decisions (event_id, member_id, decision, decided_by_system)
  values (v_event, p_decider, case when p_r.state = 'accepted' then 'accept' else 'reject' end, p_decider is null);
  return v_event;
end;
$fn$;
revoke execute on function public.session_join_audit(public.session_join_requests, uuid) from public, anon, authenticated;

-- ── 5. booking directly a class that takes requests ─────────────────────────────────────────────────────────────────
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
  -- a class joined on request books nobody directly but through its acceptance; whoever books for anyone and a person
  -- added at the door book as before
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.session_book_core(uuid, uuid, uuid, boolean, boolean, timestamptz)'::regprocedure),
    $o$  v_version := public.session_rule_version(p_workspace_id, v_s.service_id);
$o$,
    $n$  if not p_at_door and public.session_join_mode(v_s) = 'request'
     and coalesce(current_setting('deskilo.session_join_accepting', true), '') <> 'on'
     and not public.session_books_for_anyone(p_workspace_id) then
    perform public.refuse('DKO08', '{"reason": "request_needed"}'::jsonb, 'This class takes requests — send a request');
  end if;
  v_version := public.session_rule_version(p_workspace_id, v_s.service_id);
$n$);
  if v_def is null then
    raise exception '1257: session_book_core anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the place an accepted request gave is told by the decision's notice, not a second time as booked
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.session_notice_drop_reason(public.session_notices)'::regprocedure),
    $o$  elsif p_n.kind in ('session_booked', 'session_booked_late') then
$o$,
    $n$  elsif p_n.kind = 'session_booked'
        and exists (select 1 from public.session_join_requests r
                     where r.workspace_id = p_n.workspace_id and r.state = 'accepted'
                       and (r.booking_id = v_b.id or (r.enrolment_id is not null and r.enrolment_id = v_b.enrolment_id))) then
    return 'superseded';
  elsif p_n.kind in ('session_booked', 'session_booked_late') then
$n$);
  if v_def is null then
    raise exception '1257: session_notice_drop_reason anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

end
$patch$;

-- The session notices job, whole: as the live function stands (1167 patched since), and for the two decision kinds an account entry that says what the
-- decision was (`request`), kept once per notice like the others.
-- restates 1167: 8 of 96 lines change
-- restates 1167: 4 of 96 lines change
create or replace function public.session_notices_dispatch(p_limit integer default 200)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_n public.session_notices;
  v_d public.session_notice_deliveries;
  v_b public.session_bookings;
  v_s public.sessions;
  v_reason text;
  v_event uuid;
  v_answered int;
  v_retried int := 0;
  v_reminders int := 0;
  v_sent int := 0;
  v_dropped int := 0;
begin
  v_answered := public.session_notice_reconcile();
  perform public.session_pass_endings_queue(p_limit);

  for v_d in select * from public.session_notice_deliveries d
              where d.state = 'retry' and d.next_attempt_at <= now()
              order by d.next_attempt_at limit p_limit for update skip locked
  loop
    select * into v_n from public.session_notices n where n.id = v_d.notice_id;
    if public.session_notice_drop_reason(v_n) is not null then
      update public.session_notice_deliveries set state = 'dropped', next_attempt_at = null where id = v_d.id;
    else
      perform public.session_notice_push(v_d.id);
      v_retried := v_retried + 1;
    end if;
  end loop;

  -- a reminder the queue lacks: a moved session's next one, or a booking older than the queue
  for v_b in
    select b.* from public.session_bookings b
      join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
     cross join lateral (select (public.setting_value(b.workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::int as lead) l
     where b.state = 'booked' and s.state = 'scheduled'
       and s.starts_at > now()
       and l.lead > 0 and s.starts_at - make_interval(mins => l.lead) <= now()
       and b.created_datetime < s.starts_at - make_interval(mins => l.lead)
       and not exists (select 1 from public.session_notices n
                        where n.workspace_id = b.workspace_id and n.booking_id = b.id and n.kind = 'session_reminder'
                          and n.occasion = public.session_reminder_occasion(s))
       and public.feature_effective(b.workspace_id, 'sessionNotices')
     order by s.starts_at limit p_limit
  loop
    perform public.session_reminder_enqueue(v_b);
    v_reminders := v_reminders + 1;
  end loop;

  for v_n in select * from public.session_notices q
              where q.state = 'queued' and q.due_at <= now()
              order by q.due_at limit p_limit for update skip locked
  loop
    v_reason := public.session_notice_drop_reason(v_n);
    if v_reason is not null then
      update public.session_notices set state = 'dropped', dropped_reason = v_reason, decided_at = now() where id = v_n.id;
      v_dropped := v_dropped + 1;
      continue;
    end if;
    select * into v_s from public.sessions s where s.workspace_id = v_n.workspace_id and s.id = v_n.session_id;
    select * into v_b from public.session_bookings b where b.workspace_id = v_n.workspace_id and b.id = v_n.booking_id;
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_n.workspace_id, v_n.kind, 'created', v_n.member_id, v_n.member_id,
            jsonb_strip_nulls(jsonb_build_object(
              'notice_id', v_n.id, 'session_id', v_n.session_id, 'booking_id', v_n.booking_id,
              'service_id', v_s.service_id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'revision', v_n.revision,
              'offered_until', case when v_n.kind = 'session_place_offered' then v_b.offered_until end,
              'reason', case when v_n.kind = 'session_called_off' then v_s.state_reason end,
              'paid_back', case when v_n.kind = 'session_called_off' then v_n.facts ? 'paid_kind' end,
              'entitlement_id', v_n.entitlement_id, 'pass', v_n.facts ->> 'pass',
              'valid_until', v_n.facts ->> 'valid_until',
              'request', case when v_n.kind in ('session_request_accepted', 'session_request_declined') then v_n.facts end)),
            'applied')
    on conflict ((payload ->> 'notice_id'))
      where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved',
                     'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                     'session_request_accepted', 'session_request_declined')
      do nothing
    returning id into v_event;
    insert into public.session_notice_deliveries (workspace_id, notice_id, member_id, kind, channel, revision, state, event_id)
    values (v_n.workspace_id, v_n.id, v_n.member_id, v_n.kind, 'feed', v_n.revision, 'delivered', v_event),
           (v_n.workspace_id, v_n.id, v_n.member_id, v_n.kind, 'push', v_n.revision, 'pending', v_event)
    on conflict (workspace_id, notice_id, member_id, kind, channel) do nothing;
    update public.session_notices set state = 'sent', event_id = v_event, delivered_at = now(), decided_at = now()
     where id = v_n.id;
    select * into v_d from public.session_notice_deliveries d
     where d.workspace_id = v_n.workspace_id and d.notice_id = v_n.id and d.channel = 'push';
    perform public.session_notice_push(v_d.id);
    v_sent := v_sent + 1;
  end loop;

  return jsonb_build_object('answered', v_answered, 'retried', v_retried, 'reminders_queued', v_reminders,
                            'sent', v_sent, 'dropped', v_dropped);
end;
$fn$;
revoke execute on function public.session_notices_dispatch(integer) from public, anon, authenticated;

-- ── 6. sending ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- A request of [p_member_id] (the caller's own member when null) to join session [p_session_id] or course
-- [p_course_series_id], with an optional [p_message]. Answers the open request.
create or replace function public.session_join_request_send_v1(
  p_workspace_id uuid,
  p_request_id uuid,
  p_session_id uuid,
  p_course_series_id uuid default null,
  p_member_id uuid default null,
  p_message text default null
)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_me uuid;
  v_member uuid;
  v_probe public.session_join_requests;
  v_s public.sessions;
  v_close int := (public.setting_value(p_workspace_id, 'sessions.request_close_hours') #>> '{}')::int;
  v_max int := (public.setting_value(p_workspace_id, 'sessions.request_message_max') #>> '{}')::int;
  v_message text := nullif(btrim(p_message), '');
  v_r public.session_join_requests;
begin
  if not public.feature_effective(p_workspace_id, 'sessions')
     or not public.feature_effective(p_workspace_id, 'sessionRequests') then
    perform public.refuse('DKN01', null, 'the class requests are off');
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  v_member := coalesce(p_member_id, v_me);
  if p_request_id is null or (p_session_id is null) = (p_course_series_id is null) or v_member is null
     or not public.session_may_act_for(p_workspace_id, v_member) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to send a request for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'join_request',
    md5(concat_ws('|', auth.uid(), p_session_id, p_course_series_id, v_member, v_message)));
  if v_done is not null then
    return v_done;
  end if;
  -- the person's lock, then the sessions, as every booking command takes them
  v_probe.workspace_id := p_workspace_id;
  v_probe.session_id := p_session_id;
  v_probe.course_series_id := p_course_series_id;
  v_probe.member_id := v_member;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_member::text, 0));
  perform 1 from public.sessions s
   where s.id in (select x.id from public.session_join_request_sessions(v_probe) x)
   order by s.starts_at, s.id for update;
  select * into v_s from public.session_join_request_sessions(v_probe) limit 1;
  if v_s.id is null or v_s.state <> 'scheduled' then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this session cannot be booked');
  end if;
  if public.session_join_mode(v_s) <> 'request' then
    perform public.refuse('DKO08', '{"reason": "request_direct"}'::jsonb, 'This class is booked directly — book a place');
  end if;
  if now() >= v_s.starts_at - make_interval(hours => v_close) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'requests_closed', 'hours', v_close),
      format('Requests close %s hours before the start', v_close));
  end if;
  if exists (select 1 from public.session_bookings b
              where b.workspace_id = p_workspace_id and b.member_id = v_member and b.state <> 'cancelled'
                and b.session_id in (select x.id from public.session_join_request_sessions(v_probe) x)) then
    perform public.refuse('DKO08', '{"reason": "already_booked"}'::jsonb, 'this person already has a place in this class');
  end if;
  if exists (select 1 from public.session_join_requests r
              where r.workspace_id = p_workspace_id and r.member_id = v_member and r.state = 'requested'
                and (r.session_id = p_session_id or r.course_series_id = p_course_series_id)) then
    perform public.refuse('DKO08', '{"reason": "request_waiting"}'::jsonb, 'Your request is already waiting');
  end if;
  if char_length(v_message) > v_max then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'message_too_long', 'max', v_max),
      'the message is too long');
  end if;
  insert into public.session_join_requests (workspace_id, session_id, course_series_id, member_id, requested_by, message,
                                            lapses_at)
  values (p_workspace_id, p_session_id, p_course_series_id, v_member, v_me, v_message,
          v_s.starts_at - make_interval(hours => v_close))
  returning * into v_r;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('join_request_id', v_r.id,
    'state', v_r.state, 'lapses_at', v_r.lapses_at, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_join_request_send_v1(uuid, uuid, uuid, uuid, uuid, text) from public, anon;
grant execute on function public.session_join_request_send_v1(uuid, uuid, uuid, uuid, uuid, text) to authenticated;

-- ── 7. deciding ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- Accepts ([p_accept]) or declines request [p_join_request_id], with an optional [p_reason]. Accepted, the person is
-- booked by the booking core in this transaction, judged again; a full class refuses the acceptance, or puts the
-- person on the waiting list where sessions.request_when_full says so. A course is booked whole or not at all.
create or replace function public.session_join_request_decide_v1(
  p_workspace_id uuid,
  p_request_id uuid,
  p_join_request_id uuid,
  p_accept boolean,
  p_reason text default null
)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_me public.members;
  v_r public.session_join_requests;
  v_reason text := nullif(btrim(p_reason), '');
  v_b public.session_bookings;
  v_first public.session_bookings;
  v_enrolment uuid;
  v_session uuid;
  v_count int := 0;
  v_detail text;
  v_event uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions')
     or not public.feature_effective(p_workspace_id, 'sessionRequests') then
    perform public.refuse('DKN01', null, 'the class requests are off');
  end if;
  select * into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select * into v_r from public.session_join_requests r where r.workspace_id = p_workspace_id and r.id = p_join_request_id;
  if p_request_id is null or p_accept is null or v_r.id is null or v_me.id is null
     or not public.session_join_decider(v_r) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to decide this request');
  end if;
  -- nobody approves their own request: neither the person it is for nor who sent it
  if v_me.id = v_r.member_id or v_me.id is not distinct from v_r.requested_by then
    perform public.refuse('DKO08', '{"reason": "own_request"}'::jsonb, 'nobody decides their own request');
  end if;
  if char_length(v_reason) > 500 then
    perform public.refuse('DKO08', '{"reason": "reason_too_long", "max": 500}'::jsonb, 'the reason is too long');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'join_decide',
    md5(concat_ws('|', auth.uid(), p_join_request_id, p_accept, v_reason)));
  if v_done is not null then
    return v_done;
  end if;
  v_r := public.session_join_request_lock(v_r);
  -- accepted, declined, withdrawn or lapsed meanwhile: one outcome, the first
  if v_r.state <> 'requested' then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'request_decided', 'state', v_r.state),
      'this request was already answered or withdrawn');
  end if;
  if p_accept then
    if exists (select 1 from public.session_bookings b
                where b.workspace_id = p_workspace_id and b.member_id = v_r.member_id and b.state <> 'cancelled'
                  and b.session_id in (select x.id from public.session_join_request_sessions(v_r) x)) then
      perform public.refuse('DKO08', '{"reason": "already_booked"}'::jsonb, 'this person already has a place in this class');
    end if;
    -- the acceptance is the one way in: the booking core lets it through for this transaction only
    perform set_config('deskilo.session_join_accepting', 'on', true);
    begin
      if v_r.session_id is not null then
        v_b := public.session_book_core(p_workspace_id, v_r.session_id, v_r.member_id,
          (public.setting_value(p_workspace_id, 'sessions.request_when_full') #>> '{}') = 'waiting');
        v_first := v_b;
      else
        insert into public.session_enrolments (workspace_id, course_series_id, member_id)
        values (p_workspace_id, v_r.course_series_id, v_r.member_id) returning id into v_enrolment;
        for v_session in select x.id from public.session_join_request_sessions(v_r) x loop
          v_b := public.session_book_core(p_workspace_id, v_session, v_r.member_id, false);
          update public.session_bookings set enrolment_id = v_enrolment where id = v_b.id returning * into v_b;
          if v_count = 0 then
            v_first := v_b;
          end if;
          v_count := v_count + 1;
        end loop;
        if v_count = 0 then
          perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this course has no session to book');
        end if;
      end if;
    exception when sqlstate 'DKO08' then
      get stacked diagnostics v_detail = pg_exception_detail;
      -- a full class (one full occurrence of a course) is the request's own refusal; any other is the booking's
      if v_detail is not null and v_detail like '{%' and (v_detail::jsonb ->> 'reason') = 'full' then
        perform public.refuse('DKO08', '{"reason": "request_full"}'::jsonb,
          'The class is full — your request was not accepted');
      end if;
      raise;
    end;
    perform set_config('deskilo.session_join_accepting', 'off', true);
    update public.session_join_requests
       set state = 'accepted', decided_at = now(), decided_by = v_me.id, booking_id = v_first.id,
           enrolment_id = v_enrolment, outcome = case when v_first.state = 'waiting' then 'waiting' else 'booked' end
     where id = v_r.id
    returning * into v_r;
  else
    update public.session_join_requests
       set state = 'declined', decided_at = now(), decided_by = v_me.id, decline_reason = v_reason
     where id = v_r.id
    returning * into v_r;
  end if;
  v_event := public.session_join_audit(v_r, v_me.id);
  update public.session_join_requests set event_id = v_event where id = v_r.id returning * into v_r;
  perform public.session_join_notice(v_r);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object(
    'join_request_id', v_r.id, 'state', v_r.state, 'outcome', v_r.outcome, 'booking_id', v_r.booking_id,
    'enrolment_id', v_r.enrolment_id, 'waiting_position', v_first.waiting_position, 'event_id', v_event))
    || '{"replayed": false}'::jsonb);
end;
$fn$;
revoke execute on function public.session_join_request_decide_v1(uuid, uuid, uuid, boolean, text) from public, anon;
grant execute on function public.session_join_request_decide_v1(uuid, uuid, uuid, boolean, text) to authenticated;

-- ── 8. withdrawing ──────────────────────────────────────────────────────────────────────────────────────────────────
-- The person, or whoever books for them, withdraws request [p_join_request_id] while it waits.
create or replace function public.session_join_request_withdraw_v1(p_workspace_id uuid, p_request_id uuid,
                                                                   p_join_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_r public.session_join_requests;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select * into v_r from public.session_join_requests r where r.workspace_id = p_workspace_id and r.id = p_join_request_id;
  if p_request_id is null or v_r.id is null or not public.session_may_act_for(p_workspace_id, v_r.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such request');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'join_withdraw',
    md5(concat_ws('|', auth.uid(), p_join_request_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_r := public.session_join_request_lock(v_r);
  if v_r.state <> 'requested' then
    perform public.refuse('DKO09', jsonb_build_object('reason', 'request_decided', 'state', v_r.state),
      'this request was already answered or withdrawn');
  end if;
  update public.session_join_requests
     set state = 'withdrawn', decided_at = now(),
         decided_by = (select m.id from public.members m
                        where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
   where id = v_r.id
  returning * into v_r;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('join_request_id', v_r.id,
    'state', v_r.state, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_join_request_withdraw_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.session_join_request_withdraw_v1(uuid, uuid, uuid) to authenticated;

-- ── 9. the lapse job ────────────────────────────────────────────────────────────────────────────────────────────────
-- On the server's clock: each request still waiting at its lapse time lapses, under the same locks as a decision, and
-- the audit records the system's decision. Run again, it finds nothing more to do. Answers how many lapsed.
create or replace function public.session_join_requests_lapse_tick()
returns int language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_r public.session_join_requests;
  v_count int := 0;
begin
  for v_r in select * from public.session_join_requests r
              where r.state = 'requested' and r.lapses_at <= now() order by r.lapses_at, r.id
  loop
    v_r := public.session_join_request_lock(v_r);
    continue when v_r.state <> 'requested';
    update public.session_join_requests set state = 'lapsed', decided_at = now() where id = v_r.id returning * into v_r;
    update public.session_join_requests set event_id = public.session_join_audit(v_r, null) where id = v_r.id;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$fn$;
revoke execute on function public.session_join_requests_lapse_tick() from public, anon, authenticated;
grant execute on function public.session_join_requests_lapse_tick() to service_role;

do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('deskilo-session-join-requests')
      where exists (select 1 from cron.job where jobname = 'deskilo-session-join-requests');
    perform cron.schedule('deskilo-session-join-requests', '* * * * *',
      $job$select public.session_join_requests_lapse_tick()$job$);
  else
    raise notice 'pg_cron unavailable: an operator runs session_join_requests_lapse_tick() instead';
  end if;
end
$cron$;

-- ── 10. reading ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- The requests the caller decides that still wait (of session [p_session_id] only, when given), or with [p_mine] the
-- caller's own requests for sessions to come: [{id, session_id, course_series_id, member_id, person, state, message,
-- lapses_at, sent_at, decided_at, reason, outcome, service, starts_at, may_decide}], oldest first.
create or replace function public.session_join_requests_v1(p_workspace_id uuid, p_session_id uuid default null,
                                                           p_mine boolean default false)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessionRequests') then
    return '[]'::jsonb;
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then
    return '[]'::jsonb;
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', r.id, 'session_id', r.session_id, 'course_series_id', r.course_series_id, 'member_id', r.member_id,
             'person', coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
             'state', r.state, 'message', r.message, 'lapses_at', r.lapses_at, 'sent_at', r.created_datetime,
             'decided_at', r.decided_at, 'reason', r.decline_reason, 'outcome', r.outcome,
             'service', (select v.name from public.services v where v.workspace_id = s.workspace_id and v.id = s.service_id),
             'starts_at', s.starts_at, 'may_decide', public.session_join_decider(r) and v_me <> r.member_id
                                                     and v_me is distinct from r.requested_by)
           order by r.created_datetime, r.id)
      from public.session_join_requests r
      join public.members m on m.workspace_id = r.workspace_id and m.id = r.member_id
      cross join lateral (select x.* from public.session_join_request_sessions(r) x limit 1) s
     where r.workspace_id = p_workspace_id
       and (p_session_id is null or s.id = p_session_id or r.session_id = p_session_id)
       and case when p_mine then (r.member_id = v_me or r.requested_by = v_me) and s.starts_at > now()
                else r.state = 'requested' and public.session_join_decider(r) end), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_join_requests_v1(uuid, uuid, boolean) from public, anon;
grant execute on function public.session_join_requests_v1(uuid, uuid, boolean) to authenticated;

-- The answer a request to send, decide or withdraw already gave, for the caller who made it; null when it gave none
-- (never received, or refused: a refusal stores nothing and the same request may be sent again).
create or replace function public.session_request_outcome(p_workspace_id uuid, p_request_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select r.outcome || '{"replayed": true}'::jsonb from public.session_requests r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id
     and r.operation in ('join_request', 'join_decide', 'join_withdraw')
     and r.created_by_user = auth.uid() and r.outcome is not null
$fn$;
revoke execute on function public.session_request_outcome(uuid, uuid) from public, anon;
grant execute on function public.session_request_outcome(uuid, uuid) to authenticated;

-- ── 11. the export writes the requests whole under the services' right, as it writes the bookings ──────────────────
-- a person's own export reads theirs
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_join_requests', 'manageServices');
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('session_join_requests', 'session_join_requests', 'member_id', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1257);
