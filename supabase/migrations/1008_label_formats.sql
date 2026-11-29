-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- (an item's or a group's label_template that names no format is cleared; its text is kept in label_template_lost
-- and listed in this migration's notices, so nothing an owner typed is dropped)
-- apps: additive
--
-- #4523 (STK-17) -- label formats are governed ids. An item or a group names one of the formats the app prints
-- (`lib/features/stock/domain/label_formats.dart`; `label_format_parity_test` holds the two lists together), never
-- free text:
--   * `label_formats` (key, medium, min_roll_mm): the ids the server accepts, readable by every member.
--   * `label_template` on `services` and `item_groups` takes only one of them: any other is refused
--     (DKL02 label_format) by the trigger `label_format_guard`, whichever save writes it.
--   * the upgrade: a value written before that matches an id (case, spaces and signs aside) keeps that id; any other
--     is cleared, its text kept in `label_template_lost` and named in a notice per item and group. Choosing a format
--     again clears the mark.
--   * `stock_label_items_v1(workspace, items)`: for who may read the stock, where labels are on (stockLabels), what
--     the labels of the items print: name, the gross price of the unit it sells by as the till sells it
--     (item_unit_price), that unit and its factor to the stock unit, the format in force (its own, else its group's)
--     and the text that was lost, and the item's codes (GTIN first).
--   * a no-op `alter function public.system_columns_stamp() cost 100` after the new columns: the stamp rebuilds each row
--     it stamps, and a session that ran it before the columns existed would stamp them away; this recompiles it.
--   * the flag stockLabels (default off, under stockManagement): the feature registry rows below, the builtin
--     association template that writes every flag, and the setup levels that name it.
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('stockLabels', 'stockManagement', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- audience: all row readers (the formats a business may print are the same for every business)
create table public.label_formats (
  key text primary key check (key ~ '^[a-z0-9_]{1,40}$'),
  medium text not null check (medium in ('a4_sheet', 'thermal_roll')),
  min_roll_mm int not null default 0 check (min_roll_mm between 0 and 120),
  sort_order int not null
);
select public.ensure_system_columns('label_formats');
insert into public.label_formats (key, medium, min_roll_mm, sort_order) values
  ('shelf_a4_2x7', 'a4_sheet', 0, 10),
  ('shelf_a4_3x8', 'a4_sheet', 0, 20),
  ('tag_58', 'thermal_roll', 58, 30),
  ('tag_80', 'thermal_roll', 80, 40);
alter table public.label_formats enable row level security;
revoke all on public.label_formats from public, anon, authenticated;
grant select on public.label_formats to authenticated;
create policy label_formats_read on public.label_formats for select to authenticated using (true);
create policy mcp_delegated_deny on public.label_formats as restrictive for all to authenticated
  using (not public.mcp_is_delegated()) with check (not public.mcp_is_delegated());
create policy personal_native_session on public.label_formats as restrictive for all to public
  using ((select public.personal_native_session()))
  with check ((select public.personal_native_session()));

-- audience: all row readers (what an item's label format was before the upgrade, as readable as the format itself)
alter table public.services add column label_template_lost text check (char_length(label_template_lost) <= 60);
-- audience: all row readers (what a group's label format was before the upgrade, as readable as the format itself)
alter table public.item_groups add column label_template_lost text check (char_length(label_template_lost) <= 60);
-- The system columns' stamp rebuilds each row it stamps (jsonb_populate_record(new, ...)); a session that ran it before
-- these columns existed keeps its compiled form and would stamp them away. Touching its catalogue row (its cost stays
-- the default 100) recompiles it, so the upgrade below keeps what it writes in any session.
alter function public.system_columns_stamp() cost 100;

-- ── only a format the server knows; choosing one clears what was lost ──
create or replace function public.label_format_guard()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  if new.label_template is not null then
    if not exists (select 1 from public.label_formats f where f.key = new.label_template) then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'label_format', 'format', left(new.label_template, 60)),
        'no such label format');
    end if;
    new.label_template_lost := null;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.label_format_guard() from public, anon, authenticated;
create trigger label_format_guard before insert or update of label_template on public.services
  for each row execute function public.label_format_guard();
create trigger label_format_guard before insert or update of label_template on public.item_groups
  for each row execute function public.label_format_guard();

-- ── the upgrade: a matching id is kept, any other text is cleared and named ──
do $upgrade$
declare
  r record;
  v_key text;
  v_lost int := 0;
begin
  for r in
    select 'item' as what, s.id, s.workspace_id, s.name, s.label_template from public.services s where s.label_template is not null
    union all
    select 'group', g.id, g.workspace_id, g.name, g.label_template from public.item_groups g where g.label_template is not null
  loop
    select f.key into v_key from public.label_formats f
     where f.key = lower(regexp_replace(btrim(r.label_template), '[^A-Za-z0-9]+', '_', 'g'));
    if v_key is not null then
      if r.what = 'item' then
        update public.services set label_template = v_key where id = r.id and label_template is distinct from v_key;
      else
        update public.item_groups set label_template = v_key where id = r.id and label_template is distinct from v_key;
      end if;
    else
      v_lost := v_lost + 1;
      raise notice '1008: label format to choose again: % % "%" (business %) held "%"', r.what, r.id, r.name, r.workspace_id, r.label_template;
      if r.what = 'item' then
        update public.services set label_template = null, label_template_lost = left(r.label_template, 60) where id = r.id;
      else
        update public.item_groups set label_template = null, label_template_lost = left(r.label_template, 60) where id = r.id;
      end if;
    end if;
  end loop;
  raise notice '1008: % label format(s) to choose again', v_lost;
end
$upgrade$;

-- ── what the labels of some items print ──
create or replace function public.stock_label_items_v1(p_workspace_id uuid, p_item_ids uuid[])
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_out jsonb := '[]'::jsonb;
  s public.services;
  v_eff jsonb;
  v_unit text;
  v_price bigint;
  v_lost text;
begin
  perform public.command_actor(p_workspace_id, 'viewStock', 'stockLabels',
    'only who may read the stock prints its labels', 'labels are not printed in this business');
  if coalesce(cardinality(p_item_ids), 0) > 500 then
    perform public.refuse('DKL02', '{"reason": "too_many"}'::jsonb, 'at most 500 items print in one go');
  end if;
  for s in
    select x.* from public.services x
     where x.workspace_id = p_workspace_id and x.id = any (coalesce(p_item_ids, array[]::uuid[]))
     order by x.name, x.id
  loop
    v_eff := public.item_effective_core(s.id) -> 'parameters';
    v_unit := nullif(v_eff #>> '{default_sale_unit,value}', '');
    begin
      v_price := public.item_unit_price(p_workspace_id, s.id, coalesce(v_unit, s.inventory_unit));
    exception when sqlstate 'DKG02' then
      -- handled: the sale unit has no conversion; the label prints the stock unit's price
      v_unit := null;
      v_price := s.price_cents;
    end;
    v_lost := s.label_template_lost;
    if v_lost is null and s.label_template is null and s.group_id is not null then
      select coalesce(n.label_template_lost, case when n.label_template is null then q.label_template_lost end) into v_lost
        from public.item_groups n left join public.item_groups q on q.id = n.parent_id
       where n.id = s.group_id;
    end if;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'item_id', s.id,
      'name', s.name,
      'price_minor', v_price,
      'inventory_unit', s.inventory_unit,
      'sale_unit', v_unit,
      'sale_factor_num', case when v_unit is not null then (v_eff #>> '{default_sale_factor_num,value}')::bigint end,
      'sale_factor_den', case when v_unit is not null then (v_eff #>> '{default_sale_factor_den,value}')::bigint end,
      'format', v_eff #>> '{label_template,value}',
      'format_lost', v_lost,
      'codes', coalesce((select jsonb_agg(jsonb_build_object('kind', c.kind, 'code', c.code) order by (c.kind <> 'gtin'), c.created_datetime, c.id)
                           from public.item_codes c where c.workspace_id = p_workspace_id and c.item_id = s.id and c.variant_id is null), '[]'::jsonb)));
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.stock_label_items_v1(uuid, uuid[]) from public, anon;
grant execute on function public.stock_label_items_v1(uuid, uuid[]) to authenticated;

-- ── the builtin association template writes the feature flags: it names stockLabels (dart run tool/build_builtin_templates.dart) ──
-- restates 1005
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceFulfilment":false,"services":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- ── the setup levels name stockLabels (dart run tool/build_setup_steps.dart, #2923) ──
-- restates 1005
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1008);
