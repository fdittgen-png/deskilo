-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new table and a new column with a default; the charge trigger, the builtin template and the setup levels restated)
--
-- #4690 step 5 -- renting out a space (Vermietung). An office or a level of the business is rented to a billing
-- customer as a booking of that place for the customer (a billing customer is a member row), so the place guards hold
-- as for any booking (the hierarchy guard, 1105's shared room). The booking carries `rented`; its price is the
-- cheapest total of the place's own rental fees for its time, frozen in reservation_charges and charged to the
-- customer's ledger by the 0513 trigger, which also reverses it when the rental is cancelled.
--   space_rental_fees           a place's rental price per hour, half day or day (configured data, Master data)
--   set_space_rental_fees_v1    manageBilling: the fees of one office or level, replaced whole
--   space_rental_book_v1        manageBilling, once per request: the rental of one place for one customer
-- Refusals: DKK38 the place has no rental price for this length; DKK39 the customer is archived or not a billing
-- customer of the business; DKN01 a caller without manageBilling; DKK40 the feature (or the billing customers) off;
-- DKK41 not one office or level of the business, or an end not after the start;
-- the place's own booking refusals (taken, DKK37 a class then).

-- ── 1. the feature (spaceRental, under the places, off by default) ──
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('spaceRental', 'placeBooking', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- ── 2. a place's rental prices ──
create table public.space_rental_fees (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  office_id uuid references public.offices(id) on delete cascade,
  level_id uuid references public.levels(id) on delete cascade,
  unit text not null check (unit in ('half_day', 'hour', 'day')),
  fee_cents bigint not null check (fee_cents > 0),
  check (num_nonnulls(office_id, level_id) = 1)
);
select public.ensure_system_columns('space_rental_fees');
create unique index space_rental_fees_office_unit on public.space_rental_fees (office_id, unit) where office_id is not null;
create unique index space_rental_fees_level_unit on public.space_rental_fees (level_id, unit) where level_id is not null;
create index space_rental_fees_workspace on public.space_rental_fees (workspace_id);
-- audience: who prices or books rentals, and who reads the finances; written only by its command
select public.ensure_table_guards('public.space_rental_fees', array['manageBilling', 'viewFinances'], null);

-- ── 3. a booking that is a rental ──
-- audience: all row readers (a rental is a booking; who it is for is read as any booking's member)
alter table public.reservations add column if not exists rented boolean not null default false;

-- a billing customer holds no booking -- but the booking of a place rented to it (from the live definition: the rented
-- exception is new; the refusal and its code stay)
-- restates 0821: 3 of 16 lines change
create or replace function public.reject_customer_subject()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_member uuid := (to_jsonb(new) ->> tg_argv[0])::uuid;
begin
  if tg_table_name = 'reservations' and coalesce((to_jsonb(new) ->> 'rented')::boolean, false) then
    return new;
  end if;
  if v_member is not null and exists (
       select 1 from public.members m where m.id = v_member and m.status = 'customer') then
    raise exception 'a billing customer holds no booking, badge, role or community place'
      using errcode = 'DKU01';
  end if;
  return new;
end
$fn$;
revoke execute on function public.reject_customer_subject() from public, anon, authenticated;

-- ── 4. the fees of one place, replaced whole ──
create or replace function public.set_space_rental_fees_v1(
  p_workspace_id uuid, p_office_id uuid, p_level_id uuid, p_fees jsonb
) returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_fee jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing prices a rental' using errcode = 'DKN01';
  end if;
  if num_nonnulls(p_office_id, p_level_id) <> 1 then
    raise exception 'one office or one level' using errcode = 'DKK41';
  end if;
  if not exists (select 1 from public.offices o where o.id = p_office_id and o.workspace_id = p_workspace_id)
     and not exists (select 1 from public.levels l where l.id = p_level_id and l.workspace_id = p_workspace_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41';
  end if;
  delete from public.space_rental_fees f
   where f.workspace_id = p_workspace_id
     and (f.office_id = p_office_id or f.level_id = p_level_id);
  for v_fee in select * from jsonb_array_elements(coalesce(p_fees, '[]'::jsonb)) loop
    insert into public.space_rental_fees (workspace_id, office_id, level_id, unit, fee_cents)
    values (p_workspace_id, p_office_id, p_level_id, v_fee->>'unit', (v_fee->>'fee_cents')::bigint);
  end loop;
end;
$fn$;
revoke execute on function public.set_space_rental_fees_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.set_space_rental_fees_v1(uuid, uuid, uuid, jsonb) to authenticated;

-- ── 5. a rental, once per request ──
-- the command's name joins the ones a request id is kept for (restates 1099's list)
alter table public.command_request drop constraint command_request_command_check,
  add constraint command_request_command_check
    check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense', 'billing_customer_create',
                       'space_rental_book'));

create or replace function public.space_rental_book_v1(
  p_workspace_id uuid, p_request_id uuid, p_customer_id uuid, p_office_id uuid, p_level_id uuid,
  p_starts_at timestamptz, p_ends_at timestamptz
) returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_id uuid;
  v_amount int;
begin
  -- who may, before the request is looked up
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing rents a place out' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'spaceRental')
     or not public.feature_effective(p_workspace_id, 'billingCustomers') then
    raise exception 'renting out spaces is not switched on' using errcode = 'DKK40';
  end if;
  if num_nonnulls(p_office_id, p_level_id) <> 1 or p_ends_at <= p_starts_at then
    raise exception 'one office or one level, and an end after the start' using errcode = 'DKK41';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'space_rental_book',
    md5(jsonb_build_array(p_customer_id, p_office_id, p_level_id, p_starts_at, p_ends_at)::text));
  if v_done is not null then return v_done; end if;
  if not exists (select 1 from public.billing_parties b
                  where b.workspace_id = p_workspace_id and b.member_id = p_customer_id and b.archived_at is null) then
    raise exception 'the customer is archived or not a billing customer here' using errcode = 'DKK39',
      detail = 'space_rental_customer_unknown';
  end if;
  if not exists (select 1 from public.offices o where o.id = p_office_id and o.workspace_id = p_workspace_id)
     and not exists (select 1 from public.levels l where l.id = p_level_id and l.workspace_id = p_workspace_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41';
  end if;
  insert into public.reservations (workspace_id, member_id, office_id, level_id, starts_at, ends_at, status, rented)
  values (p_workspace_id, p_customer_id, p_office_id, p_level_id, p_starts_at, p_ends_at, 'reserved', true)
  returning id into v_id;
  -- the charge trigger priced it from the place's fees; none for this length refuses the rental whole
  select c.amount_cents into v_amount from public.reservation_charges c
   where c.reservation_id = v_id and c.reversed_at is null;
  if v_amount is null then
    raise exception 'the place has no rental price for this length' using errcode = 'DKK38',
      detail = 'space_rental_no_fee';
  end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('reservation_id', v_id, 'amount_cents', v_amount));
