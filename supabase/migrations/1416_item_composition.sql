-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two tables and two functions the app calls, there only while the feature is on. No signature changes: an app of the last
--  release reads and writes as before.)
--
-- What an item is made of: a dish, a kit, a glass out of a bottle.
--
--   * item_compositions: one row per revision of the composition of an item or of one of its variants;
--     item_composition_parts: the components of that revision. A revision is never edited or deleted. One without components
--     takes the composition away: the item is an ordinary one again.
--   * save_item_composition_v1 writes the next revision; item_compositions_v1 reads those in use and how many can be made.
--   * item_parts_of takes a quantity of an item apart into goods with stock. Only the server calls it.
-- Who may: saving, whoever may edit items (manageServices or manageStock); reading, they and whoever sees the stock
-- (viewStock); "enough for", whoever sees the stock.
-- Refusals: DKN01 not allowed; DKG01 the function is switched off; DKG04 no such item; DKG10 there is a newer revision than the
-- one read; DKG07 the request id was used for something else; DKG11 with the field and the reason (composition_*); for an item
-- with stock of its own also the quantity and its unit, for one nested too deep how many levels there may be.

-- ── the compositions ────────────────────────────────────────────────────────────────────────────────────────────────
create table public.item_compositions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  item_id uuid not null,
  -- null: every variant that has no composition of its own
  variant_id uuid,
  revision integer not null check (revision >= 1),
  valid_from date not null,
  constraint item_compositions_once unique nulls not distinct (item_id, variant_id, revision),
  foreign key (workspace_id, item_id) references public.services (workspace_id, id) on delete cascade,
  foreign key (item_id, variant_id) references public.item_variants (item_id, id) on delete cascade
);
select public.ensure_system_columns('item_compositions');
select public.ensure_table_guards('public.item_compositions', array['viewStock', 'manageStock', 'manageServices']);
create index item_compositions_workspace on public.item_compositions (workspace_id);
comment on table public.item_compositions is
  'One revision of what an item, or one of its variants, is made of. Never edited: a change is the next revision.';
comment on column public.item_compositions.valid_from is 'The business''s day the revision was written; the highest revision counts.';

create table public.item_composition_parts (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  composition_id uuid not null references public.item_compositions (id) on delete cascade,
  position integer not null check (position >= 0),
  component_item_id uuid not null,
  component_variant_id uuid,
  quantity numeric not null check (quantity > 0 and quantity < 1000000000000),
  unit text not null,
  waste_percent numeric not null default 0 check (waste_percent >= 0 and waste_percent < 100),
  constraint item_composition_parts_place unique (composition_id, position),
  constraint item_composition_parts_item unique nulls not distinct (composition_id, component_item_id, component_variant_id),
  -- without a cascade: an item another one is or was made of is deactivated, not deleted
  foreign key (workspace_id, component_item_id) references public.services (workspace_id, id),
  foreign key (component_item_id, component_variant_id) references public.item_variants (item_id, id)
);
select public.ensure_system_columns('item_composition_parts');
select public.ensure_table_guards('public.item_composition_parts', array['viewStock', 'manageStock', 'manageServices']);
create index item_composition_parts_component on public.item_composition_parts (workspace_id, component_item_id);
comment on table public.item_composition_parts is
  'A component of one revision of a composition: what goes into one inventory unit of the composed item.';
comment on column public.item_composition_parts.waste_percent is
  'What is lost on the way, added on top: 1 kg with 10 percent takes 1.1 kg.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('item_compositions', null),
