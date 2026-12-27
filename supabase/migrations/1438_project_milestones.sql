-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new tables, one column that may be empty, new operations and new keys in answers, each only while the function is on; an app of the last
--  release goes on adding and invoicing work, and the list it reads does not name a milestone)
--
-- The milestones of a project: what is to be delivered, by when, how much of the whole it is, and for which price.
--   * The overview says how much is delivered: the weight of the achieved ones over the weight of all, rounded down, so that 100 means all.
--   * A milestone with an amount is one line to invoice, a Sale entry whose id is made of the milestone's: it exists once, whatever is sent
--     twice. It stands from the day the milestone was achieved or, where the customer accepts it, from the day they did.
--   * Hours under such a price are not billable beside it, unless they are said to be an extra. Materials are.
--   * One door, project_milestone_v1(w, op, data), for who issues the invoices; an assistant is refused. project_work_v1 reads the milestones
--     and puts work under one. Whoever changes a milestone names the revision they read: DK409 (milestone_changed), nothing is merged.
--   * That a customer accepted is a fact the business writes down, with a name and a reference. It asks nobody and tells nobody.
--   * Each change is kept with its values, who and when, and is not rewritten.

create table public.project_milestones (
 id uuid primary key, workspace_id uuid not null, project uuid not null,
 foreign key(workspace_id,project) references public.freelance_projects(workspace_id,id) on delete cascade,
 title text not null check(length(trim(title)) between 1 and 180),
 due date,
 weight integer not null check(weight between 1 and 1000),
 amount numeric(14,4) check(amount>0),
 needs_acceptance boolean not null default false,
 achieved_on date, accepted_on date,
 accepted_by text check(length(trim(accepted_by)) between 1 and 180),
 accepted_reference text check(length(trim(accepted_reference)) between 1 and 180),
 archived_on date,
 revision integer not null default 1,
 unique(workspace_id,project,id), unique(workspace_id,id),
 check(accepted_on>=achieved_on), check(accepted_on is null or achieved_on is not null),
 check(accepted_on is not null or (accepted_by is null and accepted_reference is null))
);
comment on table public.project_milestones is 'What a project is to deliver, with its share of the whole and, where one was agreed, its price.';
comment on column public.project_milestones.weight is 'The share of the whole: the percentage delivered is the weight of the achieved ones over the weight of all.';
comment on column public.project_milestones.amount is 'The agreed price before VAT; with one, the milestone is one line to invoice and the hours under it are not billable.';
comment on column public.project_milestones.accepted_by is 'Who accepted for the customer: a name the business writes down, no account.';
create table public.project_milestone_changes (
 workspace_id uuid not null, milestone uuid not null, revision integer not null,
 foreign key(workspace_id,milestone) references public.project_milestones(workspace_id,id) on delete cascade,
 what text not null, changes jsonb not null default '{}',
 primary key(milestone,revision)
);
comment on table public.project_milestone_changes is 'Every change of a milestone, with who and when in its system columns; it leaves only with the milestone.';
comment on column public.project_milestone_changes.what is 'The operation that made the change.';
comment on column public.project_milestone_changes.changes is 'The values that changed, each from what to what.';
select public.ensure_system_columns('project_milestones');
select public.ensure_system_columns('project_milestone_changes');
select public.ensure_table_guards('public.project_milestones', array['issueInvoices'], null);
select public.ensure_table_guards('public.project_milestone_changes', array['issueInvoices'], null);
-- no client reads or writes them directly: the functions below are the one way in
revoke all on public.project_milestones,public.project_milestone_changes from public,anon,authenticated;

-- audience: all row readers
alter table public.project_entries
 add column milestone uuid,
 add constraint project_entries_milestone foreign key(workspace_id,project,milestone) references public.project_milestones(workspace_id,project,id);
create index project_entries_by_milestone on public.project_entries(milestone) where milestone is not null;
comment on column public.project_entries.milestone is 'The milestone of the same project this work is for.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('project_milestones', null),
('project_milestone_changes', null);
-- END EXPORT TABLE ROWS

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('projectMilestones', 'standaloneInvoicing', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.projectMilestones', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.standaloneInvoicing"],"process":"billingPayments"}')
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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
-- restates 1416
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","meetingRooms","parking","externalRooms","spaceRental"],"ends":["guestParticipation"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary","dataTakeOn"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery","stockRecipes"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers","deliveryCharges","customerItemCodes","interWorkspaceOrders"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule","projectTime","projectMilestones"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- the kept commands learn the new one, whatever else they list by now
do $commands$
declare
 v_def text := (select pg_get_constraintdef(c.oid) from pg_constraint c where c.conrelid='public.command_request'::regclass and c.conname='command_request_command_check');
 v_new text := regexp_replace(v_def, $p$'project_create'(::text)?$p$, $n$'project_create'\1, 'project_milestone'\1$n$);
