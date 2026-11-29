-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one table; the till category texts of the groups and items become the codes of its rows; a function the till reads;
--  two triggers; the builtin template and the setup level catalogue restated)
--
-- #4530 (audit STK-08) -- the till categories are a list of the business, not a word typed on each group.
--   * till_categories          a business's categories: a code (stable, unique in the business), the name the till
--                              shows, a sort order the till's chips follow, active or archived. Never deleted: an
--                              archived category stays on the groups and items that hold it and is not offered again.
--   * item_groups.till_category, services.till_category
--                              keep their type and their place among the group parameters; they now hold a category's
--                              code. Whatever door writes one (a group's save, an item's override, a direct write), a
--                              new value is an active category of the business (DKG04); a value stored before stays.
--   * the upgrade              in each business, the texts its groups and items carry, trimmed and compared without
--                              case, become one category each: named with the spelling used most (the first in
--                              alphabetical order on a tie), ordered by name, its code made from the name as a cash
--                              reason's is (0999). Every group and item then holds its category's code. A business that
--                              had any gets the flag tillCategories on, so it keeps adding categories.
--   * till_category_save_v1    who configures the tills adds a category (null [p_code]: its code made from its name) or
--                              changes one's name, order or archive. Answers the category.
--   * till_category_in_force(services)
--                              the category an item shows at the till: its own, else its sub-group's, else its group's.
--                              The till reads it beside the item's columns, as its caller (the groups' own policies).
--   * the flag tillCategories (default off, under till sessions): the Master data card. The till and the group sheet
--                              read the list whatever the flag. The template field registry is 1020, a file of its own.
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('tillCategories', 'counterTillSessions', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

create table public.till_categories (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  code text not null check (code ~ '^[a-z0-9_]{1,40}$'),
  name text not null check (char_length(btrim(name)) between 1 and 40),
  sort_order integer not null default 0,
  archived boolean not null default false,
  unique (workspace_id, code)
);
select public.ensure_system_columns('till_categories');
create index till_categories_workspace on public.till_categories (workspace_id, sort_order);
comment on table public.till_categories is
  '#4530 -- the categories a till groups its keys by: coded records of the business, named and ordered.';
select public.ensure_table_guards('public.till_categories');

-- The code a category gets from its name in [p_workspace_id]: lower case, a run of anything but a letter or a digit one
-- underscore, at most 36 characters, then a number where the business already has that code.
create or replace function public.till_category_code_for(p_workspace_id uuid, p_name text)
returns text language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_base text := left(coalesce(nullif(btrim(regexp_replace(lower(btrim(coalesce(p_name, ''))), '[^a-z0-9]+', '_', 'g'), '_'), ''),
                               'category'), 36);
  v_code text := v_base;
  v_n integer := 1;
begin
  while exists (select 1 from public.till_categories c where c.workspace_id = p_workspace_id and c.code = v_code) loop
    v_n := v_n + 1;
    v_code := v_base || '_' || v_n;
  end loop;
  return v_code;
end;
$fn$;
revoke execute on function public.till_category_code_for(uuid, text) from public, anon, authenticated;

-- Every business, now: one category per text its groups and items carry, then each of them holds the code.
do $migration$
declare
  w record;
  t record;
  v_code text;
  v_position integer;
begin
  for w in
    select distinct x.workspace_id from (
      select g.workspace_id from public.item_groups g where nullif(btrim(g.till_category), '') is not null
      union
      select s.workspace_id from public.services s where nullif(btrim(s.till_category), '') is not null) x
  loop
    v_position := 10;
    for t in
      select k.folded, k.spelling from (
        select lower(btrim(v.till_category)) as folded,
               (array_agg(btrim(v.till_category) order by v.uses desc, btrim(v.till_category)))[1] as spelling
          from (select btrim(a.till_category) as till_category, count(*) as uses from (
                  select g.till_category from public.item_groups g where g.workspace_id = w.workspace_id
                  union all
                  select s.till_category from public.services s where s.workspace_id = w.workspace_id) a
                 where nullif(btrim(a.till_category), '') is not null
                 group by btrim(a.till_category)) v
         group by lower(btrim(v.till_category))) k
       order by lower(k.spelling), k.spelling
    loop
      v_code := public.till_category_code_for(w.workspace_id, t.spelling);
      insert into public.till_categories (workspace_id, code, name, sort_order)
      values (w.workspace_id, v_code, left(t.spelling, 40), v_position);
      v_position := v_position + 10;
      update public.item_groups set till_category = v_code
       where workspace_id = w.workspace_id and lower(btrim(till_category)) = t.folded;
      update public.services set till_category = v_code
       where workspace_id = w.workspace_id and lower(btrim(till_category)) = t.folded;
    end loop;
    update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"tillCategories": true}'::jsonb
     where id = w.workspace_id;
  end loop;