('item_composition_parts', null);
-- END EXPORT TABLE ROWS

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('stockRecipes', 'stockTakeOut', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.stockRecipes', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.stockTakeOut"],"process":"goodsStock"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the setup levels name the function among those of the goods (dart run tool/build_setup_steps.dart)
-- restates 1411
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","meetingRooms","parking","externalRooms","spaceRental"],"ends":["guestParticipation"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary","dataTakeOn"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery","stockRecipes"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers","deliveryCharges","customerItemCodes","interWorkspaceOrders"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule","projectTime"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- A revision and its components are never edited; they go only with their item or their business.
create function public.item_compositions_append_only()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' then
    if not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then return old; end if;
    if tg_table_name = 'item_compositions' then
      if not exists (select 1 from public.services s where s.id = old.item_id) then return old; end if;
    elsif not exists (select 1 from public.item_compositions c where c.id = old.composition_id) then
      return old;
    end if;
  end if;
  raise exception 'a revision of a composition is never edited or deleted: a change is the next revision' using errcode = 'DKG08';
end;
$fn$;
revoke execute on function public.item_compositions_append_only() from public, anon, authenticated;
create trigger item_compositions_append_only before update or delete on public.item_compositions
  for each row execute function public.item_compositions_append_only();
create trigger item_composition_parts_append_only before update or delete on public.item_composition_parts
  for each row execute function public.item_compositions_append_only();

-- ── taking apart ────────────────────────────────────────────────────────────────────────────────────────────────────
-- The revision an item or a variant is made by now: the variant's own, else the item's. No row: an ordinary item.
create function public.item_composition_in_use(p_item_id uuid, p_variant_id uuid)
returns setof public.item_compositions language sql stable security definer set search_path = public as $fn$
  select c.*
    from public.item_compositions c
   where c.item_id = p_item_id and (c.variant_id is null or c.variant_id = p_variant_id)
     and not exists (select 1 from public.item_compositions n
                      where n.item_id = c.item_id and n.variant_id is not distinct from c.variant_id and n.revision > c.revision)
     and exists (select 1 from public.item_composition_parts p where p.composition_id = c.id)
   order by c.variant_id nulls last
   limit 1
$fn$;
revoke execute on function public.item_composition_in_use(uuid, uuid) from public, anon, authenticated;

-- How many levels of components an item may have, all told: a dish of flour has one. The only place that says it.
create function public.item_composition_levels_max()
returns integer language sql immutable set search_path = public as $fn$ select 5 $fn$;
revoke execute on function public.item_composition_levels_max() from public, anon, authenticated;

-- The goods with stock in one inventory unit of an item, waste on top, not rounded. Level by level: an item reached over several
-- ways is added up first and taken apart once, so the work grows with the items and not with the ways to them. An error, never a
-- part of the answer, when there are more levels than a save allows. DKG02 when a unit lost its factor since.
create function public.item_parts_of_one(p_item_id uuid, p_variant_id uuid)
returns table (item_id uuid, variant_id uuid, quantity numeric)
language plpgsql stable security definer set search_path = public as $fn$
declare
  -- the items of the level, each once, with the revision it is made by
  v_level jsonb;
  v_goods jsonb := '[]'::jsonb;
  v_depth integer := 0;
begin
  v_level := jsonb_build_array(jsonb_build_object('i', p_item_id, 'v', p_variant_id, 'q', 1,
    'c', (select c.id from public.item_composition_in_use(p_item_id, p_variant_id) c)));
  loop
    v_goods := v_goods || coalesce((select jsonb_agg(e) from jsonb_array_elements(v_level) e where e ->> 'c' is null), '[]'::jsonb);
    exit when not exists (select 1 from jsonb_array_elements(v_level) e where e ->> 'c' is not null);
    v_depth := v_depth + 1;
    if v_depth > public.item_composition_levels_max() then
      raise exception 'item %: its composition has more than % levels', p_item_id, public.item_composition_levels_max() using errcode = 'XX000';
    end if;
    select jsonb_agg(jsonb_build_object('i', n.i, 'v', n.v, 'q', n.q, 'c', (select c.id from public.item_composition_in_use(n.i, n.v) c)))
      into v_level
      from (select p.component_item_id as i, p.component_variant_id as v,
                   sum(l.q * public.stock_to_inventory(p.component_item_id, p.unit, p.quantity) * (100 + p.waste_percent) / 100) as q
              from jsonb_to_recordset(v_level) as l(q numeric, c uuid)
              join public.item_composition_parts p on p.composition_id = l.c
             group by p.component_item_id, p.component_variant_id) n;
  end loop;
  return query select g.i, g.v, sum(g.q) from jsonb_to_recordset(v_goods) as g(i uuid, v uuid, q numeric) group by g.i, g.v;
end;
$fn$;
revoke execute on function public.item_parts_of_one(uuid, uuid) from public, anon, authenticated;

-- What [p_quantity] inventory units of an item take out of stock: each of the goods once, in its inventory unit, with six
-- decimals. An ordinary item answers itself. With each row the revision the item was taken apart by; null for an ordinary one.
create function public.item_parts_of(p_item_id uuid, p_variant_id uuid, p_quantity numeric)
returns table (item_id uuid, variant_id uuid, quantity numeric, composition_id uuid, composition_revision integer)
language sql stable security definer set search_path = public as $fn$
  select o.item_id, o.variant_id, round(o.quantity * p_quantity, 6), c.id, c.revision
    from public.item_parts_of_one(p_item_id, p_variant_id) o
    left join public.item_composition_in_use(p_item_id, p_variant_id) c on true
   order by o.item_id, o.variant_id nulls first
$fn$;
revoke execute on function public.item_parts_of(uuid, uuid, numeric) from public, anon, authenticated;

-- How many of an item its goods are enough for: the scarcest one decides, over the same places as the stock shown on the item's
-- page. The largest number whose parts, rounded as item_parts_of rounds them, are there: two bottles are six thirds. Null when a
-- unit lost its factor since, so that the page still opens.
create function public.item_enough_for(p_item_id uuid, p_variant_id uuid)
returns bigint language plpgsql stable security definer set search_path = public as $fn$
declare
  v_enough numeric;
begin
  select min(floor(h.held / o.quantity)
             + case when round((floor(h.held / o.quantity) + 1) * o.quantity, 6) <= h.held then 1 else 0 end)
    into v_enough
    from public.item_parts_of_one(p_item_id, p_variant_id) o
   cross join lateral (
     select coalesce(sum(b.quantity), 0) as held
       from public.stock_balances b
       join public.stock_locations l on l.id = b.location_id
       join public.stock_location_kinds k on k.key = l.kind
      where b.item_id = o.item_id and b.variant_id is not distinct from o.variant_id and not k.virtual) h;
  return greatest(v_enough, 0)::bigint;
exception when sqlstate 'DKG02' then
  return null;
end;
$fn$;
revoke execute on function public.item_enough_for(uuid, uuid) from public, anon, authenticated;

-- ── reading and saving ──────────────────────────────────────────────────────────────────────────────────────────────
-- Refuses whoever may not edit items ([p_write]) or see what they are made of, then a function that is switched off.
create function public.item_composition_actor(p_workspace_id uuid, p_write boolean)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  -- one of the permissions is enough: the gate is asked for the one the person has
  perform public.command_actor(
    p_workspace_id,
    case when public.has_permission(p_workspace_id, 'manageServices') then 'manageServices'
         when not p_write and public.has_permission(p_workspace_id, 'viewStock') then 'viewStock'
         else 'manageStock' end,
    null, 'not allowed: what an item is made of');
  perform public.require_feature(p_workspace_id, 'stockRecipes');
end;
$fn$;
revoke execute on function public.item_composition_actor(uuid, boolean) from public, anon, authenticated;

-- Whether the caller may see quantities in stock.
create function public.item_composition_sees_stock(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')
$fn$;
revoke execute on function public.item_composition_sees_stock(uuid) from public, anon, authenticated;

-- The compositions of an item: the last revision of its own and of each variant that ever had one, the item's first. One without
-- parts was taken away. enough_for is left out for whoever may not see the stock, null when it cannot be said.
create function public.item_compositions_v1(p_workspace_id uuid, p_item_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_stock boolean;
begin
  perform public.item_composition_actor(p_workspace_id, false);
  v_stock := public.item_composition_sees_stock(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'variant_id', c.variant_id, 'revision', c.revision, 'valid_from', c.valid_from, 'parts', x.parts)
             || case when v_stock and x.parts <> '[]'::jsonb
                     then jsonb_build_object('enough_for', public.item_enough_for(c.item_id, c.variant_id)) else '{}'::jsonb end
             order by c.variant_id nulls first)
      from public.item_compositions c
     cross join lateral (
       select coalesce(jsonb_agg(jsonb_build_object(
                'item_id', p.component_item_id, 'item_name', s.name, 'variant_id', p.component_variant_id,
                'variant_label', public.stock_variant_label(p.component_variant_id),
                'quantity', p.quantity::text, 'unit', p.unit, 'waste_percent', p.waste_percent::text) order by p.position), '[]'::jsonb) as parts
         from public.item_composition_parts p join public.services s on s.id = p.component_item_id
        where p.composition_id = c.id) x
     where c.workspace_id = p_workspace_id and c.item_id = p_item_id
       and not exists (select 1 from public.item_compositions n
                        where n.item_id = c.item_id and n.variant_id is not distinct from c.variant_id and n.revision > c.revision)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.item_compositions_v1(uuid, uuid) from public, anon;
grant execute on function public.item_compositions_v1(uuid, uuid) to authenticated, service_role;

-- Whether [p_component], or anything it is made of at any depth and in any of its variants, is [p_item_id].
create function public.item_composition_reaches(p_component uuid, p_item_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  with recursive below (item_id) as (
    select p_component
    union
    select p.component_item_id
      from below b
      join public.item_compositions c on c.item_id = b.item_id
       and not exists (select 1 from public.item_compositions n
                        where n.item_id = c.item_id and n.variant_id is not distinct from c.variant_id and n.revision > c.revision)
      join public.item_composition_parts p on p.composition_id = c.id
  )
  select exists (select 1 from below where item_id = p_item_id)
$fn$;
revoke execute on function public.item_composition_reaches(uuid, uuid) from public, anon, authenticated;

-- How many levels there are above an item ([p_up]: what is made of it, and of that) or below it, over the last revision of every
-- variant. Each level holds an item once; it stops one past the largest number.
create function public.item_composition_levels(p_item_id uuid, p_up boolean)
returns integer language plpgsql stable security definer set search_path = public as $fn$
declare
  v_level uuid[] := array[p_item_id];
  v_count integer := 0;
begin
  loop
    select array_agg(distinct case when p_up then c.item_id else p.component_item_id end) into v_level
      from public.item_composition_parts p join public.item_compositions c on c.id = p.composition_id
     where ((p_up and p.component_item_id = any (v_level)) or (not p_up and c.item_id = any (v_level)))
       and not exists (select 1 from public.item_compositions n
                        where n.item_id = c.item_id and n.variant_id is not distinct from c.variant_id and n.revision > c.revision);
    exit when v_level is null or v_count > public.item_composition_levels_max();
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$fn$;
revoke execute on function public.item_composition_levels(uuid, boolean) from public, anon, authenticated;

-- Refuses the component [p_part], number [p_no] of what is saved for [p_item_id], unless it can be one. [p_above]: how many levels
-- there are above that item.
create function public.item_composition_part_check(p_workspace_id uuid, p_item_id uuid, p_above integer, p_no integer, p_part jsonb)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_at text := format('parts[%s].', p_no);
  v_item public.services;
  v_variant uuid;
  v_quantity numeric;
  v_waste numeric;
begin
  if coalesce(jsonb_typeof(p_part), '') <> 'object' then
    perform public.stock_config_refuse(v_at || 'item_id', 'malformed');
  end if;
  select * into v_item from public.services s
   where s.id = public.stock_config_uuid(p_part, 'item_id', v_at || 'item_id') and s.workspace_id = p_workspace_id;
  if v_item.id is null then perform public.stock_config_refuse(v_at || 'item_id', 'item_foreign'); end if;
  if not v_item.stockable then perform public.stock_config_refuse(v_at || 'item_id', 'composition_service'); end if;
  if public.item_composition_reaches(v_item.id, p_item_id) then
    perform public.stock_config_refuse(v_at || 'item_id', 'composition_inside_itself');
  end if;
  if p_above + 1 + public.item_composition_levels(v_item.id, false) > public.item_composition_levels_max() then
    raise exception 'this component would nest the items too deep' using errcode = 'DKG11',
      detail = jsonb_build_object('field', v_at || 'item_id', 'reason', 'composition_depth', 'levels', public.item_composition_levels_max())::text;
  end if;
  v_variant := public.stock_config_uuid(p_part, 'variant_id', v_at || 'variant_id');
  if v_variant is null then
    -- goods with variants never move without one
    if exists (select 1 from public.item_variants v where v.item_id = v_item.id and v.active) then
      perform public.stock_config_refuse(v_at || 'variant_id', 'variant_required');
    end if;
  elsif not exists (select 1 from public.item_variants v where v.id = v_variant and v.item_id = v_item.id) then
    perform public.stock_config_refuse(v_at || 'variant_id', 'variant_unknown');
  end if;
  -- NaN is above every number, so the upper bound refuses it too
  v_quantity := public.stock_config_number(p_part, 'quantity', v_at || 'quantity', null);
  if v_quantity is null or v_quantity <= 0 or v_quantity >= 1000000000000 then
    perform public.stock_config_refuse(v_at || 'quantity', 'composition_quantity');
  end if;
  v_waste := coalesce(public.stock_config_number(p_part, 'waste_percent', v_at || 'waste_percent', 0), 0);
  if v_waste < 0 or v_waste >= 100 then
    perform public.stock_config_refuse(v_at || 'waste_percent', 'composition_waste');
  end if;
  if not exists (select 1 from public.unit_factor(p_workspace_id, v_item.id,
                   coalesce(nullif(btrim(p_part ->> 'unit'), ''), v_item.inventory_unit), v_item.inventory_unit) f where f.num is not null) then
    perform public.stock_config_refuse(v_at || 'unit', 'composition_unit_factor');
  end if;
end;
$fn$;
revoke execute on function public.item_composition_part_check(uuid, uuid, integer, integer, jsonb) from public, anon, authenticated;

-- Writes the next revision of what an item ([p_variant_id] null) or one of its variants is made of. [p_expected_revision] is the
-- one the caller read, 0 when there was none. An empty list takes the composition away.
create function public.save_item_composition_v1(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_expected_revision integer,
                                                p_request_id uuid, p_parts jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_item public.services;
  v_revision integer;
  v_held numeric;
  v_part jsonb;
  v_no integer := 0;
  v_above integer;
  v_key text;
  v_seen text[] := array[]::text[];
  v_id uuid;
  v_today date := public.workspace_today(p_workspace_id);
  v_result jsonb;
begin
  perform public.item_composition_actor(p_workspace_id, true);
  if p_request_id is null or p_item_id is null or p_expected_revision is null or coalesce(jsonb_typeof(p_parts), '') <> 'array' then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  if jsonb_array_length(p_parts) > 200 then perform public.stock_config_refuse('parts', 'malformed'); end if;
  v_digest := md5(jsonb_build_array(p_item_id, p_variant_id, p_expected_revision, p_parts)::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'item_composition_save', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;

  -- one save at a time in a business: two items put into each other at the same moment would both look free of a circle
  perform pg_advisory_xact_lock(hashtextextended('item_compositions|' || p_workspace_id::text, 0));
  select * into v_item from public.services where id = p_item_id and workspace_id = p_workspace_id for update;
  if v_item.id is null then raise exception 'not an item of this business' using errcode = 'DKG04'; end if;
  if not v_item.stockable then perform public.stock_config_refuse('item_id', 'item_not_stocked'); end if;
  if p_variant_id is not null and not exists (select 1 from public.item_variants v where v.id = p_variant_id and v.item_id = p_item_id) then
    perform public.stock_config_refuse('variant_id', 'variant_unknown');
  end if;
  select coalesce(max(c.revision), 0) into v_revision
    from public.item_compositions c where c.item_id = p_item_id and c.variant_id is not distinct from p_variant_id;
  if v_revision <> p_expected_revision then
    raise exception 'the composition of this item changed since it was read' using errcode = 'DKG10';
  end if;

  if jsonb_array_length(p_parts) = 0 then
    if not exists (select 1 from public.item_composition_parts p join public.item_compositions c on c.id = p.composition_id
                    where c.item_id = p_item_id and c.variant_id is not distinct from p_variant_id and c.revision = v_revision) then
      perform public.stock_config_refuse('parts', 'malformed');
    end if;
  else
    v_above := public.item_composition_levels(p_item_id, true);
    for v_part in select value from jsonb_array_elements(p_parts) loop
      perform public.item_composition_part_check(p_workspace_id, p_item_id, v_above, v_no, v_part);
      v_key := (v_part ->> 'item_id')::uuid || '|' || coalesce(nullif(v_part ->> 'variant_id', '')::uuid::text, '');
      if v_key = any (v_seen) then
        perform public.stock_config_refuse(format('parts[%s].item_id', v_no), 'composition_twice');
      end if;
      v_seen := v_seen || v_key;
      v_no := v_no + 1;
    end loop;
    -- a composed item is never stocked: what is there would be sold by nobody
    select sum(b.quantity) into v_held
      from public.stock_balances b
      join public.stock_locations l on l.id = b.location_id
      join public.stock_location_kinds k on k.key = l.kind
     where b.item_id = p_item_id and (p_variant_id is null or b.variant_id = p_variant_id) and not k.virtual and b.quantity <> 0;
    if v_held is not null then
      raise exception 'an item with stock of its own is not made of others' using errcode = 'DKG11',
        detail = jsonb_build_object('field', 'item_id', 'reason', 'composition_has_stock', 'unit', v_item.inventory_unit,
          'quantity', case when public.item_composition_sees_stock(p_workspace_id) then trim_scale(v_held)::text end)::text;
    end if;
  end if;

  insert into public.item_compositions (workspace_id, item_id, variant_id, revision, valid_from)
  values (p_workspace_id, p_item_id, p_variant_id, v_revision + 1, v_today)
  returning id into v_id;
  insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, component_variant_id,
                                             quantity, unit, waste_percent)
  select p_workspace_id, v_id, (e.no - 1)::integer, s.id, nullif(e.part ->> 'variant_id', '')::uuid, (e.part ->> 'quantity')::numeric,
         coalesce(nullif(btrim(e.part ->> 'unit'), ''), s.inventory_unit), coalesce(nullif(e.part ->> 'waste_percent', '')::numeric, 0)
    from jsonb_array_elements(p_parts) with ordinality as e(part, no)
    join public.services s on s.id = (e.part ->> 'item_id')::uuid;
  v_result := jsonb_build_object('item_id', p_item_id, 'variant_id', p_variant_id, 'revision', v_revision + 1,
                                 'valid_from', v_today, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'item_composition_save', v_digest, v_result);
  return v_result;
end;
$fn$;
revoke execute on function public.save_item_composition_v1(uuid, uuid, uuid, integer, uuid, jsonb) from public, anon;
grant execute on function public.save_item_composition_v1(uuid, uuid, uuid, integer, uuid, jsonb) to authenticated, service_role;

-- ── what stays stored when the function is switched off ─────────────────────────────────────────────────────────────
-- Replaces the one place of a function's text that [p_pattern] finds; null when there is none, or more than one.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- The compositions are records of the function: the question before it is switched off says how many stay. Each counts once,
-- however often it was changed, by its first revision.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.feature_record_sources()'::regprocedure),
    $p$\('stockReceiving',\s*'stock_receipt_allocations',\s*null(::text)?\),$p$,
    $n$\&
    ('stockRecipes', 'item_compositions', 'first_revision'),$n$);
  if v_def is null then raise exception 'feature_record_sources: the line of stockReceiving is not there once' using errcode = 'P0001'; end if;
  execute v_def;
  v_def := pg_temp.place_replace(pg_get_functiondef('public.feature_records_v1(uuid, text[])'::regprocedure),
    $p$when 'named_lot' then [^\n]*$p$,
    $n$\&
        when 'first_revision' then $r$r.revision = 1$r$$n$);
  if v_def is null then raise exception 'feature_records_v1: the rows of a named lot are not there once' using errcode = 'P0001'; end if;
  execute v_def;
end $patch$;

select public.set_deskilo_schema_version(1416);