begin
 if v_new is null or v_new=v_def then raise exception '1438: the list of the kept commands is not found' using errcode='P0001'; end if;
 alter table public.command_request drop constraint command_request_command_check;
 execute 'alter table public.command_request add constraint command_request_command_check '||v_new;
end
$commands$;

-- ── small answers the functions below share ─────────────────────────────────────────────────────────────────
-- Keeps the changes as they were written; they leave with their milestone, which is gone already when its cascade reaches them.
create function public.project_milestone_changes_kept()
returns trigger language plpgsql set search_path = public as $fn$
begin
 if tg_op='DELETE' and not exists(select from public.project_milestones m where m.id=old.milestone) then return old; end if;
 -- raised here and not through refuse(), which whoever writes a table may not call
 raise exception 'what was changed on a milestone is not rewritten' using errcode='DKG11', detail='{"field": "id", "reason": "append_only"}';
end $fn$;
create trigger project_milestone_changes_kept before update or delete on public.project_milestone_changes
 for each row execute function public.project_milestone_changes_kept();

-- Refuses whatever asks for milestones while the function is off.
create function public.project_milestones_on(w uuid)
returns void language plpgsql stable set search_path = public as $fn$
begin
 if not public.feature_effective(w,'projectMilestones') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'milestones are off'); end if;
end $fn$;

-- How far a milestone is, in the one word every reader uses.
create function public.project_milestone_state(m public.project_milestones)
returns text language sql immutable set search_path = public as $fn$
 select case when m.archived_on is not null then 'archived' when m.achieved_on is null then 'planned' when m.accepted_on is not null then 'accepted'
  when m.needs_acceptance then 'awaiting' else 'achieved' end
$fn$;

-- The id of the one line a milestone is invoiced with. Made of the milestone's own, so that no second one can exist.
create function public.project_milestone_line_id(milestone uuid)
returns uuid language sql immutable set search_path = public as $fn$ select md5('project_milestone_line:'||milestone)::uuid $fn$;

-- Whether work filed under a milestone (or under none) is invoiced by itself: hours a price includes are not, unless they are an extra.
create function public.project_milestone_bills(m public.project_milestones, kind text, extra boolean)
returns boolean language sql immutable set search_path = public as $fn$ select kind<>'Time' or m.amount is null or coalesce(extra,false) $fn$;

-- The milestone new work is to go under: one of this project, and not an archived one.
create function public.project_milestone_named(w uuid, only_project uuid, named uuid)
returns public.project_milestones language plpgsql stable set search_path = public as $fn$
declare
 m public.project_milestones;
begin
 perform public.project_milestones_on(w);
 select * into m from public.project_milestones x where x.workspace_id=w and x.project=only_project and x.id=named;
 if m.id is null then perform public.refuse('DKG11', '{"field": "milestone", "reason": "unknown"}'::jsonb, 'unknown milestone'); end if;
 if m.archived_on is not null then perform public.refuse('DKG11', '{"field": "milestone", "reason": "archived"}'::jsonb, 'the milestone is archived'); end if;
 return m;
end $fn$;

-- Refuses to take the line of a milestone by hand, and says the way: reopening the milestone takes it back.
create function public.project_milestone_line_kept(e public.project_entries)
returns void language plpgsql immutable set search_path = public as $fn$
begin
 if e.id=public.project_milestone_line_id(e.milestone) then
  perform public.refuse('DKG11', jsonb_build_object('field','id','reason','milestone_line','way','reopen','milestone',e.milestone), 'the line belongs to its milestone');
 end if;
end $fn$;

