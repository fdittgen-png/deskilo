-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The schedule of a project: its tasks with the working days each takes, what each waits for, and when it was really done.
--   * Only what a person decided is kept: the days of a task, the day it is wished for, its links, its real days. When a
--     task starts and ends, what is critical and when the project ends is calculated by whoever reads the schedule
--     (schedule_board_core), so no stored day ever contradicts the plan.
--   * A task of no days is a milestone. It stands where what it waits for ends; the day it was promised for is kept beside.
--   * No task waits for itself, not in a round either: DKG11 (links, circle).
--   * One door, project_schedule_v1(w, op, data): 'read', 'put' (a task with the links it was read with and those it is
--     to have) and 'remove'. Who issues the invoices of the business has it, never a delegated assistant (command_actor), while the
--     feature is on.
--   * A task that changed since it was read is DK409 (task_changed): nothing is merged. A new task sent twice is one task.
--   * A link belongs to two tasks and is filed with one of them. So a change takes out only links its person had read, and
--     puts in only those that were not there when they read it: a link somebody else made meanwhile stays, and counts when
--     a circle is looked for; one somebody else took out meanwhile stays out.

create table public.project_tasks (
 id uuid primary key, workspace_id uuid not null, project uuid not null,
 foreign key(workspace_id,project) references public.freelance_projects(workspace_id,id) on delete cascade,
 title text not null check(length(trim(title)) between 1 and 120),
 phase text not null default '' check(length(phase)<=60),
 days integer not null check(days between 0 and 2000),
 not_before date, promised date, done_from date, done_to date,
 revision integer not null default 1,
 unique(workspace_id,project,id),
 check(promised is null or days=0),
 check((done_from is null)=(done_to is null) and done_to>=done_from)
);
create table public.project_task_links (
 workspace_id uuid not null, project uuid not null, from_task uuid not null, to_task uuid not null,
 kind text not null default 'finish_start' check(kind in ('finish_start','start_start','finish_finish','start_finish')),
 lag integer not null default 0 check(lag between -2000 and 2000),
 primary key(from_task,to_task), check(from_task<>to_task),
 foreign key(workspace_id,project,from_task) references public.project_tasks(workspace_id,project,id) on delete cascade,
 foreign key(workspace_id,project,to_task) references public.project_tasks(workspace_id,project,id) on delete cascade
);
create index project_task_links_by_target on public.project_task_links(to_task);
select public.ensure_system_columns('project_tasks');
select public.ensure_system_columns('project_task_links');
select public.ensure_table_guards('public.project_tasks', array['issueInvoices'], null);
select public.ensure_table_guards('public.project_task_links', array['issueInvoices'], null);
-- no client reads or writes them directly: project_schedule_v1 below is the one way in
revoke all on public.project_tasks,public.project_task_links from public,anon,authenticated;

