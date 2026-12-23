-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three new tables, two settings and one feature row; a completed session without an engagement may still be given one; an
-- app of the last release knows none of it and works as before)
--
-- What a freelance teacher earns, confirmed once a period and owed once.
--
--   * session_fee_rules: per engagement with a supplier, for every service or for one, an amount per session or per hour from a
--     day on. The rule in force on the day the session starts, where the business is, counts.
--   * session_fee_statement_propose_v1: one statement per supplier and period, one line per session and teacher. A session
--     without an engagement, without a rule or not closed yet is listed as to settle.
--   * session_fee_statement_line_v1: adjustments under their name, and corrections of a session confirmed before.
--   * session_fee_statement_confirm_v1: keeps the lines, and makes one supplier bill of the total or waits for the invoice, as
--     the business set it. The bill is approved by a second person like any other; only the approval makes it owed.
--   * session_fee_statement_link_invoice_v1: the supplier's invoice takes the place of that bill or becomes its evidence.
--   * session_fee_my_statements_v1: a teacher reads their own confirmed lines.
--
-- Locks are taken in one order everywhere: the request, the fees of the business, the statement, the bills by their id, the
-- payable.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('sessionFreelanceFees', 'sessions', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.sessionFreelanceFees', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.sessions"],"process":"billingPayments"}')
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- the level purchases/full lists sessionFreelanceFees (dart run tool/build_setup_steps.dart)
-- restates 1326
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments","oneTimeCustomers","sessionRequests","sessionRoomReservations","sessionRoomHire"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr","sessionFreelanceFees"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["multiSite","environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.fee_period', 'enum', '"month"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["month"]'::jsonb, 'freelance fees', 'The time one statement of a freelance teacher''s fees covers: month = the sessions of one calendar month, by the day they start in the time zone of the business.'),
('sessions.fee_on_confirm', 'enum', '"generate"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["generate","await"]'::jsonb, 'freelance fees', 'What a confirmed statement of fees does: generate = it makes one supplier bill of its total, which a second person approves; await = it makes none, and the invoice of the teacher is the bill.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── what is kept ────────────────────────────────────────────────────────────────────────────────────────────────────

-- What a teacher earns under one engagement, for every service of it or for one, from a day on.
create table public.session_fee_rules (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  engagement_id uuid not null,
  service_id uuid,
  basis text not null check (basis in ('session', 'hour')),
  amount_minor bigint not null check (amount_minor between 0 and 2147483647),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  valid_from date not null,
  valid_until date,
  unique (workspace_id, id),
  foreign key (workspace_id, engagement_id) references public.session_practitioner_engagements (workspace_id, id) on delete cascade,
  foreign key (workspace_id, service_id) references public.services (workspace_id, id),
  constraint session_fee_rules_dates check (valid_until is null or valid_from < valid_until),
  -- one amount for an engagement and a service on a day; the rule for every service stands beside those for one
  constraint session_fee_rules_no_overlap exclude using gist (engagement_id with =,
    (coalesce(service_id, '00000000-0000-0000-0000-000000000000'::uuid)) with =, daterange(valid_from, valid_until, '[)') with &&)
);
select public.ensure_system_columns('session_fee_rules');
create index session_fee_rules_service on public.session_fee_rules (workspace_id, service_id) where service_id is not null;

-- One supplier's fees of one period. [period_end] is the first day after it.
create table public.session_fee_statements (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  supplier_id uuid not null,
  period_start date not null,
  period_end date not null,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  state text not null default 'proposed' check (state in ('proposed', 'confirmed')),
  revision int not null default 1 check (revision >= 1),
  confirmed_at timestamptz,
  confirmed_by uuid,
  -- the bill the fees are owed by, and whether the business made it or the supplier's invoice is it
  document_id uuid,
  document_origin text check (document_origin in ('generated', 'invoice')),
  -- the supplier's invoice; beside a generated bill that was approved before it came, it is the evidence of that bill
  invoice_id uuid,
  -- the invoice less the statement, as a person accepted it
  accepted_difference_minor bigint,
  unique (workspace_id, id),
  unique (workspace_id, supplier_id, period_start),
  foreign key (workspace_id, supplier_id) references public.suppliers (workspace_id, id),
  foreign key (workspace_id, confirmed_by) references public.members (workspace_id, id) on delete set null (confirmed_by),
  foreign key (workspace_id, document_id) references public.purchase_documents (workspace_id, id),
  foreign key (workspace_id, invoice_id) references public.purchase_documents (workspace_id, id),
  constraint session_fee_statements_period check (period_start < period_end),
  constraint session_fee_statements_confirmed check ((state = 'confirmed') = (confirmed_at is not null)),
  constraint session_fee_statements_document check ((document_id is null) = (document_origin is null)),
  constraint session_fee_statements_invoice check (document_origin <> 'invoice' or invoice_id = document_id)
);
select public.ensure_system_columns('session_fee_statements');
-- a bill pays the fees of one statement
create unique index session_fee_statements_one_document on public.session_fee_statements (document_id) where document_id is not null;
create unique index session_fee_statements_one_invoice on public.session_fee_statements (invoice_id) where invoice_id is not null;

-- The lines of a statement: a session and its teacher; an adjustment, named; or a correction of a line confirmed before.
create table public.session_fee_lines (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  statement_id uuid not null,
  kind text not null check (kind in ('session', 'adjustment', 'correction')),
  session_id uuid,
  practitioner_id uuid,
  -- the teacher's own member, written when the statement is confirmed: from then on the line is theirs to read
  member_id uuid,
  engagement_id uuid,
  service_id uuid,
  day date,
  starts_at timestamptz,
  minutes int check (minutes >= 0),
  outcome text check (outcome in ('held', 'called_off')),
  booked int check (booked >= 0),
  attended int check (attended >= 0),
  no_shows int check (no_shows >= 0),
  late_cancelled int check (late_cancelled >= 0),
  rule_id uuid,
  basis text check (basis in ('session', 'hour')),
  rate_minor bigint check (rate_minor >= 0),
  fee_minor bigint not null check (fee_minor between -2147483647 and 2147483647),
  label text check (char_length(btrim(label)) between 1 and 120),
  corrects_line_id uuid,
  unique (workspace_id, id),
  foreign key (workspace_id, statement_id) references public.session_fee_statements (workspace_id, id) on delete cascade,
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete set null (member_id),
  foreign key (workspace_id, engagement_id) references public.session_practitioner_engagements (workspace_id, id),
  foreign key (workspace_id, service_id) references public.services (workspace_id, id),
  foreign key (workspace_id, rule_id) references public.session_fee_rules (workspace_id, id),
  foreign key (workspace_id, corrects_line_id) references public.session_fee_lines (workspace_id, id),
  constraint session_fee_lines_session check (kind <> 'session' or (fee_minor >= 0 and corrects_line_id is null
    and num_nonnulls(session_id, practitioner_id, engagement_id, service_id, day, starts_at, minutes, outcome, booked, attended,
                     no_shows, late_cancelled) = 12
    and (outcome = 'held') = (rate_minor is not null) and (basis is null) = (rate_minor is null))),
  constraint session_fee_lines_named check ((kind = 'session') = (label is null)),
  constraint session_fee_lines_correction check ((kind = 'correction') = (corrects_line_id is not null)),
  constraint session_fee_lines_adjustment check (kind <> 'adjustment' or session_id is null)
);
select public.ensure_system_columns('session_fee_lines');
create index session_fee_lines_statement on public.session_fee_lines (workspace_id, statement_id);
create index session_fee_lines_member on public.session_fee_lines (member_id) where member_id is not null;
create index session_fee_lines_rule on public.session_fee_lines (rule_id) where rule_id is not null;
-- a session is paid once to each teacher who gave it, whatever the statement; what changes it later is a correction, which
-- names the line and stands once on a statement
create unique index session_fee_lines_once on public.session_fee_lines (session_id, practitioner_id) where kind = 'session';
create unique index session_fee_lines_corrected_once on public.session_fee_lines (corrects_line_id, statement_id)
  where corrects_line_id is not null;

create trigger session_fee_rules_rules before insert or update or delete on public.session_fee_rules
  for each row execute function public.session_model_rules();

-- A confirmed statement keeps its period, its supplier and its lines. What still changes on it is the bill it is owed by.
create function public.session_fee_statements_guard()
returns trigger language plpgsql security definer set search_path = public as $function$
declare
  v_open text[] := array['document_id', 'document_origin', 'invoice_id', 'accepted_difference_minor', 'revision', 'confirmed_by'];
begin
  if old.state = 'confirmed'
     and (to_jsonb(old) - public.system_column_names() - v_open) is distinct from (to_jsonb(new) - public.system_column_names() - v_open) then
    perform public.refuse('DKO18', '{"reason": "statement_confirmed"}'::jsonb, 'a confirmed statement is not changed');
  end if;
  return new;
end;
$function$;
revoke execute on function public.session_fee_statements_guard() from public, anon, authenticated;
create trigger session_fee_statements_guard before update on public.session_fee_statements
  for each row execute function public.session_fee_statements_guard();

create function public.session_fee_lines_guard()
returns trigger language plpgsql security definer set search_path = public as $function$
declare
  v_old jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) - public.system_column_names() - 'member_id' end;
  v_new jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) - public.system_column_names() - 'member_id' end;