-- ── what is read ────────────────────────────────────────────────────────────────────────────────────────────
-- The milestones of a project, each with how far it and its line are. Asked by project_work_v1, which holds who may read.
create function public.project_milestone_list(w uuid, only_project uuid)
returns jsonb language plpgsql stable set search_path = public as $fn$
begin
 perform public.project_milestones_on(w);
 if not exists(select from public.freelance_projects p where p.workspace_id=w and p.id=only_project) then
  perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project');
 end if;
 return jsonb_build_object('milestones',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',m.id,'title',m.title,'due',m.due,'weight',m.weight,
    'amount',trim_scale(m.amount),'needs_acceptance',m.needs_acceptance,'state',public.project_milestone_state(m),'achieved_on',m.achieved_on,
    'accepted_on',m.accepted_on,'accepted_by',m.accepted_by,'accepted_reference',m.accepted_reference,'archived_on',m.archived_on,'revision',m.revision,
    'line',case when s.state is not null then jsonb_build_object('id',s.entry,'state',s.state,
      'draft',case when s.state in ('in_review','invoiced') then (select e.invoice from public.project_entries e where e.id=s.entry) end) end))
    order by m.due nulls last,m.created_datetime,m.id),'[]')
   from public.project_milestones m left join public.project_entry_state(w,only_project) s on s.entry=public.project_milestone_line_id(m.id)
   where m.workspace_id=w and m.project=only_project));
end $fn$;

-- What the overview says of the milestones: the percentage delivered and what comes next; nothing without one, nor while they are off.
create function public.project_milestone_figures(w uuid, only_project uuid)
returns jsonb language sql stable set search_path = public as $fn$
 select case when public.feature_effective(w,'projectMilestones') then
  -- one that was put aside counts only for what it had delivered
  coalesce((select jsonb_build_object('percent',floor(100*coalesce(sum(m.weight) filter (where m.achieved_on is not null),0)/sum(m.weight)::numeric)::int)
    from public.project_milestones m where m.workspace_id=w and m.project=only_project and (m.archived_on is null or m.achieved_on is not null)
    having count(*)>0),'{}')
  ||coalesce((select jsonb_build_object('next_milestone',jsonb_build_object('id',m.id,'title',m.title,'due',m.due)) from public.project_milestones m
    where m.workspace_id=w and m.project=only_project and m.achieved_on is null and m.archived_on is null
    order by m.due nulls last,m.created_datetime,m.id limit 1),'{}') else '{}' end
$fn$;

-- ── what is written ─────────────────────────────────────────────────────────────────────────────────────────
-- Refuses values no milestone can have. Only what was sent is looked at; that a new one names its title and weight is asked by the door.
create function public.project_milestone_check(w uuid, data jsonb)
returns void language plpgsql stable set search_path = public as $fn$
declare
 digits int := public.currency_minor_digits((select currency_code from public.workspaces where id=w));
 weight numeric := (data->>'weight')::numeric;
 amount numeric := (data->>'amount')::numeric;
 field text;
 wrong jsonb;
begin
 wrong:=case
  when data ? 'title' and coalesce(btrim(data->>'title'),'')='' then '{"field": "title", "reason": "missing"}'
  when length(btrim(data->>'title'))>180 then '{"field": "title", "reason": "too_long"}'
  when data ? 'weight' and weight is null then '{"field": "weight", "reason": "missing"}'
  when weight<=0 or weight='NaN' then '{"field": "weight", "reason": "not_positive"}'
  when weight>1000 then '{"field": "weight", "reason": "too_large"}'
  when weight<>trunc(weight) then '{"field": "weight", "reason": "precision", "digits": 0}'
  when amount<=0 or amount='NaN' then '{"field": "amount", "reason": "not_positive"}'
  when amount>9999999999 then '{"field": "amount", "reason": "too_large"}'
  when scale(trim_scale(amount))>digits then jsonb_build_object('field','amount','reason','precision','digits',digits) end;
 foreach field in array array['accepted_by','accepted_reference'] loop
  if wrong is null and length(btrim(data->>field))>180 then wrong:=jsonb_build_object('field',field,'reason','too_long'); end if;
 end loop;
 if wrong is not null then perform public.refuse('DKG11', wrong, (wrong->>'field')||' '||(wrong->>'reason')); end if;
end $fn$;

-- Brings the one line of a milestone in step with it: there from the day it may be invoiced, else gone. What stands on a draft or an invoice
-- is left alone; whether the line is invoiced stays the choice somebody made on it.
create function public.project_milestone_line(m public.project_milestones, p public.freelance_projects)
returns void language plpgsql set search_path = public as $fn$
declare
 line uuid := public.project_milestone_line_id(m.id);
 sold_on date := case when m.amount is not null and (not m.needs_acceptance or m.accepted_on is not null) then coalesce(m.accepted_on,m.achieved_on) end;
