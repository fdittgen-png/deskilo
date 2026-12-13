-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one setting; one feature row with its template field, the builtin template and the setup levels naming it; session_notices gains the outbox columns and two kinds, the rows written before it
--  are closed as lapsed; four event types; three new tables; a trigger on session_bookings; the dispatcher on the
--  minute; event_type_view_permissions, event_type_waits_for_decision and export_my_data patched at one anchor each)
--
-- #3639 (v3, studio S10, first slice) -- a person who booked a session is told in their account and by push: booked,
-- a reminder before the start, a place held for them from the waiting list, a session called off.
--   * session_notices is the outbox. One row per thing to tell, written in the transaction that made it true (the
--     booking's trigger, the offer, the call-off), unique per booking, kind and occasion: a replay writes nothing more.
--     It carries the session revision it speaks about and when it is due (a reminder: the start less the lead time of
--     sessions.reminder_lead_minutes, kept as queued). session_notice() is the one command that enqueues.
--   * session_notices_dispatch (every minute): a due notice is judged again just before it is sent -- the feature, a
--     person still active with an account, the booking and the session as they are now, the occasion of a reminder
--     (revision and start: a moved session's reminder is superseded and the next one queued), the person's choice for
--     the optional kinds. A notice that fails it is dropped with its reason; one that passes becomes an account entry
--     (an `events` row of the notice's own type, once per notice) and a push delivery.
--   * session_notice_deliveries: one row per notice, recipient, kind and channel (feed, push), the delivery's key;
--     session_notice_attempts: each attempt and its outcome, appended. The push answer is reconciled from pg_net: the
--     devices reached is provider_accepted (not proof of receipt); a timeout after the request left, or a device the
--     push service did not answer for, is unknown and never sent again; a retryable failure is tried again after 2,
--     then 4 minutes, at most 3 attempts; anything else failed. The account entry stays whatever the push did, and a
--     notice never makes, undoes or repeats a booking.
--   * session_notice_choices: which optional kinds (booked, reminder) a person gets; no row is yes. Read and changed by
--     the person through session_notice_choices_v1 / session_notice_choice_set_v1; the job reads them.
-- Refusals: DKN01 the feature is off, or the caller is not an active member of the business or acts for an assistant.

-- ── 1. the lead time and the feature ────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.reminder_lead_minutes', 'int', '1440'::jsonb, 0, 10080, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session notices (#3639)', 'How many minutes before a session a person who booked it is reminded, in their account and by push. 0 sends no reminder. A reminder keeps the lead time it was queued under.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('sessionNotices', 'sessions', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.sessionNotices', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.sessions"],"process":"membershipCommerce"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin association template names every feature, sessionNotices among them (dart run tool/build_builtin_templates.dart)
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionNotices":false,"sessionPasses":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- the setup levels name sessionNotices in the money process, beside the session passes (dart run tool/build_setup_steps.dart)
-- restates 1139
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- ── 2. the outbox ───────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: the person told, and whoever manages the services (as session_notices since 1078)
alter table public.session_notices drop constraint if exists session_notices_kind_check;
alter table public.session_notices
  add constraint session_notices_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder')),
  add column if not exists revision int,
  add column if not exists due_at timestamptz not null default now(),
  add column if not exists state text not null default 'queued' check (state in ('queued', 'sent', 'dropped')),
  add column if not exists dropped_reason text
    check (dropped_reason in ('feature_off', 'no_recipient', 'declined', 'superseded', 'lapsed')),
  add column if not exists facts jsonb not null default '{}'::jsonb,
  add column if not exists event_id uuid,
  add column if not exists decided_at timestamptz;
alter table public.session_notices drop constraint if exists session_notices_dropped_reason_state;
alter table public.session_notices add constraint session_notices_dropped_reason_state
  check ((state = 'dropped') = (dropped_reason is not null));
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that session_notices has new columns
alter function public.system_columns_stamp() cost 100;

-- what was written before anything delivered is not sent now: closed as lapsed
update public.session_notices set state = 'dropped', dropped_reason = 'lapsed', decided_at = now()
 where state = 'queued' and delivered_at is null;
create index if not exists session_notices_due on public.session_notices (due_at) where state = 'queued';

-- The occasion a reminder speaks about: the session's revision and start. A moved or changed session has another one.
create or replace function public.session_reminder_occasion(p_s public.sessions)
returns text language sql stable set search_path = public as $fn$
  select 'r' || p_s.revision || '@' || to_char(p_s.starts_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
$fn$;
revoke execute on function public.session_reminder_occasion(public.sessions) from public, anon, authenticated;

-- restates 1078
-- The one command that enqueues what a person is told about [p_b]: once per booking, kind and occasion, in the caller's
-- transaction, with the session revision it speaks about and when it is due. A notice is never what makes a booking.
create or replace function public.session_notice(p_b public.session_bookings, p_kind text, p_occasion text)
returns void language sql volatile security definer set search_path = public as $fn$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion, revision, due_at, facts)
  select p_b.workspace_id, p_kind, p_b.id, p_b.session_id, p_b.member_id, p_occasion, s.revision,
         case when p_kind = 'session_reminder'
              then s.starts_at - make_interval(mins => (public.setting_value(p_b.workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::int)
              else now() end,
         case when p_b.paid_kind is null then '{}'::jsonb else jsonb_build_object('paid_kind', p_b.paid_kind) end
    from public.sessions s
   where s.workspace_id = p_b.workspace_id and s.id = p_b.session_id
  on conflict (workspace_id, booking_id, kind, occasion) do nothing
$fn$;
revoke execute on function public.session_notice(public.session_bookings, text, text) from public, anon, authenticated;

-- The reminder of [p_b] for its session as it is now, when the business sends reminders and the booking was made before
-- the reminder's time (a booking inside the lead time is told it is booked, not reminded at once).
create or replace function public.session_reminder_enqueue(p_b public.session_bookings)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_lead int := (public.setting_value(p_b.workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::int;
begin
  select * into v_s from public.sessions s where s.workspace_id = p_b.workspace_id and s.id = p_b.session_id;
  if v_lead > 0 and v_s.id is not null and coalesce(p_b.created_datetime, now()) < v_s.starts_at - make_interval(mins => v_lead) then
    perform public.session_notice(p_b, 'session_reminder', public.session_reminder_occasion(v_s));
  end if;
end;
$fn$;
revoke execute on function public.session_reminder_enqueue(public.session_bookings) from public, anon, authenticated;

-- A booking that becomes booked (booked at once, a held place taken, a place from the waiting list) is told it is
-- booked and queues its reminder, in the booking's own transaction.
create or replace function public.session_bookings_notices()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.state = 'booked' and (tg_op = 'INSERT' or old.state is distinct from 'booked')
     and public.feature_effective(new.workspace_id, 'sessionNotices') then
    perform public.session_notice(new, 'session_booked', 'booked');
    perform public.session_reminder_enqueue(new);
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_bookings_notices() from public, anon, authenticated;
drop trigger if exists session_bookings_notices on public.session_bookings;
create trigger session_bookings_notices after insert or update of state on public.session_bookings
  for each row execute function public.session_bookings_notices();

-- ── 3. what a person chooses ────────────────────────────────────────────────────────────────────────────────────────
-- audience: the person (their own rows), and whoever manages the services; written only through the command below
create table public.session_notice_choices (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  kind text not null check (kind in ('session_booked', 'session_reminder')),
  enabled boolean not null,
  unique (workspace_id, member_id, kind),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_notice_choices');
select public.ensure_table_guards('public.session_notice_choices', array['manageServices']);
create policy session_notice_choices_own on public.session_notice_choices for select to authenticated
  using (member_id in (select m.id from public.members m where m.user_id = (select auth.uid())));

-- The caller's own member row in [p_workspace_id], or a DKN01 refusal: active, with the feature on, never an assistant.
create or replace function public.session_notice_chooser(p_workspace_id uuid)
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_member uuid;
begin
  if public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'a person chooses their own notices');
  end if;
  if not public.feature_effective(p_workspace_id, 'sessionNotices') then
    perform public.refuse('DKN01', '{"feature": "sessionNotices"}'::jsonb, 'session notices are off in this business');
  end if;
  select m.id into v_member from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_member is null then
    perform public.refuse('DKN01', null, 'only a member of this business chooses its notices');
  end if;
  return v_member;
end;
$fn$;
revoke execute on function public.session_notice_chooser(uuid) from public, anon, authenticated;

-- Each optional kind and whether the caller gets it: [{kind, enabled}].
create or replace function public.session_notice_choices_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_member uuid := public.session_notice_chooser(p_workspace_id);
begin
  return (select jsonb_agg(jsonb_build_object('kind', k.kind, 'enabled', coalesce(c.enabled, true)) order by k.ord)
            from (values ('session_booked', 1), ('session_reminder', 2)) k(kind, ord)
            left join public.session_notice_choices c
              on c.workspace_id = p_workspace_id and c.member_id = v_member and c.kind = k.kind);
end;
$fn$;
revoke execute on function public.session_notice_choices_v1(uuid) from public, anon;
grant execute on function public.session_notice_choices_v1(uuid) to authenticated;

-- The caller gets [p_kind] or not; answers every choice as session_notice_choices_v1 does.
create or replace function public.session_notice_choice_set_v1(p_workspace_id uuid, p_kind text, p_enabled boolean)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_member uuid := public.session_notice_chooser(p_workspace_id);
begin
  insert into public.session_notice_choices (workspace_id, member_id, kind, enabled)
  values (p_workspace_id, v_member, p_kind, p_enabled)
  on conflict (workspace_id, member_id, kind) do update set enabled = excluded.enabled;
  return public.session_notice_choices_v1(p_workspace_id);
end;
$fn$;
revoke execute on function public.session_notice_choice_set_v1(uuid, text, boolean) from public, anon;
grant execute on function public.session_notice_choice_set_v1(uuid, text, boolean) to authenticated;

-- ── 4. deliveries and attempts ──────────────────────────────────────────────────────────────────────────────────────
-- audience: the person told (their own rows), and whoever manages the services
create table public.session_notice_deliveries (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  notice_id uuid not null references public.session_notices (id) on delete cascade,
  member_id uuid not null,
  kind text not null check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder')),
  channel text not null check (channel in ('feed', 'push')),
  -- the session revision the notice speaks about
  revision int,
  state text not null check (state in ('delivered', 'pending', 'queued', 'retry', 'provider_accepted', 'unknown', 'failed',
                                       'dropped')),
  event_id uuid,
  attempts int not null default 0 check (attempts between 0 and 3),
  next_attempt_at timestamptz,
  unique (workspace_id, notice_id, member_id, kind, channel),
  check ((state = 'retry') = (next_attempt_at is not null)),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_notice_deliveries');
select public.ensure_table_guards('public.session_notice_deliveries', array['manageServices']);
create policy session_notice_deliveries_own on public.session_notice_deliveries for select to authenticated
  using (member_id in (select m.id from public.members m where m.user_id = (select auth.uid())));
create index session_notice_deliveries_open on public.session_notice_deliveries (state)
  where state in ('queued', 'retry');

-- audience: whoever manages the services (what each attempt answered; the person reads the delivery's state)
create table public.session_notice_attempts (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  delivery_id uuid not null references public.session_notice_deliveries (id) on delete cascade,
  attempt int not null check (attempt between 1 and 3),
  outcome text not null check (outcome in ('queued', 'provider_accepted', 'unknown', 'retryable', 'failed')),
  net_request_id bigint,
  detail text not null default '' check (char_length(detail) <= 300),
  at timestamptz not null default now(),
  unique (delivery_id, attempt, outcome)
);
select public.ensure_system_columns('session_notice_attempts');
select public.ensure_table_guards('public.session_notice_attempts', array['manageServices']);

-- ── 5. judged again, then sent ──────────────────────────────────────────────────────────────────────────────────────
-- Why [p_n] must not be sent now, or null to send it: read just before the send, from the state as it is.
create or replace function public.session_notice_drop_reason(p_n public.session_notices)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_m public.members;
  v_s public.sessions;
  v_b public.session_bookings;
begin
  if not public.feature_effective(p_n.workspace_id, 'sessionNotices') then
    return 'feature_off';
  end if;
  select * into v_m from public.members m where m.workspace_id = p_n.workspace_id and m.id = p_n.member_id;
  if v_m.id is null or v_m.status <> 'active' or v_m.user_id is null then
    return 'no_recipient';
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_n.workspace_id and s.id = p_n.session_id;
  select * into v_b from public.session_bookings b where b.workspace_id = p_n.workspace_id and b.id = p_n.booking_id;
  if p_n.kind = 'session_called_off' then
    if v_s.state <> 'cancelled' then return 'superseded'; end if;
  elsif p_n.kind = 'session_place_offered' then
    if v_b.state <> 'offered' or v_b.offered_until <= now() or v_s.state <> 'scheduled' then return 'superseded'; end if;
  elsif p_n.kind = 'session_booked' then
    if v_b.state <> 'booked' or v_s.state <> 'scheduled' then return 'superseded'; end if;
    if v_s.starts_at <= now() then return 'lapsed'; end if;
  elsif p_n.kind = 'session_reminder' then
    if v_b.state <> 'booked' or v_s.state <> 'scheduled' or p_n.occasion <> public.session_reminder_occasion(v_s) then
      return 'superseded';
    end if;
    if v_s.starts_at <= now() then return 'lapsed'; end if;
  end if;
  if p_n.kind in ('session_booked', 'session_reminder')
     and exists (select 1 from public.session_notice_choices c
                  where c.workspace_id = p_n.workspace_id and c.member_id = p_n.member_id and c.kind = p_n.kind
                    and not c.enabled) then
    return 'declined';
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_notice_drop_reason(public.session_notices) from public, anon, authenticated;

-- One push attempt of [p_delivery_id] through send-push, which reads the delivery itself; what was queued, or why not.
create or replace function public.session_notice_push(p_delivery_id uuid)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_d public.session_notice_deliveries;
  v_cfg public.push_config;
  v_attempt int;
  v_request bigint;
begin
  select * into v_d from public.session_notice_deliveries d where d.id = p_delivery_id for update;
  if v_d.id is null or v_d.channel <> 'push' or v_d.state not in ('pending', 'retry') then
    return;
  end if;
  v_attempt := v_d.attempts + 1;
  select * into v_cfg from public.push_config where id;
  if v_cfg.functions_url is null then
    insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, detail)
    values (v_d.workspace_id, v_d.id, v_attempt, 'failed', 'push delivery is not configured on this installation');
    update public.session_notice_deliveries set state = 'failed', attempts = v_attempt, next_attempt_at = null
     where id = v_d.id;
    return;
  end if;
  begin
    v_request := net.http_post(
      url := v_cfg.functions_url || '/send-push',
      headers := public.push_delivery_headers(v_cfg.anon_key),
      body := jsonb_build_object('session_delivery_id', v_d.id),
      timeout_milliseconds := 5000);
    insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, net_request_id)
    values (v_d.workspace_id, v_d.id, v_attempt, 'queued', v_request);
    update public.session_notice_deliveries set state = 'queued', attempts = v_attempt, next_attempt_at = null
     where id = v_d.id;
  -- the request could not be queued: pg_net missing or refusing it (any other failure fails the minute's run, which
  -- leaves every notice as it was for the next one)
  exception when undefined_function or invalid_schema_name or raise_exception or invalid_parameter_value
                 or insufficient_privilege then
    insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, detail)
    values (v_d.workspace_id, v_d.id, v_attempt, 'failed', 'the push request could not be queued');
    update public.session_notice_deliveries
       set state = case when v_attempt < 3 then 'retry' else 'failed' end, attempts = v_attempt,
           next_attempt_at = case when v_attempt < 3 then now() + make_interval(mins => 2 * v_attempt) end
     where id = v_d.id;
  end;
end;
$fn$;
revoke execute on function public.session_notice_push(uuid) from public, anon, authenticated;

-- The answers pg_net holds for the queued push attempts, turned into outcomes. Silence is unknown after an hour, a timeout
-- after the request left is unknown at once: neither is sent again. Returns how many attempts were answered.
create or replace function public.session_notice_reconcile()
returns int language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_d public.session_notice_deliveries;
  v_a public.session_notice_attempts;
  v_resp record;
  v_json jsonb;
  v_outcome text;
  v_detail text;
  v_count int := 0;
begin
  for v_d in select * from public.session_notice_deliveries d where d.state = 'queued' order by d.id for update skip locked
  loop
    select * into v_a from public.session_notice_attempts a
     where a.delivery_id = v_d.id and a.outcome = 'queued' order by a.attempt desc limit 1;
    continue when v_a.id is null;
    select r.status_code, r.timed_out, r.content into v_resp from net._http_response r where r.id = v_a.net_request_id;
    v_json := null;
    if not found then
      -- pg_net keeps an answer for six hours; one not there after an hour will not come
      continue when v_a.at > now() - make_interval(hours => 1);
      v_outcome := 'unknown';
      v_detail := 'the push queue gave no answer within an hour; not sent again';
    elsif coalesce(v_resp.timed_out, false) or v_resp.status_code is null then
      v_outcome := 'unknown';
      v_detail := 'the push request timed out after it left; it may have reached the devices and is not sent again';
    elsif v_resp.status_code between 200 and 299 then
      begin
        v_json := v_resp.content::jsonb;
      exception when invalid_text_representation then
        v_json := null;
      end;
      if coalesce((v_json ->> 'sent')::int, 0) > 0 then
        v_outcome := 'provider_accepted';
        v_detail := 'the push service accepted it for at least one device; not proof of receipt';
      elsif coalesce((v_json ->> 'unknown')::int, 0) > 0 then
        v_outcome := 'unknown';
        v_detail := 'the push service gave no answer for a device; not sent again';
      elsif coalesce((v_json ->> 'retryable')::int, 0) > 0 then
        v_outcome := 'retryable';
        v_detail := 'the push service asked to try again later';
      elsif v_json ? 'devices' then
        v_outcome := 'failed';
        v_detail := 'no device could receive it';
      else
        v_outcome := 'unknown';
        v_detail := 'the push function answered without counts';
      end if;
    elsif v_resp.status_code = 429 or v_resp.status_code >= 500 then
      v_outcome := 'retryable';
      v_detail := 'the push request failed for now';
    else
      v_outcome := 'failed';
      v_detail := 'the push request was refused';
    end if;
    insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, net_request_id, detail)
    values (v_d.workspace_id, v_d.id, v_a.attempt, v_outcome, v_a.net_request_id, v_detail)
    on conflict (delivery_id, attempt, outcome) do nothing;
    update public.session_notice_deliveries
       set state = case when v_outcome <> 'retryable' then v_outcome
                        when v_a.attempt < 3 then 'retry' else 'failed' end,
           next_attempt_at = case when v_outcome = 'retryable' and v_a.attempt < 3
                                  then now() + make_interval(mins => 2 * v_a.attempt) end
     where id = v_d.id;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$fn$;
revoke execute on function public.session_notice_reconcile() from public, anon, authenticated;

-- The minute's work: answers reconciled, retries judged again and sent, missing reminders queued, due notices judged
-- again and sent (an account entry and a push delivery each). At most [p_limit] of each per run.
create or replace function public.session_notices_dispatch(p_limit int default 200)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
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
              'paid_back', case when v_n.kind = 'session_called_off' then v_n.facts ? 'paid_kind' end)),
            'applied')
    on conflict ((payload ->> 'notice_id'))
      where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off')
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
revoke execute on function public.session_notices_dispatch(int) from public, anon, authenticated;

do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('deskilo-session-notices')
      where exists (select 1 from cron.job where jobname = 'deskilo-session-notices');
    perform cron.schedule('deskilo-session-notices', '* * * * *', $job$select public.session_notices_dispatch()$job$);
  else
    raise notice 'pg_cron unavailable: an operator runs session_notices_dispatch() instead';
  end if;
end
$cron$;

-- ── 6. the account entries ──────────────────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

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
    foreach v_type in array array['session_booked', 'session_reminder', 'session_place_offered', 'session_called_off'] loop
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

  -- nobody reads a person's session notices but that person: an empty list of permissions
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.event_type_view_permissions(text)'::regprocedure),
    $o$when p_type = 'party_link_requested' then array['manageMembers']$o$,
    $n$when p_type = 'party_link_requested' then array['manageMembers'] when p_type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off') then array[]::text[]$n$);
  if v_def is null then
    raise exception 'event_type_view_permissions is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;

  -- nobody decides a notice
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.event_type_waits_for_decision(text)'::regprocedure),
    $o$'party_link_requested') then false$o$,
    $n$'party_link_requested', 'session_booked', 'session_reminder', 'session_place_offered', 'session_called_off') then false$n$);
  if v_def is null then
    raise exception 'event_type_waits_for_decision is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$types$;