begin
  -- a business deleted takes its statements with it; a member deleted leaves the line without them
  if v_old is distinct from v_new
     and exists (select 1 from public.workspaces w where w.id = coalesce(new.workspace_id, old.workspace_id))
     and exists (select 1 from public.session_fee_statements t
                  where t.id in (old.statement_id, new.statement_id) and t.state = 'confirmed') then
    perform public.refuse('DKO18', '{"reason": "statement_confirmed"}'::jsonb, 'a confirmed statement is not changed');
  end if;
  return coalesce(new, old);
end;
$function$;
revoke execute on function public.session_fee_lines_guard() from public, anon, authenticated;
create trigger session_fee_lines_guard before insert or update or delete on public.session_fee_lines
  for each row execute function public.session_fee_lines_guard();

-- read as the finances are; written by the commands below alone. A teacher reads their own lines through a function.
select public.ensure_table_guards('public.session_fee_rules', array['viewFinances']);
select public.ensure_table_guards('public.session_fee_statements', array['viewFinances']);
select public.ensure_table_guards('public.session_fee_lines', array['viewFinances']);

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_fee_rules', 'viewFinances'),
('session_fee_statements', 'viewFinances'),
('session_fee_lines', 'viewFinances');
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('session_fee_lines', 'session_fee_lines', 'member_id', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

-- ── a session held without an engagement can still be told its engagement ───────────────────────────────────────────

-- A completed session keeps the engagement it was given under. One given under none, or under "not stated", has nothing to
-- keep: a person may still name the engagement that was in force on its day, or its fee could never be settled.
do $patch$
declare
  v_def text := pg_get_functiondef('public.sessions_engagement()'::regprocedure);
  v_old text := $o$    if old.state = 'completed' then$o$;
begin
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
    raise exception 'sessions_engagement anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute replace(v_def, v_old, $n$    if old.state = 'completed'
       and (new.engagement_id is not distinct from old.engagement_id
            or exists (select 1 from public.session_practitioner_engagements e
                        where e.id = old.engagement_id and e.kind <> 'unstated')) then$n$);
end
$patch$;

-- ── who may, and what a statement is made of ────────────────────────────────────────────────────────────────────────

-- The member who sets or confirms fees: both rights, the features on, never an assistant. Asked before anything else, a
-- replay included.
create function public.session_fee_actor(p_workspace_id uuid)
returns uuid language plpgsql stable security definer set search_path = public as $function$
declare
  v_refusal constant text := 'only whoever manages the purchases and reads the finances sets the fees of teachers';
  v_me uuid := public.command_actor(p_workspace_id, 'viewFinances', 'sessionFreelanceFees', v_refusal);
begin
  if not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception '%', v_refusal using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    raise exception 'the feature is off' using errcode = 'DKN01';
  end if;
  return v_me;
end;
$function$;
revoke execute on function public.session_fee_actor(uuid) from public, anon, authenticated;

-- Every command on fees of a business waits for the one before it: a session settled late may go on either of two
-- statements, and one supplier's session may become another's.
create function public.session_fee_lock(p_workspace_id uuid)
returns void language sql volatile security definer set search_path = public as $function$
  select pg_advisory_xact_lock(hashtextextended('session_fees:' || p_workspace_id::text, 0));
$function$;
revoke execute on function public.session_fee_lock(uuid) from public, anon, authenticated;

-- The sessions statement [p_statement] is about, one row for each teacher who gave one under a contract with its supplier:
-- those of the period, and those of a period already confirmed that were settled since. [settle] is null for a line, else
-- says what is missing: the engagement, the rule, or the closing of the attendance.
create function public.session_fee_sessions(p_statement public.session_fee_statements)
returns table (session_id uuid, practitioner_id uuid, engagement_id uuid, service_id uuid, day date, starts_at timestamptz,
  minutes int, outcome text, booked int, attended int, no_shows int, late_cancelled int, rule_id uuid, basis text,
  rate_minor bigint, fee_minor bigint, settle text, revision int)
