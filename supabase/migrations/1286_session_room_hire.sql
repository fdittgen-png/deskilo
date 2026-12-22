-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row; three settings; three new tables; two nullable columns on price_rule_lines and its owner check widened;
--  price_rule_quote and set_price_rule_lines_v1 with one more argument each, left out by an app of the last release; four
--  new functions an app calls and a job. An app of the last release reserves, moves and cancels as before while the feature
--  is off, and reads a rate card without the lines of the studio's rooms, whose owner it does not know)
--
-- A practitioner hires a room for their own work: they see what it costs before they reserve it, and get one invoice for it.
--   * The price: one list, price_rule_lines. A studio room is one more owner of a line, for everyone or for one
--     practitioner. A quote takes the practitioner's own lines first, then the room's, then those of the place the room is;
--     an owner that has lines decides, also when none of them fits the time.
--   * session_room_hires: the quote, frozen in the transaction that reserves. Moving to another time or room quotes again
--     and keeps the earlier quote; a rate changed later changes nothing. With it are frozen until when the reservation can
--     be cancelled for nothing and the share a late cancellation costs, as the practitioner was told them.
--   * What is hired: a reservation for own work, while the feature and standalone invoicing are on, by a practitioner who
--     is no employee on that day. Nothing else is: not the business's sessions, not a blocked room.
--   * Refused before the room is taken: no price, no billing customer linked to the practitioner, no service to invoice it
--     as (its tax category applies; none is written here).
--   * session_room_hire_charges: at most one per reservation. It arises once a reservation that holds its room is over, or
--     when the practitioner cancels theirs after the deadline: the share, by the server's clock. One cancelled in time, by
--     the business, or never approved costs nothing.
--   * While hire applies a practitioner may also cancel after the deadline, until the start: they pay the share instead.
--   * The invoice: one per reservation, or one per customer for a month that is over with one line per reservation. A job
--     makes them every hour; whoever issues invoices can make them at once, or invoice one reservation. What cannot be
--     invoiced yet keeps the reason and is tried again.
--   * A place rented through space_rental_book_v2 keeps its own charge. A reservation of the room and a booking of its place
--     never hold the same time, so one use is never charged by both.
-- Who reads a frozen price: viewFinances, and the practitioner it is for through session_room_hire_v1. Whoever only manages
-- the services learns that a price applies, not which. Who writes a room's rate holds manageServices and viewFinances.
-- One lock per business orders the invoices, the lock every invoice of it takes; the unique reservation of a charge holds
-- without it.
-- Refusals: DKN01 the feature is off or the right is missing; DKK40, DKK41, DKK42 as for the other rates; DKO17 with the
-- reasons no_hire_price, no_billing_customer, no_hire_service, hire_not_due, customer_unknown and those of a reservation;
-- DKI01 an invoice that cannot be issued, with what is missing.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('sessionRoomHire', 'sessionRoomReservations', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.sessionRoomHire', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.sessionRoomReservations"],"process":"membershipCommerce"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS
-- the builtin association template names every feature, sessionRoomHire among them (dart run tool/build_builtin_templates.dart)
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomReservations":false,"sessionRoomHire":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- the money level's invoices step lists sessionRoomHire (dart run tool/build_setup_steps.dart)
-- restates 1267
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments","oneTimeCustomers","sessionRequests","sessionRoomReservations","sessionRoomHire"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- ── 1. the settings ─────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.room_hire_invoicing', 'enum', '"month"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["reservation","month"]'::jsonb, 'room hire', 'When a room hired for own work is invoiced: reservation = one invoice for each reservation once it is over; month = one invoice per customer for each month that is over, with one line per reservation.'),
('sessions.room_hire_late_share', 'int', '100'::jsonb, 0, 100, 'percent', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room hire', 'The share of the price, in percent, a practitioner owes who cancels a hired room after the deadline. It is told and frozen when the room is reserved. 0 = a late cancellation is free. Nothing is owed when the business cancels, or made or last moved the reservation.'),
('sessions.room_hire_service', 'text', '""'::jsonb, null, 40, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'room hire', 'The id of the service of the catalogue a hired room is invoiced as; its tax rate and category apply. Empty = none chosen, and no room is hired. The setting is picked in the app, never typed.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- The service the hire of a room is invoiced as is one of the business's own, in use; empty for none.
create or replace function public.session_room_hire_service_check()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if coalesce(new.value #>> '{}', '') <> '' and not exists (
       select 1 from public.services s
        where s.workspace_id = new.workspace_id and s.id::text = new.value #>> '{}' and s.active) then
    perform public.refuse('DKO17', '{"reason": "service_unknown"}'::jsonb, 'the service a room is hired as is not one in use here');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_room_hire_service_check() from public, anon, authenticated;
create trigger setting_values_room_hire_service before insert or update of value on public.setting_values
  for each row when (new.key = 'sessions.room_hire_service') execute function public.session_room_hire_service_check();

-- Whether rooms are hired out in this business: the feature is on, and invoices without a booking can be issued.
create or replace function public.session_room_hire_on(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.feature_effective(p_workspace_id, 'sessionRoomHire')
     and public.feature_effective(p_workspace_id, 'standaloneInvoicing')
$fn$;
revoke execute on function public.session_room_hire_on(uuid) from public, anon, authenticated;

-- ── 2. the price list ───────────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who prices or books rentals and who reads the finances: whose price the line is)
alter table public.price_rule_lines
  add column if not exists session_room_id uuid,
  add column if not exists practitioner_id uuid;
alter table public.price_rule_lines
  add constraint price_rule_lines_session_room_fkey foreign key (workspace_id, session_room_id)
    references public.session_rooms (workspace_id, id) on delete cascade,
  add constraint price_rule_lines_practitioner_fkey foreign key (workspace_id, practitioner_id)
    references public.session_practitioners (workspace_id, id) on delete cascade,
  add constraint price_rule_lines_practitioner_room check (practitioner_id is null or session_room_id is not null);
-- the one owner of a line may now be a studio room
alter table public.price_rule_lines drop constraint price_rule_lines_check1;
alter table public.price_rule_lines add constraint price_rule_lines_one_owner
  check (num_nonnulls(product_id, level_id, office_id, desk_id, seat_id, session_room_id) = 1);
alter function public.system_columns_stamp() cost 100;
drop index public.price_rule_lines_owner;
create index price_rule_lines_owner on public.price_rule_lines
  (coalesce(product_id, level_id, office_id, desk_id, seat_id, session_room_id), unit) where active;

-- a line's owner is of the line's own business, and its bands do not overlap those of the same owner, person and unit
-- restates 1118
CREATE OR REPLACE FUNCTION public.price_rule_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row jsonb := to_jsonb(new);
  v_kind text;
  v_id uuid;
begin
  select k, (v_row ->> (k || '_id'))::uuid into v_kind, v_id
    from unnest(array['level', 'office', 'desk', 'seat', 'session_room']) k where v_row ->> (k || '_id') is not null;
  if v_kind is not null and not public.price_rule_place_ours(new.workspace_id, v_kind, v_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41', detail = 'price_rule_place_unknown';
  end if;
  if tg_table_name <> 'price_rule_lines' then return new; end if;
  if new.practitioner_id is not null and not exists (select 1 from public.session_practitioners p
       where p.workspace_id = new.workspace_id and p.id = new.practitioner_id) then
    raise exception 'the practitioner is not of this business' using errcode = 'DKK41', detail = 'price_rule_place_unknown';
  end if;
  if new.active then
    perform pg_advisory_xact_lock(hashtextextended('price_rule_lines:' || coalesce(new.product_id, new.level_id,
                                                   new.office_id, new.desk_id, new.seat_id, new.session_room_id)::text || ':' || new.unit, 0));
    if exists (select 1 from public.price_rule_lines o
                where o.id <> new.id and o.active and o.unit = new.unit
                  and (o.product_id, o.level_id, o.office_id, o.desk_id, o.seat_id, o.session_room_id, o.practitioner_id)
                      is not distinct from (new.product_id, new.level_id, new.office_id, new.desk_id, new.seat_id,
                                            new.session_room_id, new.practitioner_id)
                  and int4range(o.from_units, o.to_units + 1) && int4range(new.from_units, new.to_units + 1)) then
      raise exception 'the bands of one place and unit overlap' using errcode = 'DKK42', detail = 'price_band_overlap';
    end if;
  end if;
  return new;
end;
$function$;
revoke execute on function public.price_rule_guard() from public, anon, authenticated;

-- Whether the place or the studio room [kind, id] is one of the business's own.
-- restates 1118
CREATE OR REPLACE FUNCTION public.price_rule_place_ours(p_workspace_id uuid, p_kind text, p_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(case p_kind
    when 'level' then exists (select 1 from public.levels x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'office' then exists (select 1 from public.offices x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'desk' then exists (select 1 from public.desks x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'seat' then exists (select 1 from public.seats x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'session_room' then exists (select 1 from public.session_rooms x where x.id = p_id and x.workspace_id = p_workspace_id)
  end, false)
$function$;
revoke execute on function public.price_rule_place_ours(uuid, text, uuid) from public, anon, authenticated;

-- What [p_kind, p_id] costs from [p_from] to [p_to], null without a line that fits. A studio room (session_room) takes the
-- lines of [p_practitioner_id] first, then its own, then those of the place it is.
-- restates 1118
drop function public.price_rule_quote(uuid, text, uuid, timestamptz, timestamptz, text);
CREATE FUNCTION public.price_rule_quote(p_workspace_id uuid, p_kind text, p_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_unit text DEFAULT NULL::text, p_practitioner_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_kind text := p_kind;
  v_id uuid := p_id;
  v_tz text;
  v_rules jsonb;
  v_quote jsonb;
  v_owner uuid[];
  -- the practitioner whose own lines are asked first; only a studio room has such lines
  v_whose uuid := case when p_kind = 'session_room' then p_practitioner_id end;
begin
  if p_from is null or p_to is null or p_to <= p_from or p_id is null then return null; end if;
  select w.timezone, coalesce(w.booking_rules, '{}'::jsonb) into v_tz, v_rules
    from public.workspaces w where w.id = p_workspace_id;
  for i in 1..6 loop
    v_owner := array[case when v_kind = 'product' then v_id end, case when v_kind = 'level' then v_id end,
                     case when v_kind = 'office' then v_id end, case when v_kind = 'desk' then v_id end,
                     case when v_kind = 'seat' then v_id end, case when v_kind = 'session_room' then v_id end, v_whose];
    exit when exists (select 1 from public.price_rule_lines l
                       where l.workspace_id = p_workspace_id and l.active
                         and array[l.product_id, l.level_id, l.office_id, l.desk_id, l.seat_id, l.session_room_id,
                                   l.practitioner_id] is not distinct from v_owner);
    -- a room without a line for this practitioner has its own, and one without any has those of the place it is
    if v_whose is not null then
      v_whose := null;
      continue;
    end if;
    if v_kind = 'session_room' then
      select r.place_kind, r.place_id into v_kind, v_id from public.session_rooms r
       where r.workspace_id = p_workspace_id and r.id = v_id;
      exit when v_id is null;
      continue;
    end if;
    exit when v_kind not in ('seat', 'desk', 'office')
           or not exists (select 1 from public.price_rule_fallbacks f
                           where f.workspace_id = p_workspace_id and coalesce(f.seat_id, f.desk_id, f.office_id) = v_id);
    select k, p into v_kind, v_id from (
      select 'desk' k, s.desk_id p from public.seats s where v_kind = 'seat' and s.id = v_id
      union all select 'office', d.office_id from public.desks d where v_kind = 'desk' and d.id = v_id
      union all select 'level', o.level_id from public.offices o where v_kind = 'office' and o.id = v_id) up;
    exit when v_id is null;
  end loop;
  select jsonb_build_object('line_id', l.id, 'owner_kind', case when v_whose is null then v_kind else 'practitioner' end,
                            'owner_id', coalesce(v_whose, v_id), 'unit', l.unit, 'mode', l.mode,
                            'units', c.n, 'unit_price_minor', l.price_minor, 'amount_minor', a.amount,
                            'currency', l.currency)
    into v_quote
    from public.price_rule_lines l
    cross join lateral (select public.price_units_in(l.unit, p_from, p_to, v_tz, v_rules) as n) c
    cross join lateral (select case l.mode when 'flat' then l.price_minor else c.n * l.price_minor end as amount) a
   where l.workspace_id = p_workspace_id and l.active
     and array[l.product_id, l.level_id, l.office_id, l.desk_id, l.seat_id, l.session_room_id,
               l.practitioner_id] is not distinct from v_owner
     and (p_unit is null or l.unit = p_unit)
     and c.n >= l.from_units and (l.to_units is null or c.n <= l.to_units)
   order by a.amount,
            array_position(array['hour', 'half_day', 'day', 'week', 'month', 'year', 'session', 'flat'], l.unit), l.id
   limit 1;
  return v_quote;
end;
$function$;
revoke execute on function public.price_rule_quote(uuid, text, uuid, timestamptz, timestamptz, text, uuid) from public, anon;
grant execute on function public.price_rule_quote(uuid, text, uuid, timestamptz, timestamptz, text, uuid) to authenticated;

-- Replaces the lines of one owner: a place with the billing right, a studio room with manageServices and viewFinances, for
-- everyone or for [p_practitioner_id] only.
-- restates 1118
drop function public.set_price_rule_lines_v1(uuid, text, uuid, jsonb);
CREATE FUNCTION public.set_price_rule_lines_v1(p_workspace_id uuid, p_kind text, p_id uuid, p_lines jsonb, p_practitioner_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_line jsonb;
  v_revision int;
  v_currency text;
begin
  if p_kind = 'session_room' then
    -- what a room of the studio costs is both a matter of the services and of the finances
    perform public.command_actor(p_workspace_id, 'manageServices', 'sessionRoomHire',
                                 'only someone who manages the services prices a room', 'hiring out rooms is not switched on',
                                 'DKK40');
    perform public.command_actor(p_workspace_id, 'viewFinances', null, 'only someone who sees the finances prices a room');
  else
    perform public.command_actor(p_workspace_id, 'manageBilling', 'spaceRental',
                                 'only someone who manages billing prices a rental', 'renting out spaces is not switched on',
                                 'DKK40');
  end if;
  -- a rate for one practitioner is a studio room's only, and the practitioner is one of the business
  if not public.price_rule_place_ours(p_workspace_id, p_kind, p_id)
     or (p_practitioner_id is not null and (p_kind <> 'session_room' or not exists (
           select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id and p.id = p_practitioner_id))) then
    raise exception 'the place is not of this business' using errcode = 'DKK41', detail = 'price_rule_place_unknown';
  end if;
  select coalesce(max(l.revision), 0) + 1 into v_revision from public.price_rule_lines l
   where l.workspace_id = p_workspace_id and coalesce(l.level_id, l.office_id, l.desk_id, l.seat_id, l.session_room_id) = p_id
     and l.practitioner_id is not distinct from p_practitioner_id;
  delete from public.price_rule_lines l
   where l.workspace_id = p_workspace_id and coalesce(l.level_id, l.office_id, l.desk_id, l.seat_id, l.session_room_id) = p_id
     and l.practitioner_id is not distinct from p_practitioner_id;
  select w.currency_code into v_currency from public.workspaces w where w.id = p_workspace_id;
  for v_line in select * from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) loop
    insert into public.price_rule_lines (workspace_id, level_id, office_id, desk_id, seat_id, session_room_id,
                                         practitioner_id, unit, from_units, to_units, mode, price_minor, currency, revision)
    values (p_workspace_id, case when p_kind = 'level' then p_id end, case when p_kind = 'office' then p_id end,
            case when p_kind = 'desk' then p_id end, case when p_kind = 'seat' then p_id end,
            case when p_kind = 'session_room' then p_id end, p_practitioner_id, v_line ->> 'unit',
            coalesce((v_line ->> 'from_units')::int, 1), (v_line ->> 'to_units')::int,
            coalesce(v_line ->> 'mode', 'per_unit'), (v_line ->> 'price_minor')::bigint, v_currency, v_revision);
  end loop;
end;
$function$;
revoke execute on function public.set_price_rule_lines_v1(uuid, text, uuid, jsonb, uuid) from public, anon;
grant execute on function public.set_price_rule_lines_v1(uuid, text, uuid, jsonb, uuid) to authenticated;

-- ── 3. who pays ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- the billing customer a practitioner's hire is invoiced to: themselves, their company, or anyone who can be invoiced here
create table public.session_practitioner_billing_customers (
  practitioner_id uuid primary key,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  -- who linked them: the issuer of the invoices nobody makes by hand
  linked_by_member_id uuid,
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade,
  foreign key (workspace_id, linked_by_member_id) references public.members (workspace_id, id)
    on delete set null (linked_by_member_id)
);
select public.ensure_system_columns('session_practitioner_billing_customers');
create index session_practitioner_billing_customers_member on public.session_practitioner_billing_customers (workspace_id, member_id);
-- audience: whoever reads the billing customers; written by its command
select public.ensure_table_guards('public.session_practitioner_billing_customers',
                                  array['manageBillingCustomers', 'issueInvoices', 'viewFinances']);

-- Links practitioner [p_practitioner_id] to the billing customer [p_member_id] their hire is invoiced to, or unlinks them
-- (null). For whoever issues invoices.
create or replace function public.session_practitioner_billing_customer_set_v1(p_workspace_id uuid, p_practitioner_id uuid,
                                                                               p_member_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'issueInvoices', 'sessionRoomHire',
                                    'the customer of a practitioner is set by whoever issues invoices',
                                    'hiring out rooms is not switched on');
begin
  if not exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id and p.id = p_practitioner_id) then
    perform public.refuse('DKO17', '{"reason": "practitioner_unknown"}'::jsonb, 'no such practitioner');
  end if;
  if p_member_id is null then
    delete from public.session_practitioner_billing_customers b
     where b.workspace_id = p_workspace_id and b.practitioner_id = p_practitioner_id;
    return;
  end if;
  if not public.session_room_hire_customer_ok(p_workspace_id, p_member_id) then
    perform public.refuse('DKO17', '{"reason": "customer_unknown"}'::jsonb, 'no such customer to invoice');
  end if;
  insert into public.session_practitioner_billing_customers (practitioner_id, workspace_id, member_id, linked_by_member_id)
  values (p_practitioner_id, p_workspace_id, p_member_id, v_me)
  on conflict (practitioner_id) do update set member_id = excluded.member_id, linked_by_member_id = excluded.linked_by_member_id;
end;
$fn$;
revoke execute on function public.session_practitioner_billing_customer_set_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.session_practitioner_billing_customer_set_v1(uuid, uuid, uuid) to authenticated;

-- Whether [p_member_id] can be invoiced in this business: known here, and not a customer put away.
create or replace function public.session_room_hire_customer_ok(p_workspace_id uuid, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.billing_customer_ok(p_workspace_id, p_member_id)
     and not exists (select 1 from public.billing_parties b where b.member_id = p_member_id and b.archived_at is not null)
$fn$;
revoke execute on function public.session_room_hire_customer_ok(uuid, uuid) from public, anon, authenticated;

-- ── 4. the frozen price ─────────────────────────────────────────────────────────────────────────────────────────────
create table public.session_room_hires (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  reservation_id uuid not null,
  practitioner_id uuid not null,
  -- the practitioner's account when it was reserved, and whom it was to be invoiced to
  holder_member_id uuid,
  customer_member_id uuid,
  -- what was quoted: the room and the time
  room_id uuid not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  -- the line it came from, while that line exists, and whose line it was
  price_line_id uuid references public.price_rule_lines (id) on delete set null,
  owner_kind text not null check (owner_kind in ('practitioner', 'session_room', 'level', 'office', 'desk', 'seat')),
  unit text not null check (public.price_unit_known(unit)),
  mode text not null check (mode in ('per_unit', 'flat')),
  units int not null check (units >= 1),
  unit_price_minor bigint not null check (unit_price_minor > 0),
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  -- the catalogue service it is invoiced as
  service_id uuid references public.services (id) on delete set null,
  -- until when it can be cancelled for nothing, and what cancelling later costs, in percent
  cancel_until timestamptz not null,
  late_share_percent int not null check (late_share_percent between 0 and 100),
  -- a later move took its place; the price in force has none
  superseded_at timestamptz,
  check (starts_at < ends_at),
  foreign key (workspace_id, reservation_id) references public.session_room_reservations (workspace_id, id) on delete cascade,
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id),
  foreign key (workspace_id, room_id) references public.session_rooms (workspace_id, id),
  foreign key (workspace_id, holder_member_id) references public.members (workspace_id, id) on delete set null (holder_member_id),
  foreign key (workspace_id, customer_member_id) references public.members (workspace_id, id) on delete set null (customer_member_id)
);
select public.ensure_system_columns('session_room_hires');
create unique index session_room_hires_in_force on public.session_room_hires (reservation_id) where superseded_at is null;
create index session_room_hires_reservation on public.session_room_hires (workspace_id, reservation_id);
-- audience: the finances; the practitioner reads their own through session_room_hire_v1. A table of its own, because the
-- reservation itself is read by whoever manages the services
select public.ensure_table_guards('public.session_room_hires', array['viewFinances']);

-- who last gave the reservation another room or time, and the deadline that had already passed when its own practitioner
-- moved it: it stays passed over their later moves, and a move by the business clears it
-- audience: all row readers (whoever manages the services; neither says a price)
alter table public.session_room_reservations
  add column if not exists moved_by uuid,
  add column if not exists hire_deadline_kept timestamptz;
alter table public.session_room_reservations
  add constraint session_room_reservations_moved_by_fkey foreign key (workspace_id, moved_by)
    references public.members (workspace_id, id) on delete set null (moved_by);

-- What practitioner [p_practitioner_id] pays for the room: null when nothing is hired (another purpose, the feature off, an
-- employee on that day), else the price with all it was worked out from. Refuses when no price, no billing customer or no
-- service to invoice it as is there.
create or replace function public.session_room_hire_terms(p_workspace_id uuid, p_room_id uuid, p_purpose text,
                                                          p_practitioner_id uuid, p_starts_at timestamptz, p_ends_at timestamptz)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_quote jsonb;
  v_customer uuid;
  v_service uuid;
begin
  if p_purpose is distinct from 'own_work' or p_practitioner_id is null or not public.session_room_hire_on(p_workspace_id)
     or public.session_room_hire_employed(p_workspace_id, p_practitioner_id, p_starts_at) then
    return null;
  end if;
  v_quote := public.price_rule_quote(p_workspace_id, 'session_room', p_room_id, p_starts_at, p_ends_at, null, p_practitioner_id);
  if v_quote is null then
    perform public.refuse('DKO17', '{"reason": "no_hire_price"}'::jsonb, 'no hire price is set for this room');
  end if;
  select b.member_id into v_customer from public.session_practitioner_billing_customers b
   where b.workspace_id = p_workspace_id and b.practitioner_id = p_practitioner_id;
  if v_customer is null or not public.session_room_hire_customer_ok(p_workspace_id, v_customer) then
    perform public.refuse('DKO17', '{"reason": "no_billing_customer"}'::jsonb, 'link a billing customer first');
  end if;
  v_service := public.session_room_hire_service(p_workspace_id);
  if v_service is null then
    perform public.refuse('DKO17', '{"reason": "no_hire_service"}'::jsonb, 'no service is chosen to invoice the hire of a room as');
  end if;
  return v_quote || jsonb_build_object(
    'practitioner_id', p_practitioner_id, 'customer_member_id', v_customer, 'service_id', v_service,
    'holder_member_id', (select p.member_id from public.session_practitioners p
                          where p.workspace_id = p_workspace_id and p.id = p_practitioner_id),
    'room_id', p_room_id, 'starts_at', p_starts_at, 'ends_at', p_ends_at,
    'cancel_until', p_starts_at - make_interval(
      hours => (public.session_room_reserve_rules(p_workspace_id, p_room_id) ->> 'cancel_hours')::int),
    'late_share_percent', (public.setting_value(p_workspace_id, 'sessions.room_hire_late_share') #>> '{}')::int);
end;
$fn$;
revoke execute on function public.session_room_hire_terms(uuid, uuid, text, uuid, timestamptz, timestamptz)
  from public, anon, authenticated;

-- Whether member [p_me] is the practitioner themselves, whatever else they may do here; anyone else acts for the business.
create or replace function public.session_room_hire_by_practitioner(p_workspace_id uuid, p_practitioner_id uuid, p_me uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.session_practitioners p
                  where p.workspace_id = p_workspace_id and p.id = p_practitioner_id and p.member_id = p_me)
$fn$;
revoke execute on function public.session_room_hire_by_practitioner(uuid, uuid, uuid) from public, anon, authenticated;

-- Whether the practitioner is an employee on the business's day of [p_at]: an employee is paid, and hires nothing.
create or replace function public.session_room_hire_employed(p_workspace_id uuid, p_practitioner_id uuid, p_at timestamptz)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from public.session_practitioner_engagements e join public.workspaces w on w.id = e.workspace_id
     where e.workspace_id = p_workspace_id and e.practitioner_id = p_practitioner_id and e.kind = 'employee'
       and daterange(e.valid_from, e.valid_until, '[)') @> (p_at at time zone w.timezone)::date)
$fn$;
revoke execute on function public.session_room_hire_employed(uuid, uuid, timestamptz) from public, anon, authenticated;

-- The service in use the hire of a room is invoiced as, null when none is chosen or it is no longer in use.
create or replace function public.session_room_hire_service(p_workspace_id uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  select s.id from public.services s
   where s.workspace_id = p_workspace_id and s.active
     and s.id::text = public.setting_value(p_workspace_id, 'sessions.room_hire_service') #>> '{}'
$fn$;
revoke execute on function public.session_room_hire_service(uuid) from public, anon, authenticated;

-- The deadline that stays passed when member [p_me] moves reservation [p_r]: the one its practitioner had already missed.
-- Null while there is none, and always for a move by the business, which frees the practitioner. A request that still
-- waits has no deadline to miss: it is withdrawn at any time.
create or replace function public.session_room_hire_deadline_kept(p_r public.session_room_reservations, p_me uuid)
returns timestamptz language sql stable security definer set search_path = public as $fn$
  select coalesce(p_r.hire_deadline_kept,
                  (select h.cancel_until from public.session_room_hires h
                    where h.reservation_id = p_r.id and h.superseded_at is null and h.cancel_until < now()
                      and p_r.state = 'reserved'))
   where public.session_room_hire_by_practitioner(p_r.workspace_id, p_r.practitioner_id, p_me)
$fn$;
revoke execute on function public.session_room_hire_deadline_kept(public.session_room_reservations, uuid) from public, anon, authenticated;

-- What is frozen when member [p_me] reserves the room for the practitioner or moves reservation [p_reservation_id] there:
-- session_room_hire_terms, and who acts. The practitioner themselves, also one who manages the services, gets those terms,
-- with a deadline they had missed before still missed. What the business does for them they may cancel for nothing until the
-- start; and a time no longer than before then costs the lower of the old and the new amount, nothing if it cost nothing.
create or replace function public.session_room_hire_terms_for(p_workspace_id uuid, p_room_id uuid, p_purpose text,
  p_practitioner_id uuid, p_starts_at timestamptz, p_ends_at timestamptz, p_me uuid, p_reservation_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_own boolean := public.session_room_hire_by_practitioner(p_workspace_id, p_practitioner_id, p_me);
  v_r public.session_room_reservations;
  v_old public.session_room_hires;
  v_terms jsonb;
  v_no_longer boolean;
begin
  select * into v_r from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_reservation_id;
  select * into v_old from public.session_room_hires h
   where h.workspace_id = p_workspace_id and h.reservation_id = p_reservation_id and h.superseded_at is null;
  v_no_longer := v_r.id is not null and p_ends_at - p_starts_at <= v_r.ends_at - v_r.starts_at;
  if not v_own and v_no_longer and v_old.id is null then
    return null;
  end if;
  v_terms := public.session_room_hire_terms(p_workspace_id, p_room_id, p_purpose, p_practitioner_id, p_starts_at, p_ends_at);
  if v_terms is null then
    return null;
  elsif v_own then
    -- least() passes over the null of a deadline not missed
    return v_terms || jsonb_build_object('cancel_until',
      least((v_terms ->> 'cancel_until')::timestamptz, public.session_room_hire_deadline_kept(v_r, p_me)));
  end if;
  v_terms := v_terms || jsonb_build_object('cancel_until', p_starts_at);
  if v_no_longer and v_old.currency = v_terms ->> 'currency' and v_old.amount_minor < (v_terms ->> 'amount_minor')::bigint then
    v_terms := v_terms || jsonb_build_object('line_id', v_old.price_line_id, 'owner_kind', v_old.owner_kind, 'unit', v_old.unit,
      'units', v_old.units, 'amount_minor', v_old.amount_minor);
    -- three hours paid for two are one amount on the invoice, not three hours
    v_terms := v_terms || case when p_ends_at - p_starts_at = v_r.ends_at - v_r.starts_at
      then jsonb_build_object('mode', v_old.mode, 'unit_price_minor', v_old.unit_price_minor)
      else jsonb_build_object('mode', 'flat', 'unit_price_minor', v_old.amount_minor) end;
  end if;
  return v_terms;
end;
$fn$;
revoke execute on function public.session_room_hire_terms_for(uuid, uuid, text, uuid, timestamptz, timestamptz, uuid, uuid)
  from public, anon, authenticated;

-- Puts [p_terms] in force for the reservation, after the ones it had, which are kept; null when nothing is hired now.
create or replace function public.session_room_hire_freeze(p_workspace_id uuid, p_reservation_id uuid, p_terms jsonb)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  update public.session_room_hires h set superseded_at = now()
   where h.workspace_id = p_workspace_id and h.reservation_id = p_reservation_id and h.superseded_at is null;
  if p_terms is null then
    return;
  end if;
  insert into public.session_room_hires (workspace_id, reservation_id, practitioner_id, holder_member_id, customer_member_id,
    room_id, starts_at, ends_at, price_line_id, owner_kind, unit, mode, units, unit_price_minor, amount_minor, currency,
    service_id, cancel_until, late_share_percent)
  select p_workspace_id, p_reservation_id, t.practitioner_id, t.holder_member_id, t.customer_member_id, t.room_id,
         t.starts_at, t.ends_at, t.line_id, t.owner_kind, t.unit, t.mode, t.units, t.unit_price_minor, t.amount_minor,
         t.currency, t.service_id, t.cancel_until, t.late_share_percent
    from jsonb_to_record(p_terms) as t(practitioner_id uuid, holder_member_id uuid, customer_member_id uuid, room_id uuid,
      starts_at timestamptz, ends_at timestamptz, line_id uuid, owner_kind text, unit text, mode text, units int,
      unit_price_minor bigint, amount_minor bigint, currency text, service_id uuid, cancel_until timestamptz,
      late_share_percent int);
end;
$fn$;
revoke execute on function public.session_room_hire_freeze(uuid, uuid, jsonb) from public, anon, authenticated;

-- ── 5. what is owed ─────────────────────────────────────────────────────────────────────────────────────────────────
create table public.session_room_hire_charges (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  reservation_id uuid not null,
  -- the whole hire, or the share of one cancelled too late
  kind text not null check (kind in ('hire', 'late_cancellation')),
  customer_member_id uuid,
  service_id uuid references public.services (id) on delete set null,
  -- the business's day it is owed for: the start of the hire, or the day it was cancelled; its month is invoiced together
  service_date date not null,
  description text not null check (char_length(description) between 1 and 300),
  unit text not null check (public.price_unit_known(unit)),
  units int not null check (units >= 1),
  unit_price_minor bigint not null check (unit_price_minor > 0),
  amount_minor bigint not null check (amount_minor = units * unit_price_minor),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  invoice_id uuid,
  -- why it could not be invoiced the last time it was tried
  held_reason text check (char_length(held_reason) <= 500),
  -- one use of a room is owed once, whoever asks and however often
  constraint session_room_hire_charges_once unique (reservation_id),
  foreign key (workspace_id, reservation_id) references public.session_room_reservations (workspace_id, id) on delete cascade,
  foreign key (workspace_id, customer_member_id) references public.members (workspace_id, id) on delete set null (customer_member_id),
  foreign key (workspace_id, invoice_id) references public.invoices (workspace_id, id)
);
select public.ensure_system_columns('session_room_hire_charges');
create index session_room_hire_charges_open on public.session_room_hire_charges (workspace_id, service_date) where invoice_id is null;
-- audience: the finances
select public.ensure_table_guards('public.session_room_hire_charges', array['viewFinances']);

-- The words of an invoice line for the hire of [p_room_id]: the service, the room, the day and the times of the business.
-- Names, dates and figures only, so they read the same in every language.
create or replace function public.session_room_hire_label(p_hire public.session_room_hires, p_service_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select left(concat_ws(' · ', (select s.name from public.services s where s.workspace_id = p_hire.workspace_id and s.id = p_service_id),
                        r.name, to_char(p_hire.starts_at at time zone w.timezone, 'YYYY-MM-DD HH24:MI')
                                || '–' || to_char(p_hire.ends_at at time zone w.timezone, 'HH24:MI')), 280)
    from public.session_rooms r join public.workspaces w on w.id = r.workspace_id
   where r.workspace_id = p_hire.workspace_id and r.id = p_hire.room_id
$fn$;
revoke execute on function public.session_room_hire_label(public.session_room_hires, uuid) from public, anon, authenticated;

-- Writes what the hires that are over owe, of reservation [p_reservation_id] only when given. One that still waits for its
-- approval, was cancelled, or whose practitioner is an employee on that day owes nothing.
create or replace function public.session_room_hire_charge_due(p_workspace_id uuid, p_reservation_id uuid default null)
returns void language sql security definer set search_path = public as $fn$
  insert into public.session_room_hire_charges (workspace_id, reservation_id, kind, customer_member_id, service_id,
    service_date, description, unit, units, unit_price_minor, amount_minor, currency)
  select h.workspace_id, h.reservation_id, 'hire', h.customer_member_id, h.service_id,
         (h.starts_at at time zone w.timezone)::date, public.session_room_hire_label(h, h.service_id),
         -- a flat price is one whole
         case when h.mode = 'flat' then 'flat' else h.unit end, case when h.mode = 'flat' then 1 else h.units end,
         case when h.mode = 'flat' then h.amount_minor else h.unit_price_minor end, h.amount_minor, h.currency
    from public.session_room_reservations x
    join public.session_room_hires h on h.reservation_id = x.id and h.superseded_at is null
    join public.workspaces w on w.id = x.workspace_id
   where x.workspace_id = p_workspace_id and (p_reservation_id is null or x.id = p_reservation_id)
     and x.state = 'reserved' and x.ends_at <= now()
     and not exists (select 1 from public.session_room_hire_charges c where c.reservation_id = x.id)
     and not public.session_room_hire_employed(x.workspace_id, h.practitioner_id, h.starts_at)
   order by x.starts_at, x.id
     -- a cancelling that began before the end is waited for, and its outcome read
     for update of x
  on conflict (reservation_id) do nothing
$fn$;
revoke execute on function public.session_room_hire_charge_due(uuid, uuid) from public, anon, authenticated;

-- Whether practitioner's member [p_me] may give the hired room up after the deadline, against the share: until it starts.
-- Takes the reservation's lock, so that no move changes the price before the cancelling that asks.
create or replace function public.session_room_hire_late_open(p_reservation_id uuid, p_me uuid)
returns boolean language plpgsql security definer set search_path = public as $fn$
begin
  perform pg_advisory_xact_lock(hashtextextended('session-room-reservation:' || p_reservation_id::text, 4353));
  return exists (
    select 1 from public.session_room_hires h join public.session_practitioners p on p.id = h.practitioner_id
     where h.reservation_id = p_reservation_id and h.superseded_at is null and p.member_id = p_me
       and h.starts_at > now() and public.session_room_hire_on(h.workspace_id));
end;
$fn$;
revoke execute on function public.session_room_hire_late_open(uuid, uuid) from public, anon, authenticated;

-- Writes what cancelling [p_r] costs, and answers whether it costs anything: the share told when it was reserved, when its
-- own practitioner cancels one that stood after the deadline. The business that takes a room back charges nobody for it.
create or replace function public.session_room_hire_cancelled(p_r public.session_room_reservations, p_me uuid)
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  v_h public.session_room_hires;
  v_owed bigint;
begin
  select h.* into v_h from public.session_room_hires h join public.session_practitioners p on p.id = h.practitioner_id
   where h.reservation_id = p_r.id and h.superseded_at is null and p.member_id = p_me;
  -- a request costs nothing to withdraw, unless it stood before and its practitioner moved it after the deadline
  if v_h.id is null or (p_r.state <> 'reserved' and p_r.hire_deadline_kept is null) or now() <= v_h.cancel_until or not public.session_room_hire_on(p_r.workspace_id)
     or public.session_room_hire_employed(p_r.workspace_id, v_h.practitioner_id, v_h.starts_at) then
    return false;
  end if;
  v_owed := round(v_h.amount_minor * v_h.late_share_percent / 100.0);
  if v_owed = 0 then
    return false;
  end if;
  insert into public.session_room_hire_charges (workspace_id, reservation_id, kind, customer_member_id, service_id,
    service_date, description, unit, units, unit_price_minor, amount_minor, currency)
  values (p_r.workspace_id, p_r.id, 'late_cancellation', v_h.customer_member_id, v_h.service_id,
          public.workspace_today(p_r.workspace_id),
          public.session_room_hire_label(v_h, v_h.service_id) || ' · ' || v_h.late_share_percent || ' %',
          'flat', 1, v_owed, v_owed, v_h.currency)
  on conflict (reservation_id) do nothing;
  return true;
end;
$fn$;
revoke execute on function public.session_room_hire_cancelled(public.session_room_reservations, uuid) from public, anon, authenticated;

-- ── 6. reserving, moving and cancelling ─────────────────────────────────────────────────────────────────────────────
-- Reserves a room, as before; a practitioner's own work is priced first and the price frozen with it.
-- restates 1267
CREATE OR REPLACE FUNCTION public.session_room_reserve_core(p_workspace_id uuid, p_request_id uuid, p_room_id uuid, p_purpose text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_practitioner_id uuid, p_note text, p_buffer_before integer, p_buffer_after integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_practitioner uuid := p_practitioner_id;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_span tstzrange;
  v_waits boolean;
  v_hire jsonb;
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
  -- what it costs, or why it cannot be hired, before the room is taken
  v_hire := public.session_room_hire_terms_for(p_workspace_id, p_room_id, p_purpose, v_practitioner, p_starts_at, p_ends_at, v_me);

  perform public.session_room_lock(p_workspace_id, array[p_room_id]);
  perform public.session_room_reservation_free(p_workspace_id, p_room_id, v_span, null);
  insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, state, starts_at, ends_at,
                                                buffer_before_minutes, buffer_after_minutes, occupied, note, reserved_by)
  values (p_workspace_id, p_room_id, v_practitioner, p_purpose, case when v_waits then 'requested' else 'reserved' end,
          p_starts_at, p_ends_at, p_buffer_before, p_buffer_after, v_span, v_note, v_me)
  returning * into v_r;
  perform public.session_room_hire_freeze(p_workspace_id, v_r.id, v_hire);
  if v_waits then
    perform public.session_room_reservation_ask(v_r.id, p_request_id, v_me);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, public.session_room_reservation_answer(v_r.id));
end;
$function$;
revoke execute on function public.session_room_reserve_core(uuid, uuid, uuid, text, timestamptz, timestamptz, uuid, text, int, int)
  from public, anon, authenticated;

-- Moves a reservation, as before; another time or room is priced again and the earlier price kept in the history.
-- restates 1267
CREATE OR REPLACE FUNCTION public.move_session_room_reservation_v1(p_workspace_id uuid, p_request_id uuid, p_reservation_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_room_id uuid DEFAULT NULL::uuid, p_buffer_before_minutes integer DEFAULT NULL::integer, p_buffer_after_minutes integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  v_requote boolean;
  v_hire jsonb;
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
  -- only another time or room is quoted again: a change of the buffers alone keeps the price told
  v_requote := (v_room, p_starts_at, p_ends_at) is distinct from (v_r.room_id, v_r.starts_at, v_r.ends_at);
  if v_requote then
    v_hire := public.session_room_hire_terms_for(p_workspace_id, v_room, v_r.purpose, v_r.practitioner_id, p_starts_at, p_ends_at,
                                                 v_me, v_r.id);
    v_r.hire_deadline_kept := public.session_room_hire_deadline_kept(v_r, v_me);
    v_r.moved_by := v_me;
  end if;
  perform public.session_room_reservation_free(p_workspace_id, v_room, v_span, v_r.id);
  update public.session_room_reservations
     set room_id = v_room, starts_at = p_starts_at, ends_at = p_ends_at, buffer_before_minutes = v_before,
         buffer_after_minutes = v_after, occupied = v_span, state = case when v_waits then 'requested' else 'reserved' end,
         event_id = null, moved_by = v_r.moved_by, hire_deadline_kept = v_r.hire_deadline_kept
   where id = v_r.id;
  if v_requote then
    perform public.session_room_hire_freeze(p_workspace_id, v_r.id, v_hire);
  end if;
  -- nobody decides on the time it left; untied first, so that this does not cancel the reservation
  update public.events set status = 'expired', decided_at = now() where id = v_r.event_id and status = 'pending';
  if v_waits then
    perform public.session_room_reservation_ask(v_r.id, p_request_id, v_me);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, public.session_room_reservation_answer(v_r.id));
end;
$function$;
revoke execute on function public.move_session_room_reservation_v1(uuid, uuid, uuid, timestamptz, timestamptz, uuid, int, int) from public, anon;
grant execute on function public.move_session_room_reservation_v1(uuid, uuid, uuid, timestamptz, timestamptz, uuid, int, int) to authenticated;

-- Cancels a reservation, as before; its practitioner may also cancel a hired room after the deadline, against the share.
-- The answer says that something is owed, not how much: whoever manages the services reads it too.
-- restates 1267
CREATE OR REPLACE FUNCTION public.cancel_session_room_reservation_v1(p_workspace_id uuid, p_request_id uuid, p_reservation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_r public.session_room_reservations;
  v_left int;
  v_owed boolean;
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
  -- a hired room is given up late against the share of its price, where one that costs nothing is refused
  v_r := public.session_room_reservation_release(p_reservation_id, null,
           v_any or public.session_room_hire_late_open(p_reservation_id, v_me));
  select count(*)::int into v_left from public.sessions s
   where s.workspace_id = p_workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_r.occupied;
  update public.session_room_reservations
     set state = 'cancelled', state_reason = 'cancelled', cancelled_at = now(), cancelled_by = v_me
   where id = v_r.id;
  v_owed := public.session_room_hire_cancelled(v_r, v_me);
  -- nobody decides on a reservation withdrawn
  update public.events set status = 'expired', decided_at = now() where id = v_r.event_id and status = 'pending';
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('reservation_id', v_r.id,
    'state', 'cancelled', 'sessions_left', v_left, 'late_charge', v_owed, 'replayed', false));
end;
$function$;
revoke execute on function public.cancel_session_room_reservation_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.cancel_session_room_reservation_v1(uuid, uuid, uuid) to authenticated;

-- For a purpose and a time, which rooms are free and why each other one is not, as before; a room that cannot be hired for
-- the practitioner's own work says so in the words of the refusal.
-- restates 1282
CREATE OR REPLACE FUNCTION public.session_room_reserve_check_v1(p_workspace_id uuid, p_purpose text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_reservation_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_moved public.session_room_reservations;
  v_purpose text := p_purpose;
  v_span tstzrange;
  -- whom the room would be for, where that is known: the reservation's practitioner, or the caller as one
  v_who uuid;
  v_room record;
  v_waits boolean;
  v_detail text;
  v_rooms jsonb := '[]'::jsonb;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  if p_reservation_id is not null then
    v_moved := public.session_room_reservation_of(p_workspace_id, p_reservation_id, v_me, v_any);
    v_purpose := v_moved.purpose;
  elsif v_purpose is null or v_purpose not in ('business', 'own_work', 'not_bookable')
        or (v_purpose = 'not_bookable' and not v_any) then
    perform public.refuse('DKO17', '{"reason": "purpose"}'::jsonb, 'no such purpose for this person');
  elsif not v_any and not exists (select 1 from public.session_practitioners p
                                   where p.workspace_id = p_workspace_id and p.member_id = v_me and p.retired_at is null) then
    perform public.refuse('DKO17', '{"reason": "not_own"}'::jsonb, 'a practitioner reserves a room for themselves only');
  end if;
  v_span := public.session_room_reservation_span(v_purpose, p_starts_at, p_ends_at,
                                                 coalesce(v_moved.buffer_before_minutes, 0), coalesce(v_moved.buffer_after_minutes, 0));
  v_who := coalesce(v_moved.practitioner_id, (select p.id from public.session_practitioners p
    where p.workspace_id = p_workspace_id and p.member_id = v_me and p.retired_at is null));
  for v_room in
    select r.id, r.name from public.session_rooms r
     where r.workspace_id = p_workspace_id and (r.retired_at is null or r.id = v_moved.room_id)
     order by lower(r.name), r.id
  loop
    begin
      v_waits := public.session_room_reservation_check(p_workspace_id, v_room.id, v_purpose, p_starts_at, p_ends_at, v_span, v_any)
                 -- a manager who moves a request does not decide it
                 or (v_any and coalesce(v_moved.state = 'requested', false));
      if (v_room.id, p_starts_at, p_ends_at) is distinct from (v_moved.room_id, v_moved.starts_at, v_moved.ends_at) then
        perform public.session_room_hire_terms_for(p_workspace_id, v_room.id, v_purpose, v_who, p_starts_at, p_ends_at, v_me, v_moved.id);
      end if;
      perform public.session_room_reservation_free(p_workspace_id, v_room.id, v_span, v_moved.id);
      v_rooms := v_rooms || jsonb_build_object('room_id', v_room.id, 'name', v_room.name, 'free', true, 'waits', v_waits);
    -- the room's own refusal is its answer here; any other error is one, and is raised
    exception when sqlstate 'DKO17' then
      get stacked diagnostics v_detail = pg_exception_detail;
      v_rooms := v_rooms || jsonb_build_object('room_id', v_room.id, 'name', v_room.name, 'free', false, 'refusal', v_detail::jsonb);
    end;
  end loop;
  return v_rooms;
end;
$function$;
revoke execute on function public.session_room_reserve_check_v1(uuid, text, timestamptz, timestamptz, uuid) from public, anon;
grant execute on function public.session_room_reserve_check_v1(uuid, text, timestamptz, timestamptz, uuid) to authenticated;

-- What the person confirms when their assistant reserves a room: now with what it costs them.
-- restates 1267
CREATE OR REPLACE FUNCTION public.mcp_target_reserve_room(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_room public.session_rooms;
  v_zone text;
  v_hire jsonb;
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
  begin
    v_hire := public.session_room_hire_terms(p_workspace_id, v_room.id, p_args ->> 'purpose',
      (select p.id from public.session_practitioners p
        where p.workspace_id = p_workspace_id and p.member_id = public.session_caller_member(p_workspace_id) and p.retired_at is null),
      public.mcp_time_arg(p_args, 'starts_at'), public.mcp_time_arg(p_args, 'ends_at'));
  exception when sqlstate 'DKO17' then
    -- the operation itself says why the room cannot be hired
    v_hire := null;
  end;
  return jsonb_strip_nulls(jsonb_build_object('kind', 'room_reservation', 'room', v_room.name, 'purpose', p_args ->> 'purpose',
    'starts_local', to_char(public.mcp_time_arg(p_args, 'starts_at') at time zone v_zone, 'YYYY-MM-DD"T"HH24:MI'),
    'ends_local', to_char(public.mcp_time_arg(p_args, 'ends_at') at time zone v_zone, 'YYYY-MM-DD"T"HH24:MI'),
    'note', nullif(btrim(coalesce(p_args ->> 'note', '')), ''),
    -- the person confirms what they will be invoiced; the assistant is not told
    'price_minor', v_hire -> 'amount_minor', 'currency', v_hire -> 'currency',
    -- a name given to another room since is another room, and another price is not the one confirmed
    'revision', concat_ws(' ', v_room.id, v_hire ->> 'amount_minor', v_hire ->> 'currency')));
end;
$function$;
revoke execute on function public.mcp_target_reserve_room(uuid, jsonb) from public, anon, authenticated;

-- ── 7. the invoice ──────────────────────────────────────────────────────────────────────────────────────────────────
-- The unit an invoice line for hire counts in, by its UN/ECE code where there is one.
create or replace function public.session_room_hire_line_unit(p_unit text)
returns jsonb language sql immutable set search_path = public as $fn$
  select case p_unit
    when 'hour' then '{"code": "hour", "label": "h", "un_ece_code": "HUR"}'
    when 'day' then '{"code": "day", "label": "d", "un_ece_code": "DAY"}'
    when 'week' then '{"code": "week", "label": "wk", "un_ece_code": "WEE"}'
    when 'month' then '{"code": "month", "label": "mo", "un_ece_code": "MON"}'
    when 'year' then '{"code": "year", "label": "yr", "un_ece_code": "ANN"}'
    else '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'
  end::jsonb
$fn$;
revoke execute on function public.session_room_hire_line_unit(text) from public, anon, authenticated;

-- The draft of one invoice to [p_customer_id] for the charges [p_charges], one line each. The rate a practitioner sees is
-- what they pay, so a line's price includes the tax; its category and rate are those of the service it is invoiced as.
create or replace function public.session_room_hire_draft(p_workspace_id uuid, p_customer_id uuid, p_charges uuid[])
returns public.standalone_invoice_drafts language plpgsql security definer set search_path = public as $fn$
declare
  v_draft public.standalone_invoice_drafts;
begin
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
  select p_workspace_id, p_customer_id, max(c.service_date), public.workspace_today(p_workspace_id),
         jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'line_id', c.id, 'description', c.description, 'quantity', c.units::text,
           'unit_price', trim_scale(c.unit_price_minor::numeric / power(10::numeric, public.currency_minor_digits(c.currency)))::text,
           'basis', 'gross', 'supply', s.supply_class, 'base_quantity', '1',
           'unit', public.session_room_hire_line_unit(c.unit), 'service_id', s.id, 'vat_rate_id', s.vat_rate_id))
           order by c.service_date, c.description, c.id)
    from public.session_room_hire_charges c
    -- the service it was priced as, or the one chosen now when that one is gone
    join public.services s on s.workspace_id = c.workspace_id
         and s.id = coalesce(c.service_id, public.session_room_hire_service(c.workspace_id))
   where c.workspace_id = p_workspace_id and c.id = any (p_charges)
  returning * into v_draft;
  return v_draft;
end;
$fn$;
revoke execute on function public.session_room_hire_draft(uuid, uuid, uuid[]) from public, anon, authenticated;

-- Notes on the open charges whom they are invoiced to now, and why those that cannot be invoiced at all are held.
create or replace function public.session_room_hire_charges_ready(p_workspace_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  -- a practitioner linked to another customer since is invoiced there; one no longer linked, where they were
  update public.session_room_hire_charges c set customer_member_id = b.member_id
    from public.session_room_hires h, public.session_practitioner_billing_customers b
   where c.workspace_id = p_workspace_id and c.invoice_id is null and h.reservation_id = c.reservation_id
     and h.superseded_at is null and b.practitioner_id = h.practitioner_id and c.customer_member_id is distinct from b.member_id;
  update public.session_room_hire_charges c set held_reason = n.reason
    from (select x.id, case when x.customer_member_id is null then 'unknown_subject'
                            when x.currency <> w.currency_code then 'currency'
                            when coalesce(x.service_id, public.session_room_hire_service(x.workspace_id)) is null then 'no_hire_service'
                            -- put right since; what the invoice itself lacked stays until it is tried again
                            when x.held_reason not in ('unknown_subject', 'currency', 'no_hire_service') then x.held_reason
                       end as reason
            from public.session_room_hire_charges x join public.workspaces w on w.id = x.workspace_id
           where x.workspace_id = p_workspace_id and x.invoice_id is null) n
   where c.id = n.id and c.held_reason is distinct from n.reason;
end;
$fn$;
revoke execute on function public.session_room_hire_charges_ready(uuid) from public, anon, authenticated;

-- In whose name an invoice nobody makes by hand is issued: the caller, else whoever linked the customer while they are
-- still active here, else the owner.
create or replace function public.session_room_hire_issuer(p_workspace_id uuid, p_customer_id uuid)
returns public.members language sql stable security definer set search_path = public as $fn$
  select m.* from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active'
     and (m.is_owner or m.id = public.session_caller_member(p_workspace_id)
          or exists (select 1 from public.session_practitioner_billing_customers b
                      where b.workspace_id = p_workspace_id and b.member_id = p_customer_id and b.linked_by_member_id = m.id))
   order by m.id = public.session_caller_member(p_workspace_id) desc nulls last, m.is_owner, m.joined_at, m.id
   limit 1
$fn$;
revoke execute on function public.session_room_hire_issuer(uuid, uuid) from public, anon, authenticated;

-- Invoices what is owed for hired rooms and answers how many invoices it made: one per reservation, or per customer for each
-- month that is over, whichever the business chose; at most 100 lines each. Run twice, or by two at once, it invoices
-- nothing twice. For whoever issues invoices, and for the job.
create or replace function public.session_room_hire_bill_due(p_workspace_id uuid)
returns integer language plpgsql security definer set search_path = public as $fn$
declare
  v_each boolean;
  v_month date;
  v_group record;
  v_invoice uuid;
  v_detail text;
  v_count int := 0;
begin
  if public.mcp_is_delegated() or (auth.uid() is not null and not public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'the hire of rooms is invoiced by whoever issues invoices');
  end if;
  if not public.session_room_hire_on(p_workspace_id) then
    return 0;
  end if;
  -- the lock every invoice of the business takes, first: a second run waits here and then finds the charges invoiced
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  perform public.session_room_hire_charge_due(p_workspace_id);
  perform public.session_room_hire_charges_ready(p_workspace_id);
  v_each := public.setting_value(p_workspace_id, 'sessions.room_hire_invoicing') #>> '{}' = 'reservation';
  v_month := date_trunc('month', public.workspace_today(p_workspace_id))::date;
  for v_group in
    select o.customer_member_id as customer, array_agg(o.id) as charges
      from (select c.id, c.customer_member_id, case when v_each then c.id::text else to_char(c.service_date, 'YYYY-MM') end as key,
                   (row_number() over (partition by c.customer_member_id, date_trunc('month', c.service_date)
                                       order by c.service_date, c.description, c.id) - 1) / 100 as part
              from public.session_room_hire_charges c join public.workspaces w on w.id = c.workspace_id
             where c.workspace_id = p_workspace_id and c.invoice_id is null and (v_each or c.service_date < v_month)
               and c.customer_member_id is not null and c.currency = w.currency_code
               and coalesce(c.service_id, public.session_room_hire_service(c.workspace_id)) is not null) o
     group by o.customer_member_id, o.key, o.part
     order by o.key, o.customer_member_id, o.part
  loop
    begin
      v_invoice := public.standalone_invoice_issue_core(p_workspace_id,
        public.session_room_hire_issuer(p_workspace_id, v_group.customer),
        public.session_room_hire_draft(p_workspace_id, v_group.customer, v_group.charges));
      update public.session_room_hire_charges c set invoice_id = v_invoice, held_reason = null where c.id = any (v_group.charges);
      v_count := v_count + 1;
    -- one customer whose invoice lacks something holds up nobody else; the reason is kept and the next run tries again
    exception when sqlstate 'DKI01' then
      get stacked diagnostics v_detail = pg_exception_detail;
      update public.session_room_hire_charges c set held_reason = left(coalesce(nullif(v_detail, ''), 'DKI01'), 500)
       where c.id = any (v_group.charges);
    end;
  end loop;
  return v_count;
end;
$fn$;
revoke execute on function public.session_room_hire_bill_due(uuid) from public, anon;
grant execute on function public.session_room_hire_bill_due(uuid) to authenticated;

-- Invoices reservation [p_reservation_id] now, whichever way the business invoices, and answers {invoice_id, number,
-- replayed}. Asked again, also after a lost answer, it names the invoice there is. For whoever issues invoices.
create or replace function public.session_room_hire_invoice_v1(p_workspace_id uuid, p_reservation_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_c public.session_room_hire_charges;
  v_draft public.standalone_invoice_drafts;
  v_done jsonb;
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'sessionRoomHire',
                               'the hire of a room is invoiced by whoever issues invoices', 'hiring out rooms is not switched on');
  if not exists (select 1 from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_reservation_id) then
    perform public.refuse('DKO17', '{"reason": "unknown"}'::jsonb, 'no such reservation');
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  perform public.session_room_hire_charge_due(p_workspace_id, p_reservation_id);
  perform public.session_room_hire_charges_ready(p_workspace_id);
  select * into v_c from public.session_room_hire_charges c where c.workspace_id = p_workspace_id and c.reservation_id = p_reservation_id;
  if v_c.id is null then
    perform public.refuse('DKO17', '{"reason": "hire_not_due"}'::jsonb, 'nothing is owed for this reservation, or not yet');
  elsif v_c.invoice_id is not null then
    return (select jsonb_build_object('invoice_id', i.id, 'number', i.number, 'replayed', true)
              from public.invoices i where i.id = v_c.invoice_id);
  elsif v_c.held_reason in ('unknown_subject', 'currency', 'no_hire_service') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = v_c.held_reason;
  end if;
  v_draft := public.session_room_hire_draft(p_workspace_id, v_c.customer_member_id, array[v_c.id]);
  v_done := public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision, p_request_id);
  update public.session_room_hire_charges c set invoice_id = (v_done ->> 'invoice_id')::uuid, held_reason = null where c.id = v_c.id;
  return v_done;
end;
$fn$;
revoke execute on function public.session_room_hire_invoice_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.session_room_hire_invoice_v1(uuid, uuid, uuid) to authenticated;

-- The job: every business that hires out rooms, one after the other.
create or replace function public.session_room_hire_bill_tick()
returns integer language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_count int := 0;
begin
  for v_ws in select w.id from public.workspaces w
               where exists (select 1 from public.session_room_hires h where h.workspace_id = w.id)
               order by w.id loop
    v_count := v_count + public.session_room_hire_bill_due(v_ws);
  end loop;
  return v_count;
end;
$fn$;
revoke execute on function public.session_room_hire_bill_tick() from public, anon, authenticated;
grant execute on function public.session_room_hire_bill_tick() to service_role;

do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('deskilo-session-room-hire')
      where exists (select 1 from cron.job where jobname = 'deskilo-session-room-hire');
    perform cron.schedule('deskilo-session-room-hire', '23 * * * *', $job$select public.session_room_hire_bill_tick()$job$);
  else
    raise notice 'pg_cron unavailable: an operator runs session_room_hire_bill_tick() instead';
  end if;
end
$cron$;

-- ── 8. reading the price ────────────────────────────────────────────────────────────────────────────────────────────
-- Whether the caller may read what practitioner [p_practitioner_id] pays: the finances, or that practitioner themselves.
create or replace function public.session_room_hire_reads(p_workspace_id uuid, p_practitioner_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not public.mcp_is_delegated()
     and (public.has_permission(p_workspace_id, 'viewFinances')
          or exists (select 1 from public.session_practitioners p
                      where p.workspace_id = p_workspace_id and p.id = p_practitioner_id
                        and p.member_id = public.session_caller_member(p_workspace_id)))
$fn$;
revoke execute on function public.session_room_hire_reads(uuid, uuid) from public, anon, authenticated;

-- What the room would cost for own work at that time, before it is reserved: {charged: false} when nothing is hired, else
-- {charged: true} with unit, mode, units, unit_price_minor, amount_minor, currency, cancel_until and late_share_percent,
-- or with {hidden: true} instead for whoever reserves for a practitioner without reading their price. These are the terms
-- the caller would freeze: what the business reserves or moves for a practitioner has its start as cancel_until, and a
-- deadline the practitioner missed before a move of their own stays in the past. With [p_reservation_id] it is the price of
-- moving that reservation there, else of a new one. Refuses as the reservation would. Without [p_practitioner_id] it is the
-- caller's own price.
create or replace function public.session_room_hire_quote_v1(p_workspace_id uuid, p_room_id uuid, p_starts_at timestamptz,
                                                             p_ends_at timestamptz, p_practitioner_id uuid default null,
                                                             p_reservation_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_moved public.session_room_reservations;
  v_who public.session_practitioners;
  v_hire jsonb;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  if p_reservation_id is not null then
    v_moved := public.session_room_reservation_of(p_workspace_id, p_reservation_id, v_me, v_any);
    if v_moved.purpose <> 'own_work' then
      return '{"charged": false}'::jsonb;
    end if;
  end if;
  -- a reservation keeps its practitioner, also one retired since
  select * into v_who from public.session_practitioners p
   where p.workspace_id = p_workspace_id
     and case when v_moved.id is not null then p.id = v_moved.practitioner_id
              when p_practitioner_id is null then p.member_id = v_me and p.retired_at is null
              else p.id = p_practitioner_id and p.retired_at is null end;
  if not v_any and v_who.member_id is distinct from v_me then
    perform public.refuse('DKO17', '{"reason": "not_own"}'::jsonb, 'a practitioner reserves a room for themselves only');
  elsif v_who.id is null then
    perform public.refuse('DKO17', '{"reason": "practitioner_unknown"}'::jsonb, 'no such practitioner');
  elsif not exists (select 1 from public.session_rooms r where r.workspace_id = p_workspace_id and r.id = p_room_id
                      and (r.retired_at is null or r.id = v_moved.room_id)) then
    perform public.refuse('DKO17', '{"reason": "room_unknown"}'::jsonb, 'no such room');
  end if;
  -- a time no reservation can have is refused as one, not for want of a price
  perform public.session_room_reservation_span('own_work', p_starts_at, p_ends_at, 0, 0);
  if v_moved.id is not null and (p_room_id, p_starts_at, p_ends_at) = (v_moved.room_id, v_moved.starts_at, v_moved.ends_at) then
    -- not a move: the price in force stays
    select to_jsonb(h) into v_hire from public.session_room_hires h where h.reservation_id = v_moved.id and h.superseded_at is null;
  else
    v_hire := public.session_room_hire_terms_for(p_workspace_id, p_room_id, 'own_work', v_who.id, p_starts_at, p_ends_at, v_me, v_moved.id);
  end if;
  if v_hire is null then
    return '{"charged": false}'::jsonb;
  elsif not public.session_room_hire_reads(p_workspace_id, v_who.id) then
    return '{"charged": true, "hidden": true}'::jsonb;
  end if;
  return jsonb_build_object('charged', true, 'unit', v_hire -> 'unit', 'mode', v_hire -> 'mode', 'units', v_hire -> 'units',
    'unit_price_minor', v_hire -> 'unit_price_minor', 'amount_minor', v_hire -> 'amount_minor', 'currency', v_hire -> 'currency',
    'cancel_until', v_hire -> 'cancel_until', 'late_share_percent', v_hire -> 'late_share_percent');
end;
$fn$;
revoke execute on function public.session_room_hire_quote_v1(uuid, uuid, timestamptz, timestamptz, uuid, uuid) from public, anon;
grant execute on function public.session_room_hire_quote_v1(uuid, uuid, timestamptz, timestamptz, uuid, uuid) to authenticated;

-- The frozen price of a reservation, for its practitioner and for viewFinances: {prices: [...], charge: {...}}. The prices
-- are newest first, the one in force without superseded_at; the charge is null while nothing is owed. It stays readable
-- with the feature off. To anyone else in the business the reservation is unknown.
create or replace function public.session_room_hire_v1(p_workspace_id uuid, p_reservation_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_r public.session_room_reservations;
begin
  if public.session_caller_member(p_workspace_id) is null then
    perform public.refuse('DKN01', null, 'not allowed to read the price of a reservation');
  end if;
  select * into v_r from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_reservation_id;
  if v_r.id is null
     or not public.session_room_hire_reads(p_workspace_id, v_r.practitioner_id) then
    perform public.refuse('DKO17', '{"reason": "unknown"}'::jsonb, 'no such reservation');
  end if;
  return jsonb_build_object(
    'prices', coalesce((select jsonb_agg(jsonb_build_object('room_id', h.room_id, 'starts_at', h.starts_at, 'ends_at', h.ends_at,
        'unit', h.unit, 'mode', h.mode, 'units', h.units, 'unit_price_minor', h.unit_price_minor, 'amount_minor', h.amount_minor,
        'currency', h.currency, 'cancel_until', h.cancel_until, 'late_share_percent', h.late_share_percent,
        'superseded_at', h.superseded_at) order by h.superseded_at desc nulls first, h.id)
        from public.session_room_hires h where h.workspace_id = p_workspace_id and h.reservation_id = v_r.id), '[]'::jsonb),
    'charge', (select jsonb_build_object('kind', c.kind, 'amount_minor', c.amount_minor, 'currency', c.currency,
        'service_date', c.service_date, 'invoice_id', c.invoice_id, 'invoice_number', i.number, 'held_reason', c.held_reason)
        from public.session_room_hire_charges c left join public.invoices i on i.id = c.invoice_id
       where c.workspace_id = p_workspace_id and c.reservation_id = v_r.id));
end;
$fn$;
revoke execute on function public.session_room_hire_v1(uuid, uuid) from public, anon;
grant execute on function public.session_room_hire_v1(uuid, uuid) to authenticated;

-- Who made or moved a reservation: {name, business}, business unless it was its practitioner; null when nobody is named.
create or replace function public.session_room_actor(p_practitioner_id uuid, p_member_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('name', public.account_display_name(m.user_id),
                            'business', not public.session_room_hire_by_practitioner(m.workspace_id, p_practitioner_id, m.id))
    from public.members m where m.id = p_member_id
$fn$;
revoke execute on function public.session_room_actor(uuid, uuid) from public, anon, authenticated;

-- As before, and to whoever may read a reservation whole also made_by and moved_by.
-- restates 1267
CREATE OR REPLACE FUNCTION public.session_room_reservations_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
                  'buffer_after_minutes', x.buffer_after_minutes, 'note', x.note,
                  'made_by', public.session_room_actor(x.practitioner_id, x.reserved_by),
                  'moved_by', public.session_room_actor(x.practitioner_id, x.moved_by))
                else '{}'::jsonb end
             order by lower(x.occupied), r.name, x.id)
      from public.session_room_reservations x
      join public.session_rooms r on r.workspace_id = x.workspace_id and r.id = x.room_id
      left join public.session_practitioners p on p.workspace_id = x.workspace_id and p.id = x.practitioner_id
      cross join lateral (select coalesce(p.member_id = v_me, false) as mine) o
     where x.workspace_id = p_workspace_id and x.state in ('requested', 'reserved')
       and x.occupied && tstzrange(p_from, p_to, '[)')), '[]'::jsonb);
end;
$function$;
revoke execute on function public.session_room_reservations_v1(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.session_room_reservations_v1(uuid, timestamptz, timestamptz) to authenticated;

-- ── 9. the exports ──────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_practitioner_billing_customers', 'viewFinances'),
('session_room_hire_charges', 'viewFinances'),
('session_room_hires', 'viewFinances');
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('session_practitioner_billing_customers', 'session_practitioner_billing_customers', 'member_id', 'member_in_workspace'),
('session_room_hire_charges', 'session_room_hire_charges', 'customer_member_id', 'member_in_workspace'),
('session_room_hires', 'session_room_hires', 'holder_member_id', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1286);