end;
$fn$;
revoke execute on function public.space_rental_book_v1(uuid, uuid, uuid, uuid, uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.space_rental_book_v1(uuid, uuid, uuid, uuid, uuid, timestamptz, timestamptz) to authenticated;

-- ── 6. the charge of a booking: a rented place is priced by its own fees ──
-- the rental branch and the level's name are new; the lease branch is as it was (from the live definition)
-- restates 0738: 20 of 121 lines change
create or replace function public.reservation_room_charge()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_open public.reservation_charges;
  v_counts boolean := new.status in ('reserved', 'checked_in', 'completed');
  v_desk uuid;
  v_office uuid;
  v_rental public.room_rentals;
  v_tz text;
  v_rules jsonb;
  v_bound int;
  v_half numeric;
  v_unit text;
  v_units int;
  v_fee bigint;
  v_vat numeric;
  v_name text;
  v_day date;
  v_period text;
  v_desc text;
  v_charge uuid;
  v_want boolean := false;
begin
  select * into v_open from public.reservation_charges c
   where c.reservation_id = new.id and c.reversed_at is null;
  if not v_counts and v_open.id is null then return new; end if;
  -- A booking that still counts and has not changed shape keeps its charge:
  -- checking in, completing, or the rental ending afterwards unwind nothing.
  if tg_op = 'UPDATE' and v_counts and v_open.id is not null
     and (old.starts_at, old.ends_at, old.member_id, old.seat_id, old.desk_id, old.office_id, old.level_id)
         is not distinct from
         (new.starts_at, new.ends_at, new.member_id, new.seat_id, new.desk_id, new.office_id, new.level_id) then
    return new;
  end if;

  if v_counts then
    v_desk := coalesce(new.desk_id, (select s.desk_id from public.seats s where s.id = new.seat_id));
    v_office := coalesce(new.office_id, (select d.office_id from public.desks d where d.id = v_desk));
    if new.rented then
      -- #4690 a place of the business rented out: priced by its own rental fees, no inbound lease
      v_want := exists (select 1 from public.space_rental_fees f
                         where f.workspace_id = new.workspace_id
                           and (f.office_id = new.office_id or f.level_id = new.level_id));
    else
      select * into v_rental from public.room_rentals r
       where r.office_id = v_office and r.status = 'active' and new.level_id is null;
      v_want := v_rental.id is not null;
    end if;
  end if;
  if not v_want and v_open.id is null then return new; end if;

  select w.timezone, w.booking_rules into v_tz, v_rules from public.workspaces w where w.id = new.workspace_id;
  v_bound := coalesce((v_rules->>'half_boundary_minutes')::int, 720);
  if v_bound <= 0 or v_bound >= 1440 then v_bound := 720; end if;
  v_half := greatest(1, coalesce((v_rules->>'half_day_hours')::int, 4)) * 60.0;

  if v_want then
    select q.unit, q.n, q.fee_cents into v_unit, v_units, v_fee
      from (select f.unit, f.fee_cents,
                   public.room_use_units(f.unit, new.starts_at, new.ends_at, v_tz, v_bound,
                                         v_rules->>'granularity', v_half) as n
              from (select r.unit, r.fee_cents from public.room_fees_for(v_rental.id, new.member_id) r
                     where not new.rented
                    union all
                    select s.unit, s.fee_cents from public.space_rental_fees s
                     where new.rented and s.workspace_id = new.workspace_id
                       and (s.office_id = new.office_id or s.level_id = new.level_id)) f
             where f.fee_cents > 0) q
     order by q.n * q.fee_cents, q.unit
     limit 1;
    v_want := v_unit is not null;
  end if;

  -- The price the member accepted stays while the billable shape is the same.
  if v_want and v_open.id is not null
     and v_open.rental_id is not distinct from v_rental.id
     and v_open.member_id = new.member_id
     and v_open.unit = v_unit and v_open.units = v_units then
    return new;
  end if;

  if v_open.id is not null then
    perform public.reservation_charge_reverse(v_open.id);
  end if;
  if not v_want then return new; end if;

  v_day := (new.starts_at at time zone v_tz)::date;
  v_period := to_char(v_day, 'YYYY-MM');
  select o.name into v_name from public.offices o where o.id = v_office;
  if v_name is null and new.level_id is not null then
    select l.name into v_name from public.levels l where l.id = new.level_id;
  end if;
  v_desc := coalesce(v_name, '') || ' · ' || to_char(v_day, 'YYYY-MM-DD');
  if public.workspace_charges_vat(new.workspace_id) then
    v_vat := coalesce(public.workspace_default_vat_percent(new.workspace_id, v_day), 0);
  else
    v_vat := 0;
  end if;

  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, vat_percent,
     text_facts)
  values (new.workspace_id, new.member_id, 'charge', 'service', (v_units * v_fee)::int,
          v_desc, v_period, v_day, v_vat,
          -- #3809: the room and the day as they were; the document prints them
          -- in its own language, the description stays the fallback.
          jsonb_build_object('kind', 'room_day', 'version', 1,
            'values', jsonb_build_object('room', coalesce(v_name, ''), 'day', v_day::text)))
  returning id into v_charge;
  insert into public.reservation_charges
    (workspace_id, reservation_id, member_id, rental_id, rental_revision, unit, units,
     unit_fee_cents, amount_cents, vat_percent, period, description, ledger_charge_id)
  values (new.workspace_id, new.id, new.member_id, v_rental.id, coalesce(v_rental.revision, 0), v_unit, v_units,
          v_fee, (v_units * v_fee)::int, v_vat, v_period, v_desc, v_charge);
  return new;