create unique index if not exists events_session_notice_once on public.events ((payload ->> 'notice_id'))
  where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off');

-- ── 7. the exports ──────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_notice_choices', 'manageServices'),
('session_notice_deliveries', 'manageServices'),
('session_notice_attempts', 'manageServices');
-- END EXPORT TABLE ROWS

do $patch$
declare
  v_def text := pg_get_functiondef('public.export_my_data(uuid)'::regprocedure);
  v_patched text;
begin
  v_patched := pg_temp.anchor_replace(v_def,
    $o$    'session_notices', (select coalesce(jsonb_agg(to_jsonb(n)), '[]'::jsonb)
                          from public.session_notices n
                         where n.workspace_id = p_workspace_id and n.member_id = v_me.id),$o$,
    $n$    'session_notices', (select coalesce(jsonb_agg(to_jsonb(n)), '[]'::jsonb)
                          from public.session_notices n
                         where n.workspace_id = p_workspace_id and n.member_id = v_me.id),
    -- #3639 -- which notices they chose, and how each notice reached them
    'session_notice_choices', (select coalesce(jsonb_agg(to_jsonb(c)), '[]'::jsonb)
                                 from public.session_notice_choices c
                                where c.workspace_id = p_workspace_id and c.member_id = v_me.id),
    'session_notice_deliveries', (select coalesce(jsonb_agg(to_jsonb(d)), '[]'::jsonb)
                                    from public.session_notice_deliveries d
                                   where d.workspace_id = p_workspace_id and d.member_id = v_me.id),$n$);
  if v_patched is null then
    raise exception 'export_my_data is not where expected' using errcode = 'P0001';
  end if;
  execute v_patched;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1166);