language sql stable security definer set search_path = public as $function$
  with confirmed as (
    select t.period_start, t.period_end from public.session_fee_statements t
     where t.workspace_id = p_statement.workspace_id and t.supplier_id = p_statement.supplier_id and t.state = 'confirmed'
       and t.period_start < p_statement.period_start
  ), given as (
    -- the day a session starts on where the business is: it decides the period and the rule
    select s.*, g.practitioner_id as teacher, g.engagement_id as under, d.day,
           (d.day >= p_statement.period_start and d.day < p_statement.period_end) as own_period
      from public.sessions s
      join public.workspaces w on w.id = s.workspace_id
      cross join lateral (select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day) d
      cross join lateral public.session_given_by(s.id) g
     where s.workspace_id = p_statement.workspace_id
       and s.starts_at < p_statement.period_end + 2
       and s.starts_at >= least(p_statement.period_start, (select min(c.period_start) from confirmed c)) - 2
       -- a session the timetable replaced was never called off: the one that took its place is there
       and (s.state = 'completed' or (s.state = 'cancelled' and s.state_reason is distinct from 'entry_changed')
            or (s.state in ('scheduled', 'held_for_payment') and s.ends_at < now()))
       and ((d.day >= p_statement.period_start and d.day < p_statement.period_end)
            or exists (select 1 from confirmed c where d.day >= c.period_start and d.day < c.period_end))
  ), paid as (
    select v.*, e.kind as engagement_kind, l.supplier_id as owed_to,
           round(extract(epoch from v.ends_at - v.starts_at) / 60)::int as length_minutes
      from given v
      left join public.session_practitioner_engagements e on e.workspace_id = v.workspace_id and e.id = v.under
      left join public.session_practitioner_engagement_suppliers l on l.engagement_id = e.id
     where not exists (select 1 from public.session_fee_lines x join public.session_fee_statements t on t.id = x.statement_id
                        where x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher
                          and t.id <> p_statement.id and (t.state = 'confirmed' or not v.own_period))
       and not (p_statement.state = 'confirmed' and exists (select 1 from public.session_fee_lines x
                 where x.statement_id = p_statement.id and x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher))
  )
  select p.id, p.teacher, p.under, p.service_id, p.day, p.starts_at, p.length_minutes,
         case when p.state = 'cancelled' then 'called_off' else 'held' end,
         b.booked, b.attended, b.no_shows, b.late_cancelled,
         r.id, r.basis, r.amount_minor,
         -- a session that did not take place earns nothing; an hour's rate is rounded once, on the line, half a unit up
         case when p.state = 'cancelled' then 0
              when r.basis = 'hour' then round(r.amount_minor::numeric * p.length_minutes / 60)::bigint
              else r.amount_minor end,
         case when p.state = 'cancelled' then null
              when p.owed_to is null then 'no_engagement'
              when p.state <> 'completed' then 'not_closed'
              when r.id is null then 'no_rule' end,
         p.revision
    from paid p
    cross join lateral (
      select count(*) filter (where k.state in ('booked', 'held', 'attended', 'no_show'))::int as booked,
             count(*) filter (where k.state = 'attended')::int as attended,
             count(*) filter (where k.state = 'no_show')::int as no_shows,
             count(*) filter (where k.state = 'cancelled' and k.cancelled_late)::int as late_cancelled
        from public.session_bookings k where k.workspace_id = p.workspace_id and k.session_id = p.id) b
    -- the rule for the service goes before the one for every service
    left join lateral (
      select f.* from public.session_fee_rules f
       where f.workspace_id = p.workspace_id and f.engagement_id = p.under and p.state <> 'cancelled'
         and (f.service_id is null or f.service_id = p.service_id) and f.currency = p_statement.currency
         and daterange(f.valid_from, f.valid_until, '[)') @> p.day
       order by f.service_id nulls last limit 1) r on true
   where (p.owed_to = p_statement.supplier_id and p.engagement_kind in ('contractor', 'supplied'))
      -- given under no engagement by somebody this supplier sends: listed until a person says under which
      or (p.state <> 'cancelled' and coalesce(p.engagement_kind, 'unstated') = 'unstated' and exists (
            select 1 from public.session_practitioner_engagements o
              join public.session_practitioner_engagement_suppliers os on os.engagement_id = o.id
             where o.workspace_id = p.workspace_id and o.practitioner_id = p.teacher and os.supplier_id = p_statement.supplier_id));
$function$;
revoke execute on function public.session_fee_sessions(public.session_fee_statements) from public, anon, authenticated;

-- Brings the session lines of the proposed statement [p_id] to what the sessions and the rules say now, and answers whether
-- that changed anything. A statement that changed is a new revision: whoever confirms has read the lines they confirm.
create function public.session_fee_refresh(p_id uuid)
returns boolean language plpgsql volatile security definer set search_path = public as $function$
declare
  t public.session_fee_statements;
  v_lines jsonb;
  v_gone int;
  v_written int;
begin
  select * into t from public.session_fee_statements x where x.id = p_id;
  select coalesce(jsonb_agg(to_jsonb(f)), '[]'::jsonb) into v_lines from public.session_fee_sessions(t) f where f.settle is null;
  -- a session given under another contract since it was proposed leaves the proposal it was on
  with moved as (
    delete from public.session_fee_lines l
     using jsonb_populate_recordset(null::public.session_fee_lines, v_lines) n
     where l.kind = 'session' and l.session_id = n.session_id and l.practitioner_id = n.practitioner_id and l.statement_id <> t.id
    returning l.statement_id)
  update public.session_fee_statements x set revision = x.revision + 1 where x.id in (select m.statement_id from moved m);
  delete from public.session_fee_lines l
   where l.statement_id = t.id and l.kind = 'session'
     and not exists (select 1 from jsonb_populate_recordset(null::public.session_fee_lines, v_lines) n
                      where n.session_id = l.session_id and n.practitioner_id = l.practitioner_id);
  get diagnostics v_gone = row_count;
  insert into public.session_fee_lines as l (workspace_id, statement_id, kind, session_id, practitioner_id, engagement_id, service_id,
    day, starts_at, minutes, outcome, booked, attended, no_shows, late_cancelled, rule_id, basis, rate_minor, fee_minor)
  select t.workspace_id, t.id, 'session', n.session_id, n.practitioner_id, n.engagement_id, n.service_id, n.day, n.starts_at,
         n.minutes, n.outcome, n.booked, n.attended, n.no_shows, n.late_cancelled, n.rule_id, n.basis, n.rate_minor, n.fee_minor
    from jsonb_populate_recordset(null::public.session_fee_lines, v_lines) n
  on conflict (session_id, practitioner_id) where kind = 'session' do update
     set engagement_id = excluded.engagement_id, service_id = excluded.service_id, day = excluded.day, starts_at = excluded.starts_at,
         minutes = excluded.minutes, outcome = excluded.outcome, booked = excluded.booked, attended = excluded.attended,
         no_shows = excluded.no_shows, late_cancelled = excluded.late_cancelled, rule_id = excluded.rule_id,
         basis = excluded.basis, rate_minor = excluded.rate_minor, fee_minor = excluded.fee_minor
   where (l.engagement_id, l.service_id, l.day, l.starts_at, l.minutes, l.outcome, l.booked, l.attended, l.no_shows,
          l.late_cancelled, l.rule_id, l.basis, l.rate_minor, l.fee_minor)
         is distinct from (excluded.engagement_id, excluded.service_id, excluded.day, excluded.starts_at, excluded.minutes,
          excluded.outcome, excluded.booked, excluded.attended, excluded.no_shows, excluded.late_cancelled, excluded.rule_id,
          excluded.basis, excluded.rate_minor, excluded.fee_minor);
  get diagnostics v_written = row_count;
  if v_gone + v_written = 0 then
    return false;
  end if;
  update public.session_fee_statements x set revision = x.revision + 1 where x.id = t.id;
  return true;
end;
$function$;
revoke execute on function public.session_fee_refresh(uuid) from public, anon, authenticated;

create function public.session_fee_total(p_statement_id uuid)
returns bigint language sql stable security definer set search_path = public as $function$
  select coalesce(sum(l.fee_minor), 0)::bigint from public.session_fee_lines l where l.statement_id = p_statement_id;
$function$;
revoke execute on function public.session_fee_total(uuid) from public, anon, authenticated;

-- A bill as a statement shows it; null when there is none.
create function public.session_fee_bill(p_purchase_id uuid)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('purchase_id', d.id, 'state', d.state, 'revision', d.revision, 'reference', d.original_reference,
                            'date', d.original_date, 'currency', d.currency,
                            'gross_minor', (select coalesce(sum(l.gross_cents), 0) from public.purchase_lines l where l.purchase_id = d.id))
    from public.purchase_documents d where d.id = p_purchase_id;