begin
 if exists(select from public.project_entry_state(m.workspace_id,m.project) s where s.entry=line and s.state in ('in_review','invoiced')) then return; end if;
 if sold_on is null then delete from public.project_entries x where x.id=line and x.milestone=m.id; return; end if;
 if sold_on<p.starts or sold_on>p.ends then perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates'); end if;
 insert into public.project_entries(id,workspace_id,project,kind,label,day,minutes,sell,milestone)
  values(line,m.workspace_id,m.project,'Sale',m.title,sold_on,1,m.amount,m.id) -- a sale lasts no time, and the column wants a minute
  on conflict(id) do update set label=excluded.label,day=excluded.day,sell=excluded.sell where project_entries.milestone=excluded.milestone;
 if not found then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
end $fn$;

-- Puts work under a milestone or takes it out again, while nobody invoices it. Asked by project_work_v1, which holds who may.
create function public.project_set_milestone(w uuid, data jsonb, buys boolean)
returns jsonb language plpgsql set search_path = public as $fn$
declare
 p public.freelance_projects;
 e public.project_entries;
 named public.project_milestones;
 stands text;
 bills boolean;
begin
 perform public.project_milestones_on(w);
 if not data ? 'milestone' then perform public.refuse('DKG11', '{"field": "milestone", "reason": "missing"}'::jsonb, 'a milestone, or none, is required'); end if;
 select * into p from public.freelance_projects x where x.workspace_id=w and x.id=(data->>'project')::uuid for update;
 if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
 select * into e from public.project_entries x where x.workspace_id=w and x.project=p.id and x.id=(data->>'id')::uuid for update;
 if e.id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "unknown"}'::jsonb, 'unknown entry'); end if;
 if e.supplier is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if p.closed_on is not null then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
 perform public.project_milestone_line_kept(e);
 if e.milestone is not distinct from (data->>'milestone')::uuid then
  -- where it is already, only a word about the extra changes something: without one, what somebody chose by hand stays
  select * into named from public.project_milestones x where x.id=e.milestone;
  bills:=case when data->>'extra' is null or named.amount is null then e.billable else public.project_milestone_bills(named,e.kind,(data->>'extra')::boolean) end;
  if bills=e.billable then return '{"replayed": true}'; end if;
 else
  -- an hour a price included is billable again when it leaves; one somebody marked by hand elsewhere stays as it is
  bills:=e.billable or (e.kind='Time' and exists(select from public.project_milestones x where x.id=e.milestone and x.amount is not null));
  if data->>'milestone' is not null then named:=public.project_milestone_named(w,p.id,(data->>'milestone')::uuid); end if;
  if e.kind='Time' and named.amount is not null then bills:=public.project_milestone_bills(named,e.kind,(data->>'extra')::boolean); end if;
 end if;
 select s.state into stands from public.project_entry_state(w,p.id) s where s.entry=e.id;
 if stands not in ('ready','not_billable') then
  perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',stands), 'the work is not open to change');
 end if;
 update public.project_entries set milestone=named.id,billable=bills where id=e.id;
 return '{}';
end $fn$;