create function public.project_schedule_v1(w uuid, op text, data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
declare
 p public.freelance_projects;
 t public.project_tasks;
 task_id uuid := (data->>'id')::uuid;
 seen integer := (data->>'revision')::int;
begin
 perform public.command_actor(w,'issueInvoices','projectSchedule');
 -- one change of a project's schedule at a time: two links added at once could close a circle that neither closes alone
 if op='read' then
  select * into p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid;
 else
  select * into p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid for update;
 end if;
 if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;

 if op='read' then
  return jsonb_build_object('title',p.title,'starts',p.starts,'ends',p.ends,
   'tasks',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'phase',x.phase,'days',x.days,
      'not_before',x.not_before,'promised',x.promised,'done_from',x.done_from,'done_to',x.done_to,'revision',x.revision)
      order by x.created_datetime,x.id),'[]') from public.project_tasks x where x.workspace_id=w and x.project=p.id),
   'links',(select coalesce(jsonb_agg(jsonb_build_object('from',l.from_task,'to',l.to_task,'kind',l.kind,'lag',l.lag)
      order by l.created_datetime,l.from_task,l.to_task),'[]') from public.project_task_links l
      where l.workspace_id=w and l.project=p.id));
 end if;

 if op='remove' then
  delete from public.project_tasks where workspace_id=w and project=p.id and id=task_id and revision=seen;
  if not found and exists(select from public.project_tasks where workspace_id=w and id=task_id) then
   raise exception 'the task changed' using errcode='DK409', detail='{"reason": "task_changed"}';
  end if;
  return '{}';
 end if;
 if op is distinct from 'put' then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid schedule action'); end if;

 if seen is null then
  insert into public.project_tasks(id,workspace_id,project,title,phase,days,not_before,promised,done_from,done_to)
   values(task_id,w,p.id,btrim(data->>'title'),btrim(coalesce(data->>'phase','')),(data->>'days')::int,(data->>'not_before')::date,
    (data->>'promised')::date,(data->>'done_from')::date,(data->>'done_to')::date)
   on conflict(id) do nothing returning * into t;
  -- the same new task sent again: it stands as it was filed
  if t.id is null then
   select * into t from public.project_tasks where workspace_id=w and project=p.id and id=task_id and revision=1;
   if t.id is not null then return jsonb_build_object('revision',t.revision); end if;
  end if;
 else
  update public.project_tasks set title=btrim(data->>'title'),phase=btrim(coalesce(data->>'phase','')),days=(data->>'days')::int,
    not_before=(data->>'not_before')::date,promised=(data->>'promised')::date,
    done_from=(data->>'done_from')::date,done_to=(data->>'done_to')::date,revision=revision+1
   where workspace_id=w and project=p.id and id=task_id and revision=seen returning * into t;
 end if;
 if t.id is null then
  raise exception 'the task changed' using errcode='DK409', detail='{"reason": "task_changed"}';
 end if;

 -- out goes a link the task was read with and is no longer to have; one nobody had read here yet stays as it is
 delete from public.project_task_links k
  using jsonb_array_elements(coalesce(data->'links_before','[]'::jsonb)) b
  where k.workspace_id=w and k.project=p.id and t.id in (k.from_task,k.to_task)
   and k.from_task=(b->>'from')::uuid and k.to_task=(b->>'to')::uuid
   and not exists(select from jsonb_array_elements(coalesce(data->'links','[]'::jsonb)) l
    where (l->>'from')::uuid=k.from_task and (l->>'to')::uuid=k.to_task);
 -- in goes what is new or other than it was read; what stands as it was read is left to the server, also when somebody
 -- took it out meanwhile. A link to a task that is gone falls away with it
 insert into public.project_task_links(workspace_id,project,from_task,to_task,kind,lag)
  select w,p.id,a.id,b.id,coalesce(l->>'kind','finish_start'),coalesce((l->>'lag')::int,0)
   from jsonb_array_elements(coalesce(data->'links','[]'::jsonb)) l
   join public.project_tasks a on a.workspace_id=w and a.project=p.id and a.id=(l->>'from')::uuid
   join public.project_tasks b on b.workspace_id=w and b.project=p.id and b.id=(l->>'to')::uuid
   where t.id in (a.id,b.id)
    and not exists(select from jsonb_array_elements(coalesce(data->'links_before','[]'::jsonb)) k
     where (k->>'from')::uuid=a.id and (k->>'to')::uuid=b.id
      and coalesce(k->>'kind','finish_start')=coalesce(l->>'kind','finish_start')
      and coalesce((k->>'lag')::int,0)=coalesce((l->>'lag')::int,0))
  on conflict(from_task,to_task) do update set kind=excluded.kind,lag=excluded.lag;
 if exists(
  with recursive after_it(id) as (
   select to_task from public.project_task_links where from_task=t.id
   union select l.to_task from public.project_task_links l join after_it on l.from_task=after_it.id)
  select from after_it where id=t.id)
 then perform public.refuse('DKG11', '{"field": "links", "reason": "circle"}'::jsonb, 'the tasks would wait for each other'); end if;
 return jsonb_build_object('revision',t.revision);
end
$fn$;
revoke execute on function public.project_schedule_v1(uuid,text,jsonb) from public,anon;
grant execute on function public.project_schedule_v1(uuid,text,jsonb) to authenticated;

-- the workspace export carries the tasks and their links
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('project_tasks', null),
('project_task_links', null);
-- END EXPORT TABLE ROWS

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('projectSchedule', 'standaloneInvoicing', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.projectSchedule', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.standaloneInvoicing"],"process":"billingPayments"}')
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectSchedule":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- the level money/invoices lists projectSchedule (dart run tool/build_setup_steps.dart)
-- restates 1356
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords","memberAbsences","employees"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments","oneTimeCustomers","sessionRequests","sessionRoomReservations","sessionRoomHire","projectSchedule"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr","sessionFreelanceFees"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["multiSite","environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1360);