$function$;
revoke execute on function public.session_fee_bill(uuid) from public, anon, authenticated;

create function public.session_fee_line_json(l public.session_fee_lines)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('id', l.id, 'kind', l.kind, 'session_id', l.session_id, 'practitioner_id', l.practitioner_id,
           'practitioner_name', (select p.display_name from public.session_practitioners p where p.id = l.practitioner_id),
           'service_id', l.service_id, 'service_name', (select s.name from public.services s where s.id = l.service_id),
           'day', l.day, 'starts_at', l.starts_at, 'minutes', l.minutes, 'outcome', l.outcome, 'booked', l.booked,
           'attended', l.attended, 'no_shows', l.no_shows, 'late_cancelled', l.late_cancelled, 'basis', l.basis,
           'rate_minor', l.rate_minor, 'fee_minor', l.fee_minor, 'label', l.label, 'corrects_line_id', l.corrects_line_id);
$function$;
revoke execute on function public.session_fee_line_json(public.session_fee_lines) from public, anon, authenticated;

-- A statement as the desk reads it: its lines, the sessions still to settle with the engagements each may take, what it is
-- owed by, and what the invoice differs by.
create function public.session_fee_statement_json(t public.session_fee_statements)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('id', t.id, 'supplier_id', t.supplier_id,
    'supplier_name', (select s.name from public.suppliers s where s.id = t.supplier_id),
    'period_start', t.period_start, 'period_end', t.period_end, 'currency', t.currency, 'state', t.state, 'revision', t.revision,
    'confirmed_at', t.confirmed_at, 'confirmed_by', t.confirmed_by,
    'lines', coalesce((select jsonb_agg(public.session_fee_line_json(l) order by l.kind = 'session' desc, l.starts_at, l.created_datetime, l.id)
                         from public.session_fee_lines l where l.statement_id = t.id), '[]'::jsonb),
    'total_minor', public.session_fee_total(t.id),
    'to_settle', coalesce((
      select jsonb_agg(jsonb_build_object('session_id', f.session_id, 'revision', f.revision, 'practitioner_id', f.practitioner_id,
               'practitioner_name', (select p.display_name from public.session_practitioners p where p.id = f.practitioner_id),
               'service_id', f.service_id, 'service_name', (select s.name from public.services s where s.id = f.service_id),
               'engagement_id', f.engagement_id, 'day', f.day, 'starts_at', f.starts_at, 'minutes', f.minutes, 'reason', f.settle,
               'choices', case when f.settle = 'no_engagement' then coalesce((
                 select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind) order by e.kind, e.id)
                   from public.session_practitioner_engagements e
                  where e.kind <> 'unstated'
                    and e.id = any (public.session_engagements_in_force(t.workspace_id, f.practitioner_id, f.service_id, f.day))),
                 '[]'::jsonb) end) order by f.starts_at, f.session_id)
        from public.session_fee_sessions(t) f where f.settle is not null), '[]'::jsonb),
    'document', public.session_fee_bill(t.document_id) || jsonb_build_object('origin', t.document_origin),
    'invoice', public.session_fee_bill(t.invoice_id),
    'difference_minor', case when t.invoice_id is not null
      then (public.session_fee_bill(t.invoice_id) ->> 'gross_minor')::bigint - public.session_fee_total(t.id) end,
    'accepted_difference_minor', t.accepted_difference_minor);
$function$;
revoke execute on function public.session_fee_statement_json(public.session_fee_statements) from public, anon, authenticated;

-- What every command on a statement answers: "done", or "difference" when nothing was done and a person decides first.
create function public.session_fee_answer(p_statement_id uuid, p_answer text)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('answer', p_answer, 'statement', public.session_fee_statement_json(t))
    from public.session_fee_statements t where t.id = p_statement_id;
$function$;
revoke execute on function public.session_fee_answer(uuid, text) from public, anon, authenticated;

-- Statement [p_statement_id] of the business, held until the command ends; unknown when it is another business's.
create function public.session_fee_statement_hold(p_workspace_id uuid, p_statement_id uuid)
returns public.session_fee_statements language plpgsql volatile security definer set search_path = public as $function$
declare
  t public.session_fee_statements;
begin
  select * into t from public.session_fee_statements x where x.workspace_id = p_workspace_id and x.id = p_statement_id for update;
  if t.id is null then
    perform public.refuse('DKO18', '{"reason": "statement_unknown"}'::jsonb, 'no such statement of this business');
  end if;
  return t;
end;
$function$;
revoke execute on function public.session_fee_statement_hold(uuid, uuid) from public, anon, authenticated;

-- ── the rules ───────────────────────────────────────────────────────────────────────────────────────────────────────

create function public.session_fee_rule_json(r public.session_fee_rules)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('id', r.id, 'engagement_id', r.engagement_id, 'practitioner_id', e.practitioner_id,
           'service_id', r.service_id, 'service_name', (select s.name from public.services s where s.id = r.service_id),
           'basis', r.basis, 'amount_minor', r.amount_minor, 'currency', r.currency, 'valid_from', r.valid_from,
           'valid_until', r.valid_until,
           'used_until', (select max(l.day) from public.session_fee_lines l join public.session_fee_statements t on t.id = l.statement_id
                           where l.rule_id = r.id and t.state = 'confirmed'))
    from public.session_practitioner_engagements e where e.id = r.engagement_id;
$function$;
revoke execute on function public.session_fee_rule_json(public.session_fee_rules) from public, anon, authenticated;