-- Changes a milestone: saves it, says that it was achieved or accepted, takes that back, puts it aside, brings it back or takes it out.
-- For who issues the invoices, never for an assistant.
create function public.project_milestone_v1(w uuid, op text, data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
declare
 key_id uuid := (data->>'id')::uuid;
 seen int := (data->>'expected_revision')::int;
 content text := md5(data::text);
 -- a new milestone is asked for once under its id; every later change names a revision, so the same content is the same request
 asked uuid := md5('milestone_'||op||':'||key_id||case when op='save' and seen is null then '' else ':'||content end)::uuid;
 p public.freelance_projects;
 m public.project_milestones; -- as it stands
 n public.project_milestones; -- as this change leaves it
 stands text; -- how far its line is, where it has one
 on_day date := coalesce((data->>'day')::date,public.workspace_today(w));
 held int; -- the open hours a price set just now includes
begin
 perform public.command_actor(w,'issueInvoices');
 perform public.project_milestones_on(w);
 if (op in ('save','achieve','accept','reopen','archive','restore','remove')) is not true then
  perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid milestone action');
 end if;
 if key_id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required'); end if;
 -- the project first and its rows after it, as project_work_v1 takes them; so the milestone is read again once nobody else changes it
 select * into p from public.freelance_projects x where x.workspace_id=w and x.id=coalesce((select y.project from public.project_milestones y
  where y.workspace_id=w and y.id=key_id),(data->>'project')::uuid) for update;
 select * into m from public.project_milestones x where x.workspace_id=w and x.id=key_id for update;
 if public.command_request_begin(w,asked,'project_milestone',content) is not null then return '{"replayed": true}'; end if;
 if op='remove' and m.id is null then return public.command_request_end(w,asked,'{"replayed": true}'); end if; -- somebody already took it out
 if p.id is null and op='save' and seen is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
 if (m.id is null and (op<>'save' or seen is not null)) or m.project<>(data->>'project')::uuid then
  perform public.refuse('DKG11', '{"field": "id", "reason": "unknown"}'::jsonb, 'unknown milestone');
 end if;
 if p.closed_on is not null and op not in ('archive','restore') then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
 if m.archived_on is not null and op in ('save','achieve','accept','reopen') then
  perform public.refuse('DKG11', '{"field": "id", "reason": "archived"}'::jsonb, 'the milestone is archived');
 end if;
 -- first what stands already: whoever wanted it finds it done, and the first day stays
 if (case op when 'achieve' then m.achieved_on is not null when 'accept' then m.accepted_on is not null when 'reopen' then m.achieved_on is null
   when 'archive' then m.archived_on is not null when 'restore' then m.archived_on is null else false end) then
  return public.command_request_end(w,asked,'{"replayed": true}');
 end if;
 if m.id is not null and seen is null then
  if op='save' then perform public.refuse('DKG30', null, 'this id already holds another milestone'); end if;
  perform public.refuse('DKG11', '{"field": "expected_revision", "reason": "missing"}'::jsonb, 'a change names the revision it was read in');
 end if;
 if seen<>m.revision then raise exception 'the milestone changed' using errcode='DK409', detail='{"reason": "milestone_changed"}'; end if;
 select s.state into stands from public.project_entry_state(w,p.id) s where s.entry=public.project_milestone_line_id(m.id);

 n:=m;
 if op='save' then
  if m.id is null then
   n.id:=key_id; n.workspace_id:=w; n.project:=p.id; n.needs_acceptance:=false; n.revision:=0;
   data:='{"title": null, "weight": null}'::jsonb||data;
  end if;
  perform public.project_milestone_check(w,data);
  -- a fact that was not sent stays as it is
  if data ? 'title' then n.title:=btrim(data->>'title'); end if;
  if data ? 'weight' then n.weight:=(data->>'weight')::numeric; end if;
  if data ? 'due' then n.due:=(data->>'due')::date; end if;
  if data ? 'amount' then n.amount:=(data->>'amount')::numeric; end if;
  if data->>'needs_acceptance' is not null then n.needs_acceptance:=(data->>'needs_acceptance')::boolean; end if;
  if stands in ('in_review','invoiced') and (n.amount is distinct from m.amount or n.needs_acceptance<>m.needs_acceptance) then
   perform public.refuse('DKG11', jsonb_build_object('field','amount','reason','line_'||stands), 'the price is on an invoice or its draft');
  end if;
  -- asked only of a day that is new: a title may still change after the dates of the project moved
  if n.due is distinct from m.due and (n.due<p.starts or n.due>p.ends) then
   perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
 elsif op in ('achieve','accept') then
  if op='accept' and not m.needs_acceptance then perform public.refuse('DKG11', '{"field": "id", "reason": "no_acceptance_needed"}'::jsonb, 'nobody has to accept it'); end if;
  if op='accept' and m.achieved_on is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_achieved"}'::jsonb, 'it is not achieved yet'); end if;
  if on_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if on_day<m.achieved_on then perform public.refuse('DKG11', '{"field": "day", "reason": "before_achieved"}'::jsonb, 'it was achieved later'); end if;
  if m.amount is not null and (on_day<p.starts or on_day>p.ends) then perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates'); end if;
  if op='achieve' then n.achieved_on:=on_day;
  else
   perform public.project_milestone_check(w,jsonb_build_object('accepted_by',data->'accepted_by','accepted_reference',data->'accepted_reference'));
   n.accepted_on:=on_day; n.accepted_by:=nullif(btrim(data->>'accepted_by'),''); n.accepted_reference:=nullif(btrim(data->>'accepted_reference'),'');
  end if;
 elsif op='reopen' then
  if stands in ('in_review','invoiced') then perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',stands), 'its line is on an invoice or its draft'); end if;
  n.achieved_on:=null; n.accepted_on:=null; n.accepted_by:=null; n.accepted_reference:=null;
 elsif op='archive' then n.archived_on:=public.workspace_today(w);
 elsif op='restore' then n.archived_on:=null;
 else
  if exists(select from public.project_entries x where x.milestone=m.id) or exists(select from public.project_milestone_changes c where c.milestone=m.id and c.what='achieve') then
   perform public.refuse('DKG11', '{"field": "id", "reason": "in_use", "way": "archive"}'::jsonb, 'it was used: archive it');
  end if;
  delete from public.project_milestones where id=m.id;
  return public.command_request_end(w,asked,'{}');
 end if;
 if n is not distinct from m then return public.command_request_end(w,asked,'{"replayed": true}'); end if;

 n.revision:=n.revision+1;
 if m.id is null then
  insert into public.project_milestones(id,workspace_id,project,title,due,weight,amount,needs_acceptance,revision)
   values(n.id,w,n.project,n.title,n.due,n.weight,n.amount,n.needs_acceptance,n.revision) on conflict do nothing;
  if not found then perform public.refuse('DKG30', null, 'this id already holds another milestone'); end if;
 else
  update public.project_milestones set title=n.title,due=n.due,weight=n.weight,amount=n.amount,needs_acceptance=n.needs_acceptance,achieved_on=n.achieved_on,
   accepted_on=n.accepted_on,accepted_by=n.accepted_by,accepted_reference=n.accepted_reference,archived_on=n.archived_on,revision=n.revision where id=m.id;
 end if;
 insert into public.project_milestone_changes(workspace_id,milestone,revision,what,changes)
  select w,n.id,n.revision,op,coalesce(jsonb_object_agg(a.key,jsonb_build_object('from',nullif(b.value,'null'),'to',nullif(a.value,'null'))),'{}')
   from jsonb_each(to_jsonb(n)) a left join jsonb_each(to_jsonb(m)) b on b.key=a.key
   where a.key<>all(public.system_column_names()) and a.key not in ('id','workspace_id','project','revision') and nullif(a.value,'null') is distinct from nullif(b.value,'null');
 if op in ('save','achieve','accept','reopen') then perform public.project_milestone_line(n,p); end if;
 if op='save' and m.id is not null and m.amount is null and n.amount is not null then
  -- the price holds the open hours that stand under it; what is on a draft or an invoice was sold by the hour
  update public.project_entries x set billable=false where x.milestone=m.id and x.kind='Time'
   and x.id in (select s.entry from public.project_entry_state(w,p.id) s where s.state='ready');
  get diagnostics held = row_count;
 end if;
 return public.command_request_end(w,asked,jsonb_build_object('revision',n.revision)||case when held is null then '{}' else jsonb_build_object('not_billable',held) end);
end
$fn$;
revoke execute on function public.project_milestone_v1(uuid,text,jsonb) from public, anon;
grant execute on function public.project_milestone_v1(uuid,text,jsonb) to authenticated;
-- what only the two doors ask is no door of its own
revoke execute on function public.project_milestone_changes_kept() from public, anon, authenticated;
revoke execute on function public.project_milestones_on(uuid) from public, anon, authenticated;
revoke execute on function public.project_milestone_state(public.project_milestones) from public, anon, authenticated;
revoke execute on function public.project_milestone_line_id(uuid) from public, anon, authenticated;
revoke execute on function public.project_milestone_bills(public.project_milestones,text,boolean) from public, anon, authenticated;
revoke execute on function public.project_milestone_named(uuid,uuid,uuid) from public, anon, authenticated;
revoke execute on function public.project_milestone_line_kept(public.project_entries) from public, anon, authenticated;
revoke execute on function public.project_milestone_list(uuid,uuid) from public, anon, authenticated;
revoke execute on function public.project_milestone_figures(uuid,uuid) from public, anon, authenticated;
revoke execute on function public.project_milestone_check(uuid,jsonb) from public, anon, authenticated;
revoke execute on function public.project_milestone_line(public.project_milestones,public.freelance_projects) from public, anon, authenticated;
revoke execute on function public.project_set_milestone(uuid,jsonb,boolean) from public, anon, authenticated;

-- ── the readers and the invoice, each changed at one place ──────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

do $readers$
declare
 c record;
 v_def text;
begin
 for c in select * from (values
  -- the overview says how much is delivered
  ('project_overview', $a$ return jsonb_strip_nulls(answer);$a$, $b$ return jsonb_strip_nulls(answer||public.project_milestone_figures(w,p.id));$b$),
  -- an entry names its milestone, and the days asked for hold those that are due on them
  ('project_book_part', $a$ whole_days boolean := coalesce((data->>'whole_days')::boolean,false);$a$, $b$ whole_days boolean := coalesce((data->>'whole_days')::boolean,false);
 marks boolean := public.feature_effective(w,'projectMilestones');$b$),
  ('project_book_part', $a$   ||case when b.reservation is null then '{}' else public.project_entry_booking($a$, $b$   ||case when marks and b.milestone is not null then jsonb_build_object('milestone',b.milestone) else '{}' end
   ||case when b.reservation is null then '{}' else public.project_entry_booking($b$),
  ('project_book_part', $a$ return jsonb_build_object('entries',answer,'next',next,'total',in_all)$a$, $b$ return jsonb_build_object('entries',answer,'next',next,'total',in_all)
  ||case when marks and op='dated' and whole_days and after is null then jsonb_build_object('milestones',(select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'project',m.project,
     'title',m.title,'due',m.due,'state',public.project_milestone_state(m)) order by m.due,m.created_datetime,m.id),'[]') from public.project_milestones m
    where m.workspace_id=w and m.due between first_date and final_date and m.archived_on is null)) else '{}' end$b$),
  ('project_schedule_v1', $a$      where l.workspace_id=w and l.project=p.id));$a$, $b$      where l.workspace_id=w and l.project=p.id))
   ||case when public.feature_effective(w,'projectMilestones') then jsonb_build_object('milestones',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',m.id,
      'title',m.title,'due',m.due,'state',public.project_milestone_state(m))) order by m.due nulls last,m.created_datetime,m.id),'[]') from public.project_milestones m
      where m.workspace_id=w and m.project=p.id and m.archived_on is null)) else '{}' end;$b$),
  -- a price for work done is a service like the hours it stands for, not something handed over
  ('project_invoice_entries', $a$'sells',case when e.kind='Time' then 'service' end$a$, $b$'sells',case when e.kind='Time' or e.id=public.project_milestone_line_id(e.milestone) then 'service' end$b$),
  ('feature_record_sources', $a$    ('projectSchedule', 'project_tasks', null),$a$, $b$    ('projectMilestones', 'project_milestones', null),
    ('projectSchedule', 'project_tasks', null),$b$)) x(name, old, new) loop
  v_def:=pg_temp.anchor_replace((select pg_get_functiondef(p.oid) from pg_proc p where p.pronamespace='public'::regnamespace and p.proname=c.name),c.old,c.new);
  if v_def is null then raise exception '1438: % is not as expected', c.name using errcode='P0001'; end if;
  execute v_def;
 end loop;