end;
$fn$;
revoke execute on function public.reservation_room_charge() from public, anon, authenticated;

-- ── 7. the builtin association template names every feature, spaceRental among them (dart run tool/build_builtin_templates.dart)
-- restates 1096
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionPasses":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- the template field of the new feature
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.spaceRental', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.placeBooking"],"process":"spaceManagement"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the setup levels name spaceRental among the place resources (dart run tool/build_setup_steps.dart)
-- restates 1096
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';
-- ── 9. one place at a time is a member's own rule: a rental is the business's booking for a customer ──
-- #4690 -- a member occupies one place at a time (or their allowance); a place rented out is the business's booking for
-- a billing customer, who may rent two places at once. A rented booking neither meets the rule nor counts against it.
-- restates 0119: 2 of 29 lines change
create or replace function public.enforce_one_place()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_allowance int;
  v_overlaps int;
begin
  if new.status in ('reserved', 'checked_in') and not new.rented
       and not public.seat_is_resource(new.seat_id) then
    v_allowance := public.member_simultaneous_allowance(new.member_id);
    select count(*) into v_overlaps from public.reservations r
      where r.member_id = new.member_id
        and r.id <> new.id and not r.rented
        and not public.seat_is_resource(r.seat_id)
        and r.status in ('reserved', 'checked_in')
        and tstzrange(r.starts_at, r.ends_at)
            && tstzrange(new.starts_at, new.ends_at);
    if v_overlaps >= v_allowance then
      -- the client pins the leading substring; the count is context
      raise exception 'you already have a reservation in that period (at most % at a time)',
        v_allowance using errcode = 'DKK19';
    end if;
  end if;
  return new;
end;
$function$;
revoke execute on function public.enforce_one_place() from public, anon, authenticated;

select public.set_deskilo_schema_version(1110);