-- Sets what a teacher earns: [p_rule] is {engagement_id, service_id?, basis, amount_minor, valid_from, valid_until?}, with an
-- "id" to change that rule and "remove": true to take it back. A rule a confirmed statement was made with keeps its amount
-- and its start; it is ended, after the last day it paid, and another begins.
create function public.session_fee_rule_save_v1(p_workspace_id uuid, p_request_id uuid, p_rule jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(v_me::text || coalesce(p_rule::text, ''));
  v_done jsonb;
  r public.session_fee_rules;
  o public.session_fee_rules;
  v_used date;
  v_kind text;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_rule', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  if p_rule ->> 'id' is not null then
    select * into o from public.session_fee_rules x where x.workspace_id = p_workspace_id and x.id = (p_rule ->> 'id')::uuid for update;
    if o.id is null then
      perform public.refuse('DKO18', '{"reason": "rule_unknown"}'::jsonb, 'no such rule of this business');
    end if;
    select max(l.day) into v_used from public.session_fee_lines l join public.session_fee_statements t on t.id = l.statement_id
     where l.rule_id = o.id and t.state = 'confirmed';
  end if;
  if (p_rule ->> 'remove')::boolean and o.id is not null then
    if v_used is not null then
      perform public.refuse('DKO18', jsonb_build_object('reason', 'rule_used', 'used_until', v_used), 'a confirmed statement was made with this rule');
    end if;
    -- the lines of a proposal made with it are made again without it
    with gone as (delete from public.session_fee_lines l where l.workspace_id = p_workspace_id and l.rule_id = o.id returning l.statement_id)
    update public.session_fee_statements x set revision = x.revision + 1 where x.id in (select g.statement_id from gone g);
    delete from public.session_fee_rules x where x.id = o.id;
    return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_rule', v_digest,
      jsonb_build_object('id', o.id, 'removed', true));
  end if;
  r.engagement_id := (p_rule ->> 'engagement_id')::uuid;
  r.service_id := nullif(p_rule ->> 'service_id', '')::uuid;
  r.basis := p_rule ->> 'basis';
  -- read as a number only once it looks like one
  r.amount_minor := case when p_rule ->> 'amount_minor' ~ '^[0-9]{1,10}$' then (p_rule ->> 'amount_minor')::bigint end;
  r.valid_from := nullif(p_rule ->> 'valid_from', '')::date;
  r.valid_until := nullif(p_rule ->> 'valid_until', '')::date;
  if coalesce(r.basis, '') not in ('session', 'hour') then
    perform public.refuse('DKO18', '{"reason": "basis"}'::jsonb, 'a fee is per session or per hour');
  end if;
  if coalesce(r.amount_minor, -1) not between 0 and 2147483647 then
    perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'a fee is an amount of zero or more');
  end if;
  if r.valid_from is null or r.valid_until <= r.valid_from then
    perform public.refuse('DKO18', '{"reason": "dates"}'::jsonb, 'a rule starts on a day and ends after it');
  end if;
  select e.kind into v_kind from public.session_practitioner_engagements e
   where e.workspace_id = p_workspace_id and e.id = r.engagement_id;
  if v_kind is null then
    perform public.refuse('DKO18', '{"reason": "engagement_unknown"}'::jsonb, 'no such engagement of this business');
  end if;
  if v_kind not in ('contractor', 'supplied') then
    perform public.refuse('DKO18', '{"reason": "engagement_not_freelance"}'::jsonb, 'only a teacher engaged through a supplier earns a fee');
  end if;
  if r.service_id is not null and not (
       exists (select 1 from public.services s where s.workspace_id = p_workspace_id and s.id = r.service_id and s.offered_as is not null)
       and (not exists (select 1 from public.session_practitioner_engagement_services x where x.engagement_id = r.engagement_id)
            or exists (select 1 from public.session_practitioner_engagement_services x
                        where x.engagement_id = r.engagement_id and x.service_id = r.service_id))) then
    perform public.refuse('DKO18', '{"reason": "service_unknown"}'::jsonb, 'this engagement does not cover the service');
  end if;
  if v_used is not null and ((o.engagement_id, o.service_id, o.basis, o.amount_minor, o.valid_from)
                             is distinct from (r.engagement_id, r.service_id, r.basis, r.amount_minor, r.valid_from)
                             or r.valid_until <= v_used) then
    perform public.refuse('DKO18', jsonb_build_object('reason', 'rule_used', 'used_until', v_used), 'a confirmed statement was made with this rule');
  end if;
  if exists (select 1 from public.session_fee_rules x
              where x.engagement_id = r.engagement_id and x.service_id is not distinct from r.service_id
                and x.id is distinct from o.id
                and daterange(x.valid_from, x.valid_until, '[)') && daterange(r.valid_from, r.valid_until, '[)')) then
    perform public.refuse('DKO18', '{"reason": "rule_overlap"}'::jsonb, 'another rule is in force on these days');
  end if;
  if o.id is null then
    insert into public.session_fee_rules (workspace_id, engagement_id, service_id, basis, amount_minor, currency, valid_from, valid_until)
    values (p_workspace_id, r.engagement_id, r.service_id, r.basis, r.amount_minor,
            (select w.currency_code from public.workspaces w where w.id = p_workspace_id), r.valid_from, r.valid_until)
    returning * into o;
  else
    update public.session_fee_rules x
       set engagement_id = r.engagement_id, service_id = r.service_id, basis = r.basis, amount_minor = r.amount_minor,
           -- a changed amount is said in the business's currency of today; an ended rule keeps the one it paid in
           currency = case when v_used is null then (select w.currency_code from public.workspaces w where w.id = p_workspace_id) else x.currency end,
           valid_from = r.valid_from, valid_until = r.valid_until
     where x.id = o.id returning * into o;
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_rule', v_digest, public.session_fee_rule_json(o));
end;
$function$;
revoke execute on function public.session_fee_rule_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.session_fee_rule_save_v1(uuid, uuid, jsonb) to authenticated;