end
$migration$;

-- Who configures the tills writes a category: a new one (null [p_code], its code made from its name), or an existing
-- one's name, sort order and archive. Answers the category.
create or replace function public.till_category_save_v1(
  p_workspace_id uuid, p_code text, p_name text, p_sort_order integer, p_archived boolean
) returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_row public.till_categories;
  v_name text := nullif(btrim(coalesce(p_name, '')), '');
begin
  perform public.command_actor(p_workspace_id, 'configureTill', 'tillCategories',
    'only who configures the tills sets the till categories', 'till categories are off in this business');
  if v_name is null or char_length(v_name) > 40 then
    perform public.refuse('DKL13', '{"reason": "category_name"}'::jsonb, 'a till category has a name of at most 40 characters');
  end if;
  if exists (select 1 from public.till_categories c
              where c.workspace_id = p_workspace_id and not c.archived and lower(c.name) = lower(v_name)
                and c.code is distinct from p_code) then
    perform public.refuse('DKL13', '{"reason": "category_name_taken"}'::jsonb, 'another till category has this name');
  end if;
  if p_code is null then
    insert into public.till_categories (workspace_id, code, name, sort_order, archived)
    values (p_workspace_id, public.till_category_code_for(p_workspace_id, v_name), v_name,
            coalesce(p_sort_order, (select coalesce(max(c.sort_order), 0) + 10 from public.till_categories c
                                     where c.workspace_id = p_workspace_id)),
            coalesce(p_archived, false))
    returning * into v_row;
  else
    update public.till_categories
       set name = v_name, sort_order = coalesce(p_sort_order, sort_order), archived = coalesce(p_archived, archived)
     where workspace_id = p_workspace_id and code = p_code
     returning * into v_row;
    if v_row.id is null then
      perform public.refuse('DKG04', '{"reason": "till_category"}'::jsonb, 'not a till category of this business');
    end if;
  end if;
  return jsonb_build_object('code', v_row.code, 'name', v_row.name, 'sort_order', v_row.sort_order, 'archived', v_row.archived);
end;
$fn$;
revoke execute on function public.till_category_save_v1(uuid, text, text, integer, boolean) from public, anon;
grant execute on function public.till_category_save_v1(uuid, text, text, integer, boolean) to authenticated;

-- A group's or an item's till category, whatever door writes it, is an active category of the business; one stored
-- before stays.
create or replace function public.till_category_known()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  if new.till_category is not null
     and new.till_category is distinct from (case when tg_op = 'UPDATE' then old.till_category end)
     and not exists (select 1 from public.till_categories c
                      where c.workspace_id = new.workspace_id and c.code = new.till_category and not c.archived) then
    perform public.refuse('DKG04', '{"reason": "till_category"}'::jsonb, 'not a till category of this business');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.till_category_known() from public, anon, authenticated;
drop trigger if exists item_groups_till_category_known on public.item_groups;
create trigger item_groups_till_category_known before insert or update of till_category on public.item_groups
  for each row execute function public.till_category_known();
drop trigger if exists services_till_category_known on public.services;
create trigger services_till_category_known before insert or update of till_category on public.services
  for each row execute function public.till_category_known();

-- The category [s] shows at the till: its own, else its sub-group's, else its group's; null when none says. It runs as its
-- caller, so the groups are read through their own policies: a row naming another business's group reads no category.
create or replace function public.till_category_in_force(s public.services)
returns text language sql stable security invoker set search_path = '' as $fn$
  select coalesce(s.till_category, n.till_category, q.till_category)
    from (select 1) one
    left join public.item_groups n on n.id = s.group_id
    left join public.item_groups q on q.id = n.parent_id
$fn$;
revoke execute on function public.till_category_in_force(public.services) from public, anon;
grant execute on function public.till_category_in_force(public.services) to authenticated;

-- ── the builtin association template writes the feature flags: it names every feature of the tree, tillCategories (#4530) among them (dart run tool/build_builtin_templates.dart) ──
-- restates 1013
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceFulfilment":false,"services":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- ── the setup levels name tillCategories (dart run tool/build_setup_steps.dart, #2923) ──
-- restates 1013
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1019);
