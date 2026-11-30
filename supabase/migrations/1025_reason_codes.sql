-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (a check widened; built-in reasons added and given the new uses; one nullable column with its trigger; one command;
--  counter_line_prices patched at asserted anchors of its live definition; the builtin template and the setup levels
--  restated)
--
-- #4537 -- a changed price at the till and a stock count's difference take a coded reason of the business, from the
-- one list of reasons the till's cash already uses (counter_cash_reasons, 0999), beside the words they keep.
--   * two more uses of a reason: price_override (a changed price at the till) and stock_count_difference (a stock
--     count that differs from the stock). counter_cash_reason_active(workspace, code, use) is the one check for both,
--     as it is for a cash entry and a session's count; the save takes the new uses.
--   * the built-in reasons: goodwill and damaged serve a changed price; counting_error serves a stock count too; other
--     serves every use. A business gets the ones it lacks and its built-in counting_error and other gain the new uses;
--     a business's own reasons keep theirs.
--   * a till line whose price changed may name `price_reason_code`, an active price_override reason (DKL13
--     reason_unknown); the words stay required, and a code alone gives the reason's name as the words. The line keeps
--     both. A code on a line whose price did not change is not kept.
--   * stock_counts.reason_code: an active stock_count_difference reason, whatever door writes it (DKL13
--     reason_unknown), set once while the count is undecided (DKG08). stock_count_record_with_reason_v1 records a count
--     with its words and its code; the code needs stockCountReasons.
--   * the flag stockCountReasons (default off, under the counts): the feature registry rows below, the builtin template
--     and the setup levels restated at the end; the template field registry is 1026, a file of its own.
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('stockCountReasons', 'stockCounts', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- ── the uses of a reason ─────────────────────────────────────────────────
alter table public.counter_cash_reasons drop constraint counter_cash_reasons_processes_check;
alter table public.counter_cash_reasons add constraint counter_cash_reasons_processes_check
  check (cardinality(processes) between 1 and 5
         and processes <@ array['paid_in', 'paid_out', 'count_difference', 'price_override', 'stock_count_difference']);

-- restates 0999: the built-in reasons, as a business starts with them
create or replace function public.counter_cash_reasons_builtin()
returns table (code text, processes text[], sort_order integer) language sql immutable set search_path = '' as $fn$
  values ('change', array['paid_in', 'paid_out'], 10),
         ('expense', array['paid_out'], 20),
         ('counting_error', array['count_difference', 'stock_count_difference'], 30),
         ('other', array['paid_in', 'paid_out', 'count_difference', 'price_override', 'stock_count_difference'], 40),
         ('goodwill', array['price_override'], 50),
         ('damaged', array['price_override'], 60)
$fn$;
revoke execute on function public.counter_cash_reasons_builtin() from public, anon, authenticated;

-- every business: the built-in reasons it lacks, and its built-in ones gain the uses they serve now
do $migration$
declare
  w record;
begin
  for w in select id from public.workspaces loop
    perform public.counter_cash_reasons_seed(w.id, null);
  end loop;
  update public.counter_cash_reasons r
     set processes = (select array_agg(distinct p order by p) from unnest(r.processes || b.processes) p)
    from public.counter_cash_reasons_builtin() b
   where r.builtin and r.code = b.code and not (b.processes <@ r.processes)
     and r.code in ('counting_error', 'other');
end
$migration$;

create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1025: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

do $patch$
declare
  v_def text;
begin
  -- the save takes the new uses
  select pg_get_functiondef('public.counter_cash_reason_save_v1(uuid,text,text,text[],integer,boolean)'::regprocedure) into v_def;
  if position('price_override' in v_def) = 0 then
    v_def := pg_temp.anchor_once(v_def, E'not (p_processes <@ array[''paid_in'', ''paid_out'', ''count_difference''])',
      E'not (p_processes <@ array[''paid_in'', ''paid_out'', ''count_difference'', ''price_override'', ''stock_count_difference''])', 'the uses');
    execute v_def;
  end if;

  -- a changed price may name its coded reason
  select pg_get_functiondef('public.counter_line_prices(uuid,text,jsonb)'::regprocedure) into v_def;
  if position('price_reason_code' in v_def) = 0 then
    v_def := pg_temp.anchor_once(v_def, E'  v_reason text;\n', E'  v_reason text;\n  v_reason_code text;\n', 'the declarations');
    v_def := pg_temp.anchor_once(v_def, E'    v_item := null;\n',
      E'    v_item := null;\n    -- #4537: the coded reason sent is kept only where the price changed, below\n'
      || E'    v_reason_code := nullif(btrim(coalesce(e ->> ''price_reason_code'', '''')), '''');\n'
      || E'    e := e - ''price_reason_code'';\n', 'the line');
    v_def := pg_temp.anchor_once(v_def, E'          v_reason := btrim(coalesce(e ->> ''price_reason'', ''''));\n',
      E'          v_reason := btrim(coalesce(e ->> ''price_reason'', ''''));\n'
      || E'          -- #4537: a coded reason of the business, active for a changed price; its name stands for words not typed\n'
      || E'          if v_reason_code is not null then\n'
      || E'            if not public.counter_cash_reason_active(p_workspace_id, v_reason_code, ''price_override'') then\n'
      || E'              perform public.refuse(''DKL13'', ''{"reason": "reason_unknown"}''::jsonb, ''this reason is not on the business''''s list'');\n'
      || E'            end if;\n'
      || E'            if v_reason = '''' then\n'
      || E'              v_reason := coalesce((select r.name from public.counter_cash_reasons r\n'
      || E'                                     where r.workspace_id = p_workspace_id and r.code = v_reason_code), v_reason_code);\n'
      || E'            end if;\n'
      || E'            e := e || jsonb_build_object(''price_reason_code'', v_reason_code);\n'
      || E'          end if;\n', 'the reason');
    execute v_def;
  end if;
end
$patch$;

-- ── a stock count's coded reason ─────────────────────────────────────────
-- audience: all row readers (a count's reason code is as readable as its words)
alter table public.stock_counts add column reason_code text check (reason_code ~ '^[a-z0-9_]{1,40}$');

-- A count's reason code, whatever door writes it, is an active stock_count_difference reason of the business, set once.
create or replace function public.stock_counts_reason_code()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  if new.reason_code is not distinct from (case when tg_op = 'UPDATE' then old.reason_code end) then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.reason_code is not null then
    raise exception 'a count''s reason is set once' using errcode = 'DKG08';
  end if;
  if new.reason_code is not null
     and not public.counter_cash_reason_active(new.workspace_id, new.reason_code, 'stock_count_difference') then
    perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'this reason is not on the business''s list');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.stock_counts_reason_code() from public, anon, authenticated;
drop trigger if exists stock_counts_reason_code on public.stock_counts;
create trigger stock_counts_reason_code before insert or update of reason_code on public.stock_counts
  for each row execute function public.stock_counts_reason_code();

-- A count recorded by whoever manages the stock, with its words and, where count reasons are on, its coded reason.
-- The same request answers again; a code is set on the count once.
create or replace function public.stock_count_record_with_reason_v1(
  p_workspace_id uuid, p_request_id uuid, p_count_id uuid, p_scope jsonb, p_observed text, p_reason text,
  p_reason_code text
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_code text := nullif(btrim(coalesce(p_reason_code, '')), '');
  v_result jsonb;
begin
  if v_code is not null and not public.feature_effective(p_workspace_id, 'stockCountReasons') then
    raise exception 'count reasons are off in this business' using errcode = 'DKG01';
  end if;
  v_result := public.stock_count_record_core(p_workspace_id, p_request_id, p_count_id, p_scope, p_observed, p_reason,
                                             public.stock_ops_actor(p_workspace_id));
  if v_code is not null then
    update public.stock_counts set reason_code = v_code
     where workspace_id = p_workspace_id and count_id = p_count_id and reason_code is distinct from v_code;
  end if;
  return v_result || jsonb_build_object('reason_code', v_code);
end;
$fn$;
revoke execute on function public.stock_count_record_with_reason_v1(uuid, uuid, uuid, jsonb, text, text, text) from public, anon;
grant execute on function public.stock_count_record_with_reason_v1(uuid, uuid, uuid, jsonb, text, text, text) to authenticated;

-- ── the builtin association template writes the feature flags: it names every feature of the tree, stockCountReasons (#4537) among them (dart run tool/build_builtin_templates.dart) ──
-- restates 1019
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- ── the setup levels name stockCountReasons (dart run tool/build_setup_steps.dart, #2923) ──
-- restates 1019
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1025);