-- The rules of the business, or of one teacher.
create function public.session_fee_rules_v1(p_workspace_id uuid, p_practitioner_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
begin
  perform public.session_fee_actor(p_workspace_id);
  return coalesce((
    select jsonb_agg(public.session_fee_rule_json(r) order by e.practitioner_id, r.engagement_id, r.service_id nulls first, r.valid_from)
      from public.session_fee_rules r join public.session_practitioner_engagements e on e.id = r.engagement_id
     where r.workspace_id = p_workspace_id and (p_practitioner_id is null or e.practitioner_id = p_practitioner_id)), '[]'::jsonb);
end;
$function$;
revoke execute on function public.session_fee_rules_v1(uuid, uuid) from public, anon;
grant execute on function public.session_fee_rules_v1(uuid, uuid) to authenticated;

-- ── the statement ───────────────────────────────────────────────────────────────────────────────────────────────────

-- Proposes the statement of supplier [p_supplier_id] for the period [p_day] lies in, or brings the one there is up to date.
-- A confirmed one is answered as it is.
create function public.session_fee_statement_propose_v1(p_workspace_id uuid, p_supplier_id uuid, p_day date, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(concat_ws('|', v_me, p_supplier_id, p_day));
  v_done jsonb;
  v_period text := public.setting_value(p_workspace_id, 'sessions.fee_period') #>> '{}';
  v_start date;
  t public.session_fee_statements;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_propose', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  if not exists (select 1 from public.suppliers s where s.workspace_id = p_workspace_id and s.id = p_supplier_id) then
    perform public.refuse('DKO18', '{"reason": "supplier_unknown"}'::jsonb, 'no such supplier of this business');
  end if;
  if not exists (select 1 from public.session_practitioner_engagement_suppliers l
                  where l.workspace_id = p_workspace_id and l.supplier_id = p_supplier_id) then
    perform public.refuse('DKO18', '{"reason": "supplier_without_teacher"}'::jsonb, 'no teacher is engaged through this supplier');
  end if;
  v_start := date_trunc(v_period, p_day::timestamp)::date;
  if v_start is null or v_start > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKO18', '{"reason": "period_future"}'::jsonb, 'a statement is of a period that has begun');
  end if;
  insert into public.session_fee_statements (workspace_id, supplier_id, period_start, period_end, currency)
  values (p_workspace_id, p_supplier_id, v_start, (v_start + ('1 ' || v_period)::interval)::date,
          (select w.currency_code from public.workspaces w where w.id = p_workspace_id))
  on conflict (workspace_id, supplier_id, period_start) do nothing;
  select * into t from public.session_fee_statements x
   where x.workspace_id = p_workspace_id and x.supplier_id = p_supplier_id and x.period_start = v_start for update;
  if t.state = 'proposed' then
    perform public.session_fee_refresh(t.id);
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_propose', v_digest, public.session_fee_answer(t.id, 'done'));
end;
$function$;
revoke execute on function public.session_fee_statement_propose_v1(uuid, uuid, date, uuid) from public, anon;
grant execute on function public.session_fee_statement_propose_v1(uuid, uuid, date, uuid) to authenticated;

-- Writes a line a person decides on a proposed statement. [p_line] is one of
--   {"kind": "adjustment", "label", "amount_minor", "practitioner_id"?}   an amount beside the sessions, under its name;
--   {"kind": "correction", "corrects_line_id", "fee_minor", "label"}      what a session confirmed before should have been
--                                                                         paid: the line is the amount that is missing or too much;
--   {"id", "remove": true}                                                one of those taken back.
create function public.session_fee_statement_line_v1(p_workspace_id uuid, p_statement_id uuid, p_revision int, p_request_id uuid, p_line jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(concat_ws('|', v_me, p_statement_id, p_revision, p_line));
  v_done jsonb;
  t public.session_fee_statements;
  c public.session_fee_lines;
  v_label text := btrim(p_line ->> 'label');
  v_amount bigint;
  v_teacher uuid := nullif(p_line ->> 'practitioner_id', '')::uuid;
  v_teachers uuid[];
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_line', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  t := public.session_fee_statement_hold(p_workspace_id, p_statement_id);
  if t.state <> 'proposed' then
    perform public.refuse('DKO18', '{"reason": "statement_confirmed"}'::jsonb, 'a confirmed statement is not changed');
  end if;
  if t.revision is distinct from p_revision then
    raise exception 'the statement changed since it was read' using errcode = 'DK409', detail = jsonb_build_object('revision', t.revision)::text;
  end if;
  if (p_line ->> 'remove')::boolean then
    delete from public.session_fee_lines l where l.statement_id = t.id and l.id = (p_line ->> 'id')::uuid and l.kind <> 'session';
    if not found then
      perform public.refuse('DKO18', '{"reason": "line_unknown"}'::jsonb, 'no such adjustment or correction on this statement');
    end if;
  else
    if coalesce(char_length(v_label), 0) not between 1 and 120 then
      perform public.refuse('DKO18', '{"reason": "label"}'::jsonb, 'an adjustment and a correction say what they are for');
    end if;
    if p_line ->> 'kind' = 'correction' then
      v_amount := case when p_line ->> 'fee_minor' ~ '^[0-9]{1,9}$' then (p_line ->> 'fee_minor')::bigint end;
      if v_amount is null then
        perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'a session is paid an amount of zero or more');
      end if;
      select l.* into c from public.session_fee_lines l join public.session_fee_statements x on x.id = l.statement_id
       where l.workspace_id = p_workspace_id and l.id = (p_line ->> 'corrects_line_id')::uuid and l.kind = 'session'
         and x.state = 'confirmed' and x.supplier_id = t.supplier_id;
      if c.id is null then
        perform public.refuse('DKO18', '{"reason": "line_unknown"}'::jsonb, 'a correction names a confirmed session of this supplier');
      end if;
      if exists (select 1 from public.session_fee_lines l join public.session_fee_statements x on x.id = l.statement_id
                  where l.corrects_line_id = c.id and x.state = 'proposed' and x.id <> t.id) then
        perform public.refuse('DKO18', '{"reason": "corrected_elsewhere"}'::jsonb, 'another proposed statement corrects this session');
      end if;
      -- what was confirmed for the session so far, its earlier corrections with it
      v_amount := v_amount - c.fee_minor - coalesce((
        select sum(l.fee_minor) from public.session_fee_lines l join public.session_fee_statements x on x.id = l.statement_id
         where l.corrects_line_id = c.id and x.state = 'confirmed'), 0);
      delete from public.session_fee_lines l where l.statement_id = t.id and l.corrects_line_id = c.id;
      if v_amount = 0 then
        perform public.refuse('DKO18', '{"reason": "nothing_to_correct"}'::jsonb, 'the session is already paid that amount');
      end if;
      insert into public.session_fee_lines (workspace_id, statement_id, kind, session_id, practitioner_id, engagement_id, service_id,
        day, starts_at, minutes, fee_minor, label, corrects_line_id)
      values (t.workspace_id, t.id, 'correction', c.session_id, c.practitioner_id, c.engagement_id, c.service_id,
        c.day, c.starts_at, c.minutes, v_amount, v_label, c.id);
    elsif p_line ->> 'kind' = 'adjustment' then
      v_amount := case when p_line ->> 'amount_minor' ~ '^-?[0-9]{1,9}$' then (p_line ->> 'amount_minor')::bigint end;
      if coalesce(v_amount, 0) = 0 then
        perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'an adjustment is an amount other than zero');
      end if;
      select array_agg(distinct e.practitioner_id) into v_teachers
        from public.session_practitioner_engagement_suppliers l join public.session_practitioner_engagements e on e.id = l.engagement_id
       where l.workspace_id = p_workspace_id and l.supplier_id = t.supplier_id;
      if v_teacher is not null and not v_teacher = any (v_teachers) then
        perform public.refuse('DKO18', '{"reason": "teacher_unknown"}'::jsonb, 'this supplier does not send that teacher');
      end if;
      -- with one teacher there is nobody else it can be about; with several, one about nobody is the supplier's alone
      if v_teacher is null and cardinality(v_teachers) = 1 then
        v_teacher := v_teachers[1];
      end if;
      insert into public.session_fee_lines (workspace_id, statement_id, kind, practitioner_id, fee_minor, label)
      values (t.workspace_id, t.id, 'adjustment', v_teacher, v_amount, v_label);
    else
      perform public.refuse('DKO18', '{"reason": "line_kind"}'::jsonb, 'a line written by hand is an adjustment or a correction');
    end if;
  end if;
  update public.session_fee_statements x set revision = x.revision + 1 where x.id = t.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_line', v_digest, public.session_fee_answer(t.id, 'done'));
end;
$function$;
revoke execute on function public.session_fee_statement_line_v1(uuid, uuid, int, uuid, jsonb) from public, anon;
grant execute on function public.session_fee_statement_line_v1(uuid, uuid, int, uuid, jsonb) to authenticated;

-- ── the one obligation ──────────────────────────────────────────────────────────────────────────────────────────────

-- Makes the bill of statement [t] through the commands of the supplier bills and sends it to approval: the second person
-- who approves it makes it owed, as with any bill. It is the business's own record: it has no invoice reference and no
-- invoice date, and its line states no tax, so it brings no input VAT.
create function public.session_fee_document_make(t public.session_fee_statements)
returns uuid language plpgsql volatile security definer set search_path = public as $function$
declare
  v_names text;
  v_bill jsonb;
begin
  if not exists (select 1 from public.suppliers s where s.id = t.supplier_id and s.status = 'active') then
    perform public.refuse('DKO18', '{"reason": "supplier_archived"}'::jsonb, 'this supplier is archived');
  end if;
  select string_agg(distinct p.display_name, ', ' order by p.display_name) into v_names
    from public.session_fee_lines l join public.session_practitioners p on p.id = l.practitioner_id where l.statement_id = t.id;
  v_bill := public.save_purchase_draft_v1(t.workspace_id, gen_random_uuid(), 0, jsonb_build_object(
    'kind', 'bill', 'supplier_id', t.supplier_id, 'currency', t.currency, 'payer_kind', 'unpaid',
    -- booked on the day it is recorded: the period it is about may be closed by then
    'received_on', public.workspace_today(t.workspace_id), 'service_from', t.period_start, 'service_to', t.period_end - 1,
    'lines', jsonb_build_array(jsonb_build_object('description', left(concat_ws(' · ', v_names, to_char(t.period_start, 'YYYY-MM')), 500),
                                                  'gross_cents', public.session_fee_total(t.id), 'recognition_kind', 'operating'))));
  perform public.submit_purchase_v1(t.workspace_id, (v_bill ->> 'purchase_id')::uuid, (v_bill ->> 'revision')::int, gen_random_uuid());
  return (v_bill ->> 'purchase_id')::uuid;
end;
$function$;
revoke execute on function public.session_fee_document_make(public.session_fee_statements) from public, anon, authenticated;

-- Confirms a statement as it was read at [p_revision]: its lines are kept from then on and each teacher reads their own.
-- With "generate" the total becomes one bill; with "await", or once the invoice is linked, no bill is made. Asked again it
-- answers the same bill.
--   * A period that still runs is refused. Sessions still to settle are refused too, unless [p_leave_open]: they then come
--     on the next statement, once somebody says what was missing.
--   * An invoice linked before that differs from the total is answered as a difference and nothing is confirmed, until
--     [p_accept_difference_minor] names that difference.
--   * [p_replace_rejected] makes the bill of a confirmed statement again after the approver rejected the first.
create function public.session_fee_statement_confirm_v1(p_workspace_id uuid, p_statement_id uuid, p_revision int, p_request_id uuid,
  p_leave_open boolean default false, p_accept_difference_minor bigint default null, p_replace_rejected boolean default false)
returns jsonb language plpgsql volatile security definer set search_path = public as $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(concat_ws('|', v_me, p_statement_id, p_revision, p_leave_open, coalesce(p_accept_difference_minor::text, '-'), p_replace_rejected));
  v_done jsonb;
  t public.session_fee_statements;
  d public.purchase_documents;
  v_total bigint;
  v_open int;
  v_difference bigint;
  v_make boolean;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_confirm', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  t := public.session_fee_statement_hold(p_workspace_id, p_statement_id);
  select * into d from public.purchase_documents x where x.id = t.document_id for update;
  v_make := coalesce(public.setting_value(p_workspace_id, 'sessions.fee_on_confirm') #>> '{}', '') = 'generate';
  if t.state = 'confirmed' then
    if p_replace_rejected and v_make and d.state in ('rejected', 'cancelled') then
      update public.session_fee_statements x
         set document_id = public.session_fee_document_make(t), document_origin = 'generated', invoice_id = null,
             accepted_difference_minor = null, revision = x.revision + 1
       where x.id = t.id;
    end if;
    return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_confirm', v_digest, public.session_fee_answer(t.id, 'done'));
  end if;
  if t.revision is distinct from p_revision then
    raise exception 'the statement changed since it was read' using errcode = 'DK409', detail = jsonb_build_object('revision', t.revision)::text;
  end if;
  if t.period_end > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKO18', jsonb_build_object('reason', 'period_running', 'period_end', t.period_end), 'the period is not over');
  end if;
  -- a session closed or a rule set since the lines were read: refused, and the lines stay as they were read
  if public.session_fee_refresh(t.id) then
    raise exception 'the sessions changed since the statement was proposed' using errcode = 'DK409',
          detail = jsonb_build_object('revision', t.revision, 'reason', 'lines_changed')::text;
  end if;
  select count(*)::int into v_open from public.session_fee_sessions(t) f where f.settle is not null;
  if v_open > 0 and not coalesce(p_leave_open, false) then
    perform public.refuse('DKO18', jsonb_build_object('reason', 'to_settle', 'count', v_open), 'sessions of this statement are still to settle');
  end if;
  v_total := public.session_fee_total(t.id);
  if v_total < 0 then
    perform public.refuse('DKO18', jsonb_build_object('reason', 'negative_total', 'total_minor', v_total),
      'a statement does not claim money back: that is a credit note of the supplier, or stays for a later statement');
  end if;
  if d.id is not null then
    if d.state in ('rejected', 'cancelled') or d.supplier_id is distinct from t.supplier_id or d.currency <> t.currency then
      perform public.refuse('DKO18', '{"reason": "invoice_not_live"}'::jsonb, 'the linked invoice is no longer one of this supplier: link another');
    end if;
    v_difference := (public.session_fee_bill(d.id) ->> 'gross_minor')::bigint - v_total;
    if v_difference <> 0 and v_difference is distinct from t.accepted_difference_minor and v_difference is distinct from p_accept_difference_minor then
      -- nothing was done, so the request is not kept: the same one may come again with the decision
      return public.session_fee_answer(t.id, 'difference');
    end if;
  elsif v_make and v_total > 0 then
    d.id := public.session_fee_document_make(t);
    t.document_origin := 'generated';
  end if;
  update public.session_fee_lines l set member_id = p.member_id
    from public.session_practitioners p where l.statement_id = t.id and p.id = l.practitioner_id and p.member_id is not null;
  update public.session_fee_statements x
     set state = 'confirmed', confirmed_at = now(), confirmed_by = v_me, document_id = d.id, document_origin = t.document_origin,
         accepted_difference_minor = nullif(v_difference, 0), revision = x.revision + 1
   where x.id = t.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_confirm', v_digest, public.session_fee_answer(t.id, 'done'));
end;
$function$;
revoke execute on function public.session_fee_statement_confirm_v1(uuid, uuid, int, uuid, boolean, bigint, boolean) from public, anon;
grant execute on function public.session_fee_statement_confirm_v1(uuid, uuid, int, uuid, boolean, bigint, boolean) to authenticated;

-- Makes the captured bill [p_purchase_id], the supplier's own invoice, the document of a statement. However the two came,
-- one of them is owed:
--   * no bill yet, or one rejected or given back whole by a credit note: the invoice is the document;
--   * a generated bill still waiting for approval is withdrawn, and the invoice is the document;
--   * a generated bill already approved stays what is owed, with its payments. An invoice of the same amount that brings no
--     input VAT is filed as its evidence and is withdrawn as a bill of its own. One with input VAT or of another amount
--     cannot be: what was posted would change. The supplier's credit note gives the generated bill back first.
-- An amount that differs from the statement is answered as a difference and nothing is linked, until
-- [p_accept_difference_minor] names that difference.
create function public.session_fee_statement_link_invoice_v1(p_workspace_id uuid, p_statement_id uuid, p_purchase_id uuid, p_request_id uuid,
  p_accept_difference_minor bigint default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(concat_ws('|', v_me, p_statement_id, p_purchase_id, coalesce(p_accept_difference_minor::text, '-')));
  v_done jsonb;
  t public.session_fee_statements;
  i public.purchase_documents;
  d public.purchase_documents;
  o public.purchase_obligations;
  v_gross bigint;
  v_difference bigint;
  v_credited bigint := 0;
  v_paid bigint := 0;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_invoice', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  t := public.session_fee_statement_hold(p_workspace_id, p_statement_id);
  perform 1 from public.purchase_documents x where x.workspace_id = p_workspace_id and x.id in (p_purchase_id, t.document_id) order by x.id for update;
  select * into i from public.purchase_documents x where x.workspace_id = p_workspace_id and x.id = p_purchase_id;
  if i.id is null or i.kind <> 'bill' or (i.id = t.document_id and t.document_origin = 'generated') then
    perform public.refuse('DKO18', '{"reason": "invoice_unknown"}'::jsonb, 'no such supplier invoice of this business');
  end if;
  if t.invoice_id = i.id then
    return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_invoice', v_digest, public.session_fee_answer(t.id, 'done'));
  end if;
  if i.supplier_id is distinct from t.supplier_id then
    perform public.refuse('DKO18', '{"reason": "invoice_other_supplier"}'::jsonb, 'the invoice is of another supplier');
  end if;
  if i.state in ('rejected', 'cancelled') then
    perform public.refuse('DKO18', '{"reason": "invoice_not_live"}'::jsonb, 'this invoice was rejected or withdrawn');
  end if;
  if exists (select 1 from public.session_fee_statements x where i.id in (x.document_id, x.invoice_id)) then
    perform public.refuse('DKO18', '{"reason": "invoice_linked"}'::jsonb, 'this invoice belongs to another statement');
  end if;
  if i.currency <> t.currency then
    perform public.refuse('DKO18', '{"reason": "invoice_currency"}'::jsonb, 'the invoice is in another currency than the statement');
  end if;
  if i.payer_kind <> 'unpaid' then
    perform public.refuse('DKO18', '{"reason": "invoice_paid"}'::jsonb, 'this bill was recorded as paid by somebody: it is not owed to the supplier');
  end if;
  v_gross := (public.session_fee_bill(i.id) ->> 'gross_minor')::bigint;
  if v_gross <= 0 then
    perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'the invoice has no amount yet');
  end if;
  select * into d from public.purchase_documents x where x.id = t.document_id;
  if d.state = 'approved' then
    if t.document_origin = 'invoice' then
      perform public.refuse('DKO18', '{"reason": "document_approved"}'::jsonb, 'an approved invoice already is the bill of this statement');
    end if;
    select * into o from public.purchase_obligations x where x.purchase_id = d.id and x.creditor_kind = 'supplier' for update;
    select coalesce(sum(a.amount_cents) filter (where a.kind = 'credit'), 0), coalesce(sum(a.amount_cents) filter (where a.kind <> 'credit'), 0)
      into v_credited, v_paid from public.purchase_settlement_allocations a where a.obligation_id = o.id;
  end if;
  if o.id is not null and (v_credited < o.amount_cents or v_paid <> 0) then
    -- the generated bill stays the one that is owed
    if i.state = 'approved' then
      perform public.refuse('DKO18', '{"reason": "two_payables"}'::jsonb,
        'both bills are approved: a credit note of the supplier gives one of them back first');
    end if;
    if exists (select 1 from public.purchase_lines l where l.purchase_id = i.id and l.tax_cents > 0 and coalesce(l.recoverable_tax_cents, 1) > 0) then
      perform public.refuse('DKO18', '{"reason": "approved_without_tax"}'::jsonb,
        'the approved bill states no input tax: a credit note of the supplier gives it back first, then the invoice takes its place');
    end if;
    if v_gross <> o.amount_cents - v_credited then
      perform public.refuse('DKO18', jsonb_build_object('reason', 'approved_other_amount', 'owed_minor', o.amount_cents - v_credited, 'invoice_minor', v_gross),
        'the approved bill keeps its amount: a credit note of the supplier takes back what is too much, a further bill adds what is missing');
    end if;
    update public.purchase_documents x set state = 'cancelled' where x.id = i.id;
    insert into public.purchase_sources (workspace_id, purchase_id, source_kind, source_id, role, original_reference, linked_by)
    values (p_workspace_id, d.id, 'manual', i.id, 'evidence', i.original_reference, v_me);
    update public.session_fee_statements x
       set invoice_id = i.id, accepted_difference_minor = nullif(v_gross - public.session_fee_total(t.id), 0), revision = x.revision + 1
     where x.id = t.id;
  else
    v_difference := v_gross - public.session_fee_total(t.id);
    if v_difference <> 0 and v_difference is distinct from p_accept_difference_minor then
      return public.session_fee_answer(t.id, 'difference')
             || jsonb_build_object('invoice', public.session_fee_bill(i.id), 'difference_minor', v_difference);
    end if;
    if t.document_origin = 'generated' and d.state in ('draft', 'pending') then
      update public.purchase_documents x set state = 'cancelled' where x.id = d.id;
    end if;
    update public.session_fee_statements x
       set document_id = i.id, document_origin = 'invoice', invoice_id = i.id, accepted_difference_minor = nullif(v_difference, 0),
           revision = x.revision + 1
     where x.id = t.id;
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_invoice', v_digest, public.session_fee_answer(t.id, 'done'));
end;
$function$;
revoke execute on function public.session_fee_statement_link_invoice_v1(uuid, uuid, uuid, uuid, bigint) from public, anon;
grant execute on function public.session_fee_statement_link_invoice_v1(uuid, uuid, uuid, uuid, bigint) to authenticated;

-- ── who reads ───────────────────────────────────────────────────────────────────────────────────────────────────────

-- The statements of the period [p_day] lies in, or of one supplier, and the suppliers a statement can be proposed for.
create function public.session_fee_statements_v1(p_workspace_id uuid, p_day date default null, p_supplier_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
begin
  perform public.session_fee_actor(p_workspace_id);
  if p_day is null and p_supplier_id is null then
    perform public.refuse('DKO18', '{"reason": "period_missing"}'::jsonb, 'the statements are read by period or by supplier');
  end if;
  return jsonb_build_object(
    'statements', coalesce((
      select jsonb_agg(public.session_fee_statement_json(t) order by t.period_start desc, s.name, t.id)
        from public.session_fee_statements t join public.suppliers s on s.id = t.supplier_id
       where t.workspace_id = p_workspace_id and (p_day is null or (t.period_start <= p_day and p_day < t.period_end))
         and (p_supplier_id is null or t.supplier_id = p_supplier_id)), '[]'::jsonb),
    'suppliers', coalesce((
      select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'status', s.status, 'teachers', (
               select jsonb_agg(distinct p.display_name) from public.session_practitioner_engagement_suppliers l
                 join public.session_practitioner_engagements e on e.id = l.engagement_id
                 join public.session_practitioners p on p.id = e.practitioner_id where l.supplier_id = s.id)) order by s.name, s.id)
        from public.suppliers s
       where s.workspace_id = p_workspace_id
         and exists (select 1 from public.session_practitioner_engagement_suppliers l where l.supplier_id = s.id)), '[]'::jsonb));
end;
$function$;
revoke execute on function public.session_fee_statements_v1(uuid, date, uuid) from public, anon;
grant execute on function public.session_fee_statements_v1(uuid, date, uuid) to authenticated;

-- What a teacher reads: the confirmed statements their own lines are on, with those lines and their sum. Nothing says how
-- much the statement is in all, who else is on it, what the studio took or how the bill stands.
create function public.session_fee_my_statements_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionFreelanceFees') then
    perform public.refuse('DKN01', null, 'reading fees is not allowed');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', t.id, 'period_start', t.period_start, 'period_end', t.period_end, 'currency', t.currency,
             'confirmed_at', t.confirmed_at, 'total_minor', own.total, 'lines', own.lines) order by t.period_start desc, t.id)
      from public.session_fee_statements t
      join lateral (
        select sum(l.fee_minor)::bigint as total,
               jsonb_agg(public.session_fee_line_json(l) order by l.kind = 'session' desc, l.starts_at, l.created_datetime, l.id) as lines
          from public.session_fee_lines l
          join public.session_practitioners p on p.id = l.practitioner_id
         where l.statement_id = t.id and coalesce(l.member_id, p.member_id) = v_me
        having count(*) > 0) own on true
     where t.workspace_id = p_workspace_id and t.state = 'confirmed'), '[]'::jsonb);
end;
$function$;
revoke execute on function public.session_fee_my_statements_v1(uuid) from public, anon;
grant execute on function public.session_fee_my_statements_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1327);