end
$readers$;

-- restates 1420: 22 of 217 lines change
CREATE OR REPLACE FUNCTION public.project_work_v1(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
 p public.freelance_projects; n public.freelance_projects;
 seen int := (data->>'expected_revision')::int;
 buys boolean := public.has_permission(w,'managePurchases'); -- asked once, also for a book of thousands of entries
 e public.project_entries; me public.members;
 mark public.project_milestones; -- the milestone the work is for
 sid uuid := (data->>'supplier')::uuid;
 wid uuid := (data->>'worker')::uuid;
 employed boolean := exists(select from public.members m where m.workspace_id=w and m.id=wid and m.status='active' and not m.is_kiosk);
 key_id uuid := (data->>'id')::uuid;
 zone_name text; last_day date;
 booked jsonb := '{}'; -- the day, the hour and the length a reserved place gives its event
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
  or (op='add' and data->>'kind'='Time' and not data ?| array['sell','worker','supplier','milestone']
   and public.has_permission(w,'recordProjectTime') and public.feature_effective(w,'projectTime')) then
  return public.project_member_time(w,op,data);
 end if;
 me:=public.issuing_member(w);
 if not public.feature_effective(w,'standaloneInvoicing') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'invoicing is off'); end if;
 if op not in ('list','projects','entries','dated','draft','overview','milestones') then perform public.command_actor(w,'issueInvoices','standaloneInvoicing'); end if;
 if op in ('create','update') and data ? 'cost_budget' and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('create','add','convert','remove') and key_id is null then
  perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required');
 end if;
 if op='list' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(case when buys then to_jsonb(a)
      else to_jsonb(a)-'cost_budget' end order by starts desc),'[]') from public.freelance_projects a where workspace_id=w),
   -- an entry whose line was taken out of its draft names no draft: an app that knows no state offers it again too
   'entries',(select coalesce(jsonb_agg((case when buys then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end)-'invoice_line'-'review'-'event'-'reservation'-'milestone'||case when b.reservation is null then '{}' else public.project_entry_booking(w,b.reservation,b.at_time,b.minutes) end||case when s.state is null then '{}'
       when s.state in ('ready','not_billable') then jsonb_build_object('state',s.state,'invoice',null) else jsonb_build_object('state',s.state) end order by day desc,at_time),'[]')
     from public.project_entries b left join public.project_entry_state(w) s on s.entry=b.id where workspace_id=w and (b.supplier is null or buys)
      -- an app that does not ask for them would add these hours up as posted ones
      and (b.review is null or (data->>'states')::boolean)));
 elsif op in ('projects','entries','dated') then
  return public.project_book_part(w,op,data);
 elsif op='overview' then
  return public.project_overview(w,(data->>'project')::uuid);
 elsif op='milestones' then
  return public.project_milestone_list(w,(data->>'project')::uuid);
 elsif op='set_milestone' then
  return public.project_set_milestone(w,data,buys);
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
   perform public.refuse('DKG11', jsonb_build_object('field','project','reason','open_work','ready',o.ready,'in_review',o.in_review,'awaiting',o.awaiting)
     -- a price nobody accepted yet has no line that would keep the project open; said only where there is one
     ||case when o.milestones>0 then jsonb_build_object('milestones',o.milestones) else '{}' end, 'work is still to be invoiced')
    from (select count(*) filter (where s.state='ready') ready,count(*) filter (where s.state='in_review') in_review,
      count(*) filter (where s.state='awaiting') awaiting,(select count(*) from public.project_milestones m where m.workspace_id=w and m.project=p.id
       and m.amount is not null and public.project_milestone_state(m)='awaiting' and public.feature_effective(w,'projectMilestones')) milestones
      from public.project_entry_state(w,p.id) s) o
    where o.ready+o.in_review+o.awaiting+o.milestones>0;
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
  if op='add' and data->>'reservation' is not null then
   booked:=public.project_booking_times(w,data);
   -- the booking stands on the project already: no second event is made of it
   if exists(select from public.project_entries x where x.project=p.id and x.reservation=(booked->>'reservation')::uuid) then return public.command_request_end(w,asked,'{"replayed": true}'); end if;
  elsif e.reservation is not null then booked:=jsonb_build_object('reservation',e.reservation,'day',e.day,'at_time',e.at_time,'minutes',e.minutes,'member',e.worker); end if;
  if data->>'milestone' is not null then mark:=public.project_milestone_named(w,p.id,(data->>'milestone')::uuid);
  -- an event keeps its milestone when it becomes time, also where the app knows none
  elsif op='convert' and not data ? 'milestone' then select * into mark from public.project_milestones m where m.workspace_id=w and m.id=e.milestone; end if;
  data:=data||(booked-'member'); -- what was sent beside a booking counts for nothing
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  -- a worker who left may stay on the time their event becomes
  if wid is not null and wid is distinct from e.worker and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
  if data->>'kind' in ('Time','Event') and sid is null and not data ? 'worker' then wid:=coalesce(e.worker,(booked->>'member')::uuid,case when not me.is_kiosk then me.id end); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,worker,day,at_time,minutes,sell,cost,cost_net,quantity,unit,item,variant,reservation,milestone,billable)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric,(data->>'quantity')::numeric,
    -- the unit the price was said for stays, also when the item gets another one
    coalesce(nullif(btrim(data->>'unit'),''),(select i.inventory_unit from public.services i where i.workspace_id=w and i.id=(data->>'item')::uuid)),
    (data->>'item')::uuid,(data->>'variant')::uuid,(booked->>'reservation')::uuid,mark.id,
    public.project_milestone_bills(mark,data->>'kind',(data->>'extra')::boolean))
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
   update public.project_entries set worker=wid where id=e.id; return '{}';
  end if;
  last_day:=case when op='done' then coalesce((data->>'day')::date,public.workspace_today(w)) end;
  if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if (e.done_on is null)=(last_day is null) then return '{"replayed": true}'; end if; -- the first day stays
  update public.project_entries set done_on=last_day where id=e.id; return '{}';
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
  update public.project_entries set billable=not e.billable where id=e.id; return '{}';
 end if;
 if op='remove' then perform public.project_milestone_line_kept(e); end if;
 if op='remove' and e.bill is null and coalesce(state,'ready') in ('ready','not_billable','returned') then
  delete from public.project_entries where id=e.id; return '{}';
 end if;
 if op='draft' and e.invoice is not null then
  return public.project_draft_answer(w,e.invoice);
 end if;
 if op is distinct from 'bill' or e.kind not in ('Time','Sale','Purchase') then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid project action'); end if;
 return public.project_invoice_entries(w,op,data,p,buys);
end $function$;
revoke execute on function public.project_work_v1(uuid, text, jsonb) from public, anon;
grant execute on function public.project_work_v1(uuid, text, jsonb) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1438);
