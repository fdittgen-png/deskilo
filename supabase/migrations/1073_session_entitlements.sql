-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row; four new tables; the studio kinds propose the feature; the builtin template and the setup levels are
--  restated; nothing stored changes)
--
-- #3633 (v3, studio S4.A) -- what pays for a session: the session entitlements a person holds, beside the half-day credits
-- of the place engine, which stay exactly as they are (member_credits, member_credit_uses and their reservation triggers).
--   * session_entitlement_products: what the business sells -- a session pass (a number of sessions, valid a number of
--     days), a trial, a single session, or a membership (unlimited, or a quota per week or per month); for some service
--     categories (none named: every session service); its price, and an optional mapping to a service of the same business.
--     No table, key or route is called `pass` alone: the guest passes keep the word.
--   * session_entitlements: one product held by one person (members.id, a local customer included): the product as it was
--     (a frozen snapshot), the sessions left, valid from and until (the business's days), pending (sold, not settled),
--     active or revoked, and where it came from (a sold line, S4.B, or a grant with its actor and reason).
--   * session_entitlement_uses: what paid for one booking -- the entitlement, the booking, the session's date in the
--     business's time zone (the period of a quota) -- used, or given back.
--   * session_entitlement_freezes: dates an entitlement is frozen; its validity moves by each frozen day once, the
--     validity before kept on the freeze; two freezes of one entitlement never overlap.
--   * session_entitlement_take(booking): the server's booking command (S3.B) spends what the person holds for one
--     booking -- the applicable active entitlements locked, the one that expires first taken (then the oldest), a quota
--     counted on the session's date in the business's time zone; a second take of the same booking answers the same use;
--     nothing applicable is a refusal, never a negative balance. session_entitlement_give_back(booking) restores that use
--     once and extends nothing: an expired or frozen entitlement stays as it is.
--   * session_entitlement_freeze_v1: whoever manages the services freezes an active entitlement for dates from today on.
--   * Who reads: the products by the business's members; entitlements, uses and freezes by whoever manages the services,
--     and a person their own. Products are written by whoever manages the services while the feature is on; the rest have
--     no direct writer (the commands, and S4.B's sale and grant). No row moves to another business.
-- Refusals: DKO03 nothing to take (the detail names why), or the booking unknown; DKO04 a freeze is refused (the detail
-- names why); DKN01 the feature is off, or the right is missing.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('sessionPasses', 'sessions', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.sessionPasses', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.sessions"],"process":"membershipCommerce"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

update public.business_kinds
   set feature_profile = feature_profile || '{"sessionPasses": true}'::jsonb
 where code in ('studio', 'salon', 'practice');

-- ── what the business sells ────────────────────────────────────────────────────────────────────────────
create table public.session_entitlement_products (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  kind text not null check (kind in ('session_pass', 'trial', 'single_session', 'membership')),
  name text not null check (char_length(btrim(name)) between 1 and 120),
  -- a number of sessions; null only for a membership (unlimited, or its quota)
  sessions int check (sessions between 1 and 1000),
  quota_period text check (quota_period in ('week', 'month')),
  quota int check (quota between 1 and 1000),
  validity_days int check (validity_days between 1 and 3660),
  -- the service categories it covers; empty: every session service
  category_ids uuid[] not null default '{}',
  price_minor bigint not null check (price_minor >= 0),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  catalogue_item_id uuid,
  active boolean not null default true,
  revision int not null default 1,
  check ((kind = 'membership') = (sessions is null)),
  check ((quota_period is null) = (quota is null)),
  check (quota is null or kind = 'membership'),
  check (kind = 'membership' or validity_days is not null),
  check (kind <> 'single_session' or sessions = 1),
  unique (workspace_id, id),
  foreign key (workspace_id, catalogue_item_id) references public.services (workspace_id, id)
);
select public.ensure_system_columns('session_entitlement_products');

-- ── what a person holds ────────────────────────────────────────────────────────────────────────────────
create table public.session_entitlements (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  product_id uuid not null,
  -- the product as it was held: kind, name, sessions, quota_period, quota, validity_days, category_ids, revision
  product jsonb not null check (jsonb_typeof(product) = 'object'),
  sessions_left int check (sessions_left >= 0),
  valid_from date not null,
  valid_until date,
  state text not null default 'pending' check (state in ('pending', 'active', 'revoked')),
  source_kind text not null check (source_kind in ('sale', 'grant')),
  source_line_id uuid,
  granted_by_member_id uuid,
  grant_reason text check (char_length(grant_reason) <= 200),
  revision int not null default 1,
  check (valid_until is null or valid_until >= valid_from),
  check ((source_kind = 'grant') = (granted_by_member_id is not null)),
  unique (workspace_id, id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id),
  foreign key (workspace_id, product_id) references public.session_entitlement_products (workspace_id, id),
  foreign key (workspace_id, granted_by_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('session_entitlements');
create index session_entitlements_holder on public.session_entitlements (workspace_id, member_id) where state = 'active';

-- ── what paid for a booking ────────────────────────────────────────────────────────────────────────────
create table public.session_entitlement_uses (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  entitlement_id uuid not null,
  booking_id uuid not null,
  -- the session's date in the business's time zone: the period of a quota
  period_date date not null,
  state text not null default 'used' check (state in ('used', 'given_back')),
  given_back_at timestamptz,
  check ((state = 'given_back') = (given_back_at is not null)),
  unique (workspace_id, id),
  foreign key (workspace_id, entitlement_id) references public.session_entitlements (workspace_id, id),
  foreign key (workspace_id, booking_id) references public.session_bookings (workspace_id, id)
);
select public.ensure_system_columns('session_entitlement_uses');
create unique index session_entitlement_uses_one_per_booking on public.session_entitlement_uses (booking_id) where state = 'used';

-- ── the dates an entitlement is frozen ─────────────────────────────────────────────────────────────────
create table public.session_entitlement_freezes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  entitlement_id uuid not null,
  from_date date not null,
  to_date date not null,
  -- the validity before this freeze moved it (null: an entitlement without an end)
  valid_until_before date,
  request_id uuid not null,
  frozen_by_member_id uuid,
  check (to_date >= from_date),
  unique (workspace_id, id),
  unique (workspace_id, request_id),
  foreign key (workspace_id, entitlement_id) references public.session_entitlements (workspace_id, id),
  foreign key (workspace_id, frozen_by_member_id) references public.members (workspace_id, id),
  constraint session_entitlement_freezes_apart exclude using gist
    (entitlement_id with =, daterange(from_date, to_date, '[]') with &&)
);
select public.ensure_system_columns('session_entitlement_freezes');

-- ── the rules a row keeps ──────────────────────────────────────────────────────────────────────────────
-- products are written only while the feature is on; no row moves to another business
create or replace function public.session_entitlement_rules()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'UPDATE' and new.workspace_id <> old.workspace_id then
    perform public.refuse('DKO03', '{"reason": "business_fixed"}'::jsonb, 'a session entitlement row stays with its business');
  end if;
  if auth.uid() is not null
     and not public.feature_effective(case when tg_op = 'DELETE' then old.workspace_id else new.workspace_id end, 'sessionPasses') then
    perform public.refuse('DKN01', null, 'the session passes are off');
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$fn$;
revoke execute on function public.session_entitlement_rules() from public, anon, authenticated;
create trigger session_entitlement_products_rules before insert or update or delete on public.session_entitlement_products
  for each row execute function public.session_entitlement_rules();
create trigger session_entitlements_rules before insert or update or delete on public.session_entitlements
  for each row execute function public.session_entitlement_rules();
create trigger session_entitlement_uses_rules before insert or update or delete on public.session_entitlement_uses
  for each row execute function public.session_entitlement_rules();
create trigger session_entitlement_freezes_rules before insert or update or delete on public.session_entitlement_freezes
  for each row execute function public.session_entitlement_rules();

select public.ensure_table_guards('public.session_entitlement_products', null, array['manageServices']);
select public.ensure_table_guards('public.session_entitlements', array['manageServices'], null);
select public.ensure_table_guards('public.session_entitlement_uses', array['manageServices'], null);
select public.ensure_table_guards('public.session_entitlement_freezes', array['manageServices'], null);
-- a person reads what they hold, its uses and its freezes, whoever else reads the business's
create policy session_entitlements_own on public.session_entitlements for select to authenticated
  using (member_id in (select m.id from public.members m where m.user_id = (select auth.uid())));
create policy session_entitlement_uses_own on public.session_entitlement_uses for select to authenticated
  using (entitlement_id in (select e.id from public.session_entitlements e join public.members m on m.workspace_id = e.workspace_id
                             and m.id = e.member_id where m.user_id = (select auth.uid())));
create policy session_entitlement_freezes_own on public.session_entitlement_freezes for select to authenticated
  using (entitlement_id in (select e.id from public.session_entitlements e join public.members m on m.workspace_id = e.workspace_id
                             and m.id = e.member_id where m.user_id = (select auth.uid())));

-- ── spending for a booking, and giving back ────────────────────────────────────────────────────────────
-- The server's booking command (S3.B) calls these inside its own transaction; no member calls them.
create or replace function public.session_entitlement_take(p_workspace_id uuid, p_booking_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_use public.session_entitlement_uses;
  v_booking public.session_bookings;
  v_day date;
  v_category uuid;
  v_e public.session_entitlements;
  v_id uuid;
  v_used int;
begin
  select * into v_use from public.session_entitlement_uses u
   where u.workspace_id = p_workspace_id and u.booking_id = p_booking_id and u.state = 'used';
  if v_use.id is not null then
    return jsonb_build_object('use_id', v_use.id, 'entitlement_id', v_use.entitlement_id, 'replayed', true);
  end if;
  select * into v_booking from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id for update;
  if v_booking.id is null then
    perform public.refuse('DKO03', '{"reason": "booking_unknown"}'::jsonb, 'no such booking');
  end if;
  -- the session's date in the business's time zone, and its service's category
  select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date, sv.category_id
    into v_day, v_category
    from public.sessions s
    join public.workspaces w on w.id = s.workspace_id
    join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where s.workspace_id = p_workspace_id and s.id = v_booking.session_id;
  -- the applicable entitlements, the one that expires first then the oldest; each locked, then judged again under its lock
  for v_id in
    select e.id from public.session_entitlements e
     where e.workspace_id = p_workspace_id and e.member_id = v_booking.member_id and e.state = 'active'
       and e.valid_from <= v_day and (e.valid_until is null or e.valid_until >= v_day)
       and (jsonb_array_length(coalesce(e.product -> 'category_ids', '[]'::jsonb)) = 0
            or (v_category is not null and e.product -> 'category_ids' ? v_category::text))
       and not exists (select 1 from public.session_entitlement_freezes f
                        where f.entitlement_id = e.id and v_day between f.from_date and f.to_date)
     order by e.valid_until nulls last, e.created_datetime, e.id
  loop
    select * into v_e from public.session_entitlements e where e.id = v_id and e.state = 'active' for update;
    continue when v_e.id is null;
    if v_e.sessions_left is not null then
      continue when v_e.sessions_left < 1;
    elsif (v_e.product ->> 'quota') is not null then
      select count(*)::int into v_used from public.session_entitlement_uses u
       where u.entitlement_id = v_e.id and u.state = 'used'
         and date_trunc(v_e.product ->> 'quota_period', u.period_date) = date_trunc(v_e.product ->> 'quota_period', v_day);
      continue when v_used >= (v_e.product ->> 'quota')::int;
    end if;
    update public.session_entitlements set sessions_left = sessions_left - 1 where id = v_e.id and sessions_left is not null;
    insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date)
    values (p_workspace_id, v_e.id, p_booking_id, v_day)
    returning * into v_use;
    update public.session_bookings set paid_kind = 'session_entitlement', paid_ref = v_use.id where id = p_booking_id;
    return jsonb_build_object('use_id', v_use.id, 'entitlement_id', v_e.id, 'replayed', false);
  end loop;
  perform public.refuse('DKO03', jsonb_build_object('reason', 'nothing_to_take', 'period_date', v_day),
    'the person holds nothing that pays for this session');
end;
$fn$;
revoke execute on function public.session_entitlement_take(uuid, uuid) from public, anon, authenticated;

create or replace function public.session_entitlement_give_back(p_workspace_id uuid, p_booking_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_use public.session_entitlement_uses;
begin
  select * into v_use from public.session_entitlement_uses u
   where u.workspace_id = p_workspace_id and u.booking_id = p_booking_id and u.state = 'used' for update;
  if v_use.id is null then
    return jsonb_build_object('given_back', false);
  end if;
  update public.session_entitlement_uses set state = 'given_back', given_back_at = now() where id = v_use.id;
  -- the session comes back to what paid for it; its validity stays as it is
  update public.session_entitlements set sessions_left = sessions_left + 1 where id = v_use.entitlement_id and sessions_left is not null;
  update public.session_bookings set paid_kind = null, paid_ref = null where id = p_booking_id and paid_ref = v_use.id;
  return jsonb_build_object('given_back', true, 'use_id', v_use.id, 'entitlement_id', v_use.entitlement_id);
end;
$fn$;
revoke execute on function public.session_entitlement_give_back(uuid, uuid) from public, anon, authenticated;

-- ── freezing for dates ─────────────────────────────────────────────────────────────────────────────────
-- From today on (never back in time), an active entitlement that has not expired; its validity moves by the frozen days
-- once; an overlapping freeze of the same entitlement is refused. A freeze asked again answers the same freeze.
create or replace function public.session_entitlement_freeze_v1(p_workspace_id uuid, p_request_id uuid, p_entitlement_id uuid,
                                                                p_from date, p_to date)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_today date;
  v_e public.session_entitlements;
  v_f public.session_entitlement_freezes;
  v_days int;
begin
  if not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'only whoever manages the services freezes a session entitlement');
  end if;
  if not public.feature_effective(p_workspace_id, 'sessionPasses') then
    perform public.refuse('DKN01', null, 'the session passes are off');
  end if;
  select * into v_f from public.session_entitlement_freezes f where f.workspace_id = p_workspace_id and f.request_id = p_request_id;
  if v_f.id is not null then
    return jsonb_build_object('freeze_id', v_f.id, 'valid_until',
      (select e.valid_until from public.session_entitlements e where e.id = v_f.entitlement_id), 'replayed', true);
  end if;
  if p_request_id is null or p_from is null or p_to is null or p_to < p_from then
    perform public.refuse('DKO04', '{"reason": "dates"}'::jsonb, 'a freeze names its request and its dates, the first before the last');
  end if;
  v_today := public.workspace_today(p_workspace_id);
  if p_from < v_today then
    perform public.refuse('DKO04', '{"reason": "in_the_past"}'::jsonb, 'a freeze starts today or later');
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.id = p_entitlement_id for update;
  if v_e.id is null or v_e.state <> 'active' then
    perform public.refuse('DKO04', '{"reason": "not_active"}'::jsonb, 'only an active session entitlement is frozen');
  end if;
  if v_e.valid_until is not null and v_e.valid_until < p_from then
    perform public.refuse('DKO04', '{"reason": "expired"}'::jsonb, 'an entitlement is frozen while it is valid');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  v_days := p_to - p_from + 1;
  begin
    insert into public.session_entitlement_freezes (workspace_id, entitlement_id, from_date, to_date, valid_until_before,
                                                    request_id, frozen_by_member_id)
    values (p_workspace_id, v_e.id, p_from, p_to, v_e.valid_until, p_request_id, v_me)
    returning * into v_f;
  exception when exclusion_violation then
    perform public.refuse('DKO04', '{"reason": "overlap"}'::jsonb, 'these dates overlap a freeze of the same entitlement');
  end;
  update public.session_entitlements set valid_until = valid_until + v_days, revision = revision + 1
   where id = v_e.id and valid_until is not null
  returning * into v_e;
  return jsonb_build_object('freeze_id', v_f.id, 'valid_until', v_e.valid_until, 'days', v_days, 'replayed', false);
end;
$fn$;
revoke execute on function public.session_entitlement_freeze_v1(uuid, uuid, uuid, date, date) from public, anon;
grant execute on function public.session_entitlement_freeze_v1(uuid, uuid, uuid, date, date) to authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_entitlement_products', null),
('session_entitlements', 'manageServices'),
('session_entitlement_uses', 'manageServices'),
('session_entitlement_freezes', 'manageServices');
-- END EXPORT TABLE ROWS

-- ── the builtin association template writes the feature flags: it names every feature of the tree, sessionPasses among them
-- (dart run tool/build_builtin_templates.dart)
-- restates 1072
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionPasses":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- ── the setup levels name sessionPasses (dart run tool/build_setup_steps.dart)
-- restates 1072
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1073);
