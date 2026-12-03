-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row; five nullable service columns; eight new tables; the studio kinds propose the feature; nothing stored
--  changes)
--
-- #3630 (v3, studio S1) -- the session model: how a service is offered, who gives it, where, and the occurrences and bookings
-- the later leaves fill. Nothing can be booked yet (S2 publishes sessions, S3 books them).
--   * A service (services) says how it is offered: `offered_as` a class (several people on a timetable), an appointment (one
--     person in a practitioner's free time) or a course (a fixed series sold as one); null is not a session service. With it its
--     usual capacity, a level, the kind of room it needs and its delivery (on site or online). An offered service has a
--     duration; a service kept in stock is never offered as a session.
--   * session_rooms: a room of the business (name, kind, capacity), with an optional link to a seat of the place engine of the
--     same business. The link alone does not make shared use safe: the shared-room guard comes before S2 publishes there.
--   * session_practitioners: an operational resource of the business (display name, the lines the public page may show and
--     whether it may, an optional same-business member link). No account, membership, employment or supplier is needed.
--     session_practitioner_services: the services each gives. session_practitioner_hours: a weekly pattern (weekday) and dated
--     exceptions (on_date), each a span that is available or not.
--   * sessions: one occurrence -- service, practitioner, room (null only for an online service), start and end, buffers before
--     and after (0), the half-open occupied range [start - before, end + after) its trigger keeps, capacity (1 for an appointment), its
--     origin, its state and the price as offered. S1 owns occupancy: a practitioner or a room is never occupied twice by
--     sessions in an occupying state (scheduled, held_for_payment, completed; one predicate, session_state_occupies). A draft,
--     a cancelled or an expired session occupies nothing.
--   * session_bookings: one person (the local customer, members.id) in one session -- booked, waiting (with its position),
--     offered, held, cancelled (by whom, in time or late), attended, no_show -- the rule version and deadline S3 snapshots, an
--     enrolment, and what paid for it (S4).
--   * session_course_series and session_enrolments: a course's series identity and its frozen sold occurrences; S3/S4 book and
--     sell all of them or none.
--   * Who writes: rooms, practitioners, their services and hours are written by whoever manages the services, while the
--     feature is on; sessions and bookings have no direct writer (S2 and S3 bring their commands). Rooms, sessions and courses
--     are read by the business's members; practitioners, bookings and enrolments by whoever manages the services, and a
--     person reads their own bookings and enrolments. No row moves to another business. A practitioner linked to a member
--     shows on the public page only by that member's consent. An assistant session is denied (the table guards).
--   * The studio, salon and practice kinds propose the feature.
-- Refusals: DKO01 a session model row breaks a rule (the detail names it); DKO02 a practitioner or a room is already occupied
-- for that range; DKN01 the feature is off.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('sessions', 'services', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.sessions', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.services"],"process":"membershipCommerce"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

update public.business_kinds
   set feature_profile = feature_profile || '{"sessions": true}'::jsonb
 where code in ('studio', 'salon', 'practice');

-- ── how a service is offered ───────────────────────────────────────────────────────────────────────────
-- audience: all row readers (how a service is offered is as readable as its duration and its public switch)
alter table public.services
  add column if not exists offered_as text check (offered_as in ('class', 'appointment', 'course')),
  add column if not exists usual_capacity int check (usual_capacity between 1 and 1000),
  add column if not exists level text check (char_length(btrim(level)) between 1 and 40),
  add column if not exists room_kind text check (char_length(btrim(room_kind)) between 1 and 40),
  add column if not exists delivery text check (delivery in ('on_site', 'online'));
alter table public.services
  add constraint services_offered_has_duration check (offered_as is null or duration_minutes is not null),
  add constraint services_offered_not_stocked check (offered_as is null or not stockable);
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that services has new columns
alter function public.system_columns_stamp() cost 100;

-- ── rooms ──────────────────────────────────────────────────────────────────────────────────────────────
create table public.session_rooms (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  kind text check (char_length(btrim(kind)) between 1 and 40),
  capacity int not null default 1 check (capacity between 1 and 1000),
  seat_id uuid references public.seats (id) on delete set null,
  retired_at timestamptz,
  unique (workspace_id, id)
);
select public.ensure_system_columns('session_rooms');
create unique index session_rooms_active_name on public.session_rooms (workspace_id, lower(btrim(name))) where retired_at is null;

-- ── practitioners, their services and hours ────────────────────────────────────────────────────────────
create table public.session_practitioners (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 80),
  public_lines text not null default '' check (char_length(public_lines) <= 500),
  public_consent boolean not null default false,
  member_id uuid,
  retired_at timestamptz,
  unique (workspace_id, id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete set null (member_id)
);
select public.ensure_system_columns('session_practitioners');
create unique index session_practitioners_one_member on public.session_practitioners (workspace_id, member_id)
  where member_id is not null and retired_at is null;

create table public.session_practitioner_services (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  practitioner_id uuid not null,
  service_id uuid not null,
  primary key (practitioner_id, service_id),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id) on delete cascade,
  foreign key (workspace_id, service_id) references public.services (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_practitioner_services');

create table public.session_practitioner_hours (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  practitioner_id uuid not null,
  weekday int check (weekday between 1 and 7),
  on_date date,
  starts time not null,
  ends time not null,
  available boolean not null default true,
  check ((weekday is null) <> (on_date is null)),
  check (starts < ends),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_practitioner_hours');

-- ── courses ────────────────────────────────────────────────────────────────────────────────────────────
create table public.session_course_series (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  service_id uuid not null,
  title text not null check (char_length(btrim(title)) between 1 and 120),
  occurrences int not null check (occurrences between 1 and 200),
  unique (workspace_id, id),
  foreign key (workspace_id, service_id) references public.services (workspace_id, id)
);
select public.ensure_system_columns('session_course_series');

-- ── sessions ───────────────────────────────────────────────────────────────────────────────────────────
-- the one predicate of occupancy: the states in which a session holds its practitioner and its room
create or replace function public.session_state_occupies(p_state text)
returns boolean language sql immutable parallel safe set search_path = '' as $fn$
  select p_state in ('scheduled', 'held_for_payment', 'completed')
$fn$;
revoke execute on function public.session_state_occupies(text) from public, anon;
grant execute on function public.session_state_occupies(text) to authenticated;

create table public.sessions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  service_id uuid not null,
  practitioner_id uuid not null,
  room_id uuid,
  course_series_id uuid,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  buffer_before_minutes int not null default 0 check (buffer_before_minutes between 0 and 240),
  buffer_after_minutes int not null default 0 check (buffer_after_minutes between 0 and 240),
  -- [start - before, end + after), kept by sessions_rules from the four columns it is made of, whoever writes the row
  occupied tstzrange not null,
  capacity int not null check (capacity between 1 and 1000),
  origin text not null check (origin in ('timetable', 'appointment', 'single')),
  state text not null default 'draft'
    check (state in ('draft', 'scheduled', 'held_for_payment', 'completed', 'cancelled', 'expired')),
  state_reason text check (char_length(state_reason) <= 200),
  hold_until timestamptz,
  offered_price_minor bigint check (offered_price_minor >= 0),
  currency text check (currency ~ '^[A-Z]{3}$'),
  revision int not null default 1,
  check (starts_at < ends_at),
  check (ends_at - starts_at <= make_interval(hours => 24)),
  check ((state = 'held_for_payment') = (hold_until is not null)),
  check ((offered_price_minor is null) = (currency is null)),
  unique (workspace_id, id),
  foreign key (workspace_id, service_id) references public.services (workspace_id, id),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id),
  foreign key (workspace_id, room_id) references public.session_rooms (workspace_id, id),
  foreign key (workspace_id, course_series_id) references public.session_course_series (workspace_id, id),
  constraint sessions_practitioner_free exclude using gist
    (workspace_id with =, practitioner_id with =, occupied with &&) where (public.session_state_occupies(state)),
  constraint sessions_room_free exclude using gist
    (workspace_id with =, room_id with =, occupied with &&) where (room_id is not null and public.session_state_occupies(state))
);
select public.ensure_system_columns('sessions');

-- ── bookings and enrolments ────────────────────────────────────────────────────────────────────────────
create table public.session_enrolments (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  course_series_id uuid not null,
  member_id uuid not null,
  state text not null default 'active' check (state in ('active', 'cancelled')),
  unique (workspace_id, id),
  foreign key (workspace_id, course_series_id) references public.session_course_series (workspace_id, id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('session_enrolments');

create table public.session_bookings (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  session_id uuid not null,
  member_id uuid not null,
  state text not null default 'booked'
    check (state in ('booked', 'waiting', 'offered', 'held', 'cancelled', 'attended', 'no_show')),
  waiting_position int check (waiting_position >= 1),
  offered_until timestamptz,
  held_until timestamptz,
  cancelled_at timestamptz,
  cancelled_by uuid,
  cancelled_late boolean,
  rule_version int,
  cancel_deadline timestamptz,
  enrolment_id uuid,
  paid_kind text check (char_length(paid_kind) between 1 and 40),
  paid_ref uuid,
  check ((state = 'waiting') = (waiting_position is not null)),
  check ((state = 'offered') = (offered_until is not null)),
  check ((state = 'held') = (held_until is not null)),
  check ((state = 'cancelled') = (cancelled_at is not null)),
  check ((paid_kind is null) = (paid_ref is null)),
  unique (workspace_id, id),
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id),
  foreign key (workspace_id, enrolment_id) references public.session_enrolments (workspace_id, id),
  foreign key (workspace_id, cancelled_by) references public.members (workspace_id, id) on delete set null (cancelled_by)
);
select public.ensure_system_columns('session_bookings');
create unique index session_bookings_one_live on public.session_bookings (session_id, member_id) where state <> 'cancelled';

-- ── the rules a row keeps ──────────────────────────────────────────────────────────────────────────────
-- rooms, practitioners, their services and hours: written only while the feature is on
create or replace function public.session_model_rules()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'UPDATE' and new.workspace_id <> old.workspace_id then
    raise exception 'a session model row stays with its business' using errcode = 'DKO01', detail = 'business_fixed';
  end if;
  if auth.uid() is not null
     and not public.feature_effective(case when tg_op = 'DELETE' then old.workspace_id else new.workspace_id end, 'sessions') then
    raise exception 'the sessions are off' using errcode = 'DKN01';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$fn$;
revoke execute on function public.session_model_rules() from public, anon, authenticated;
create trigger session_rooms_rules before insert or update or delete on public.session_rooms
  for each row execute function public.session_model_rules();
create trigger session_practitioners_rules before insert or update or delete on public.session_practitioners
  for each row execute function public.session_model_rules();
create trigger session_practitioner_services_rules before insert or update or delete on public.session_practitioner_services
  for each row execute function public.session_model_rules();
create trigger session_practitioner_hours_rules before insert or update or delete on public.session_practitioner_hours
  for each row execute function public.session_model_rules();

-- a room links a seat of its own business only
create or replace function public.session_rooms_seat_rule()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if new.seat_id is not null
     and not exists (select 1 from public.seats s where s.id = new.seat_id and s.workspace_id = new.workspace_id) then
    raise exception 'a room links a seat of its own business' using errcode = 'DKO01', detail = 'seat_unknown';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_rooms_seat_rule() from public, anon, authenticated;
create trigger session_rooms_seat before insert or update on public.session_rooms
  for each row execute function public.session_rooms_seat_rule();

-- a practitioner linked to a member shows on the public page only by that member's own consent: whoever else writes the
-- row cannot give it, and changing what the page shows (the name, the lines, the member) withdraws it until the member gives it again
create or replace function public.session_practitioners_consent_rule()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_self boolean := new.member_id is not null and exists (
    select 1 from public.members m where m.workspace_id = new.workspace_id and m.id = new.member_id and m.user_id = auth.uid());
begin
  -- the link to a member is written by #3855's link command under its own authorization, never by whoever manages the services
  if auth.uid() is not null and new.member_id is distinct from (case when tg_op = 'UPDATE' then old.member_id end) then
    raise exception 'a practitioner is linked to a member through the link command' using errcode = 'DKO01', detail = 'member_link_elsewhere';
  end if;
  -- a new link, whoever writes it, starts without consent: the consent given for another link or none is not this member's
  if new.member_id is not null
     and (tg_op = 'INSERT' or new.member_id is distinct from old.member_id) then
    new.public_consent := false;
  end if;
  if new.member_id is null or auth.uid() is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and not v_self
     and (new.display_name is distinct from old.display_name or new.public_lines is distinct from old.public_lines
          or new.member_id is distinct from old.member_id) then
    new.public_consent := false;
  end if;
  if new.public_consent and not v_self and (tg_op = 'INSERT' or not old.public_consent) then
    raise exception 'only the practitioner gives their consent to the public page' using errcode = 'DKO01', detail = 'consent_self_only';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_practitioners_consent_rule() from public, anon, authenticated;
create trigger session_practitioners_consent before insert or update on public.session_practitioners
  for each row execute function public.session_practitioners_consent_rule();

-- a practitioner gives services offered as sessions only
create or replace function public.session_practitioner_services_rule()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if not exists (select 1 from public.services s
                  where s.id = new.service_id and s.workspace_id = new.workspace_id and s.offered_as is not null) then
    raise exception 'a practitioner gives a service offered as a session' using errcode = 'DKO01', detail = 'service_not_offered';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_practitioner_services_rule() from public, anon, authenticated;
create trigger session_practitioner_services_offered before insert or update on public.session_practitioner_services
  for each row execute function public.session_practitioner_services_rule();

-- a session: its service is offered as one, an appointment holds one person, a room only an online service may go without,
-- and the practitioner gives the service; an occupied practitioner or room is refused in its own words
create or replace function public.sessions_rules()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_service public.services;
begin
  new.occupied := tstzrange(new.starts_at - make_interval(mins => new.buffer_before_minutes),
                            new.ends_at + make_interval(mins => new.buffer_after_minutes), '[)');
  select * into v_service from public.services s where s.id = new.service_id and s.workspace_id = new.workspace_id;
  if v_service.offered_as is null then
    raise exception 'a session is of a service offered as one' using errcode = 'DKO01', detail = 'service_not_offered';
  end if;
  if v_service.offered_as = 'appointment' and new.capacity <> 1 then
    raise exception 'an appointment holds one person' using errcode = 'DKO01', detail = 'appointment_capacity';
  end if;
  if new.room_id is null and coalesce(v_service.delivery, 'on_site') <> 'online' then
    raise exception 'a session on site has its room' using errcode = 'DKO01', detail = 'room_required';
  end if;
  if not exists (select 1 from public.session_practitioner_services ps
                  where ps.practitioner_id = new.practitioner_id and ps.service_id = new.service_id) then
    raise exception 'the practitioner gives this service' using errcode = 'DKO01', detail = 'practitioner_service';
  end if;
  if public.session_state_occupies(new.state) then
    if exists (select 1 from public.sessions o
                where o.workspace_id = new.workspace_id and o.id <> new.id and o.practitioner_id = new.practitioner_id
                  and public.session_state_occupies(o.state) and o.occupied && new.occupied) then
      raise exception 'the practitioner is already taken then' using errcode = 'DKO02', detail = 'practitioner_taken';
    end if;
    if new.room_id is not null and exists (
         select 1 from public.sessions o
          where o.workspace_id = new.workspace_id and o.id <> new.id and o.room_id = new.room_id
            and public.session_state_occupies(o.state) and o.occupied && new.occupied) then
      raise exception 'the room is already taken then' using errcode = 'DKO02', detail = 'room_taken';
    end if;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.sessions_rules() from public, anon, authenticated;
create trigger sessions_rules before insert or update on public.sessions
  for each row execute function public.sessions_rules();

-- ── who reads and writes ───────────────────────────────────────────────────────────────────────────────
select public.ensure_table_guards('public.session_rooms', null, array['manageServices']);
select public.ensure_table_guards('public.session_practitioners', array['manageServices'], array['manageServices']);
select public.ensure_table_guards('public.session_practitioner_services', null, array['manageServices']);
select public.ensure_table_guards('public.session_practitioner_hours', null, array['manageServices']);
select public.ensure_table_guards('public.session_course_series', null, null);
select public.ensure_table_guards('public.sessions', null, null);
select public.ensure_table_guards('public.session_enrolments', array['manageServices'], null);
select public.ensure_table_guards('public.session_bookings', array['manageServices'], null);
-- a person reads their own bookings and enrolments, whoever else reads the business's
create policy session_enrolments_own on public.session_enrolments for select to authenticated
  using (member_id in (select m.id from public.members m where m.user_id = (select auth.uid())));
create policy session_bookings_own on public.session_bookings for select to authenticated
  using (member_id in (select m.id from public.members m where m.user_id = (select auth.uid())));

-- the builtin association template writes the feature flags: it names every feature of the tree, sessions among them
-- (dart run tool/build_builtin_templates.dart)
-- restates 1043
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_rooms', null),
('session_practitioners', 'manageServices'),
('session_practitioner_services', null),
('session_practitioner_hours', null),
('session_course_series', null),
('sessions', null),
('session_enrolments', 'manageServices'),
('session_bookings', 'manageServices');
-- END EXPORT TABLE ROWS

-- #3630 -- the setup levels the server answers with: the sessions join the money level of the invoices
-- (dart run tool/build_setup_steps.dart); the statement of 1043 with `sessions` added to money.invoices
-- restates 1043
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1065);
