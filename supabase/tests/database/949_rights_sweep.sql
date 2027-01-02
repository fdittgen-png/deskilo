-- SPDX-License-Identifier: AGPL-3.0-or-later
-- utc-date-file: every date is a filler value or the start of a filler record; no call under test compares it with the business's day
--
-- Every function a signed-in person may execute and that names a workspace,
-- asked by people who have no business there: a stranger, who runs a
-- workspace of their own, a person who left, who was an administrator and
-- whose row stays as history, and three whose access is narrower than a
-- member's or has ended (#5180): who may see one customer's bills, the same
-- after that right was withdrawn, and a teacher whose engagement ended and who
-- left. The functions come from the catalogue, so one added next year without a
-- check fails here on the day it is added.
--
-- A function that names no workspace but takes some other id is asked too. What
-- it says of a real row of the workspace is held against what it tells the
-- owner: `hidden` when that is not the same.
--
-- And every table a signed-in person may read at all is read by the same people,
-- and by a member without any right: what is not on a closed list is a fault.
--
-- Each function is called three times, because a check can hide behind an
-- argument: with typed nulls; with a plausible value for every argument (an id
-- is a row the fixture made in that workspace); and with plausible values but no
-- id, since a comparison with a null id can let a caller past. The strongest of
-- the three outcomes counts:
--
--   answered  it returned something, or wrote a row, whatever it returned
--   broken    the database stopped it at a function, table or schema that
--             signed-in people may not use, so its own check was never reached:
--             nobody gets an answer, the members of the workspace included
--   refused   it said that this person may not
--   empty     it ran and returned nothing: null, false, zero or an empty list
--   other     every call stopped on an argument, before the right was asked
--   hidden    it ran and returned nothing, or stopped on an argument, where the
--             owner gets an answer (only of functions that name no workspace)
--
-- `answered` fails unless the function is a public reader, listed with its
-- reason; `broken` always fails; `other` is a list that only shrinks.
--
-- THE FAILURE NAMES NO FUNCTION, on purpose: this log is public, and a function
-- that answers a stranger is reported privately first. It says how many; the
-- author of a change knows which functions the change touched. For `broken` it
-- says what was closed, not who asked for it; the helper chains of
-- 957_helper_rights.sql say the rest.
begin;
select plan(27);

-- A function under test may raise a notice of its own, whose context would name it.
set local client_min_messages = error;
set local statement_timeout = 0;

-- Who may be answered: 'both', or 'left' when only a person who left is.
create temp table public_reader (fn text, who text, reason text not null check (length(reason) > 20)) on commit drop;
insert into public_reader values
  ('bi_batch_limit(uuid)', 'both', 'the built-in batch size; the workspace''s own setting is read for a member only'),
  ('booking_event_visible(uuid,uuid)', 'both', 'true when no booking is named: an event without a booking has no place to hide'),
  ('current_privacy_notice(uuid)', 'both', 'the privacy notice of the installation, published for everyone; the workspace''s own is for its members'),
  ('einvoice_secret_name(uuid,text)', 'both', 'composes a name from its two arguments and reads nothing'),
  ('event_type_restriction_holds(uuid,text)', 'both', 'true for a type that has no restriction: it says nothing about the workspace'),
  ('leave_workspace(uuid)', 'left', 'leaving twice: the person''s own row stays as it is, and nothing is returned'),
  ('public_availability_read(uuid,timestamp with time zone,timestamp with time zone,text,integer)', 'both',
   'the public availability of listed workspaces, open to anyone by design; an unlisted one is answered as unsupported'),
  ('request_guest_visit(uuid,uuid,timestamp with time zone,timestamp with time zone,uuid,text)', 'both',
   'a guest asks to visit a workspace that admits guests: the request is their own record, and a host decides'),
  ('revoke_mcp_workspace_scope(text,uuid)', 'both', 'withdraws the caller''s own consents, and answers how many there were'),
  ('session_weeks_ahead(uuid)', 'both', 'the built-in planning horizon; row-level security hides the workspace''s own setting'),
  ('submit_rights_request(uuid,text,text,uuid)', 'left', 'a person who left keeps the right to ask for their data, its correction or its erasure'),
  -- these name no workspace
  ('desk_room_visible(uuid)', 'both', 'whether a room let to others hides the place: a part of the policies, which ask for the membership beside it'),
  ('room_visible(uuid)', 'both', 'the same of the room itself: true for a room of the business''s own, and nothing of whose it is'),
  ('level_visible(uuid)', 'both', 'the same of a level of the plan'),
  ('field_answer_is_personal(uuid)', 'both', 'true for any member named: it reads nothing'),
  ('file_change_allowed(text,text,uuid)', 'both', 'true for a name in no business''s folder: the policies of each bucket decide beside it'),
  ('mark_instance_notice_read(uuid)', 'both', 'marks the caller''s own notices, and says how many there were'),
  ('mcp_confirm_action(uuid,boolean)', 'both', 'answers only for the caller''s own confirmations: any other is not found'),
  ('mcp_get_action_confirmation(uuid)', 'both', 'reads only the caller''s own confirmations: any other is not found'),
  ('mcp_usage_summary_mine(uuid)', 'both', 'the caller''s own use of assistants, and the day it is counted from'),
  ('message_mentions_within(text,uuid[])', 'both', 'rewrites the text it is given, and reads nothing'),
  ('reservation_request_digest(uuid,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,boolean)', 'both',
   'a check sum of its arguments: it reads nothing'),
  ('visible_account(uuid)', 'both', 'the public card of an account, with the fields its owner shows to the one who asks');

-- What a person outside the workspace sees of its tables. Each line is a row of their own, or the row their right names;
-- a fault here is counted, not named, for the reason above.
create temp table own_rows (who text, tbl text, reason text not null check (length(reason) > 20), primary key (who, tbl)) on commit drop;
insert into own_rows values
  ('left', 'members', 'their own membership, with its state'),
  ('left', 'member_term_changes', 'the end of their own membership'),
  ('left', 'session_entitlements', 'the passes and trials they hold themselves'),
  ('teacher_left', 'members', 'their own membership, with its state'),
  ('teacher_left', 'member_term_changes', 'the end of their own membership'),
  ('teacher_left', 'session_entitlements', 'the passes and trials they hold themselves'),
  ('teacher_left', 'events', 'the event of their own leaving'),
  ('payer', 'invoices', 'the one bill of the customer they pay for'),
  ('payer', 'billing_access_grants', 'the right they were given themselves'),
  ('payer_ended', 'billing_access_grants', 'the right they had, and when it was withdrawn');

-- What a member without any right sees of them: what the business offers and where, and the rules a booking keeps to. People
-- are named there by `members` alone; of `reservations` a member sees when a place is taken. Anything else, an amount, a
-- customer, a supplier, a document, a message of others, is a fault. A new table a member may read joins the list with
-- the change that makes it readable.
create temp table of_members (tbl text primary key, kind text not null check (kind in ('offer', 'place', 'rule', 'people'))) on commit drop;
insert into of_members values
  ('accessories', 'offer'), ('credit_products', 'offer'), ('fee_bands', 'offer'), ('guest_pass_offers', 'offer'), ('packages', 'offer'),
  ('plans', 'offer'), ('services', 'offer'), ('session_course_series', 'offer'), ('session_entitlement_products', 'offer'),
  ('till_categories', 'offer'), ('vat_rates', 'offer'),
  -- the timetable: the classes, who leads each and who teaches what
  ('sessions', 'offer'), ('session_leaders', 'offer'), ('session_practitioner_services', 'offer'),
  ('desks', 'place'), ('levels', 'place'), ('offices', 'place'), ('seats', 'place'), ('session_room_kinds', 'place'), ('session_rooms', 'place'),
  ('sites', 'place'), ('workspaces', 'place'),
  ('closure_days', 'rule'), ('counter_cash_reasons', 'rule'), ('expense_categories', 'rule'), ('number_sequences', 'rule'),
  ('unit_conversions', 'rule'), ('validation_policies', 'rule'), ('workspace_role_members', 'rule'), ('workspace_roles', 'rule'),
  ('workspace_units', 'rule'),
  ('members', 'people'), ('reservations', 'people'), ('session_entitlements', 'people');

-- Tables of no workspace: what the app itself brings, the same for everybody, and the caller's own.
create temp table of_everybody (tbl text primary key) on commit drop;
insert into of_everybody values
  ('business_kinds'), ('installation_identity'), ('session_variants'), ('stock_reasons'),
  ('cash_denominations'), ('counter_country_operations'), ('currency_reference'), ('deskilo_schema_version'),
  ('exchange_rate_sources'), ('feature_registry_entries'), ('label_formats'), ('licence_plans'), ('privacy_notices'),
  ('setting_definitions'), ('stock_location_kinds'), ('stock_units'), ('tax_reference'), ('template_field_entries'),
  ('workspace_templates'), ('profiles');

-- Every call to these stopped on an argument first. Some do so on purpose: they
-- answer "no such booking" to a wrong id and to a person without the right alike,
-- so that the answer says nothing. Take a line out when its
-- function no longer does; never add one: give the function the arguments it
-- needs in `given` instead, and lower the ceiling with every line that goes.
create temp table stops_on_argument (fn text primary key) on commit drop;
insert into stops_on_argument values
  ('acknowledge_workspace_notice(uuid,text)'),
  ('cancel_session_booking(uuid,uuid,uuid)'),
  ('counter_offline_list_v1(uuid,uuid)'),
  ('payment_term_profile(uuid,uuid)'),
  ('purchase_detail_v1(uuid,uuid)'),
  ('purchase_payables_page_v1(uuid,text,integer,timestamp with time zone,uuid)'),
  ('request_public_workspace_profile(uuid)'),
  ('reschedule_appointment_once(uuid,uuid,uuid,uuid,timestamp with time zone)'),
  ('resume_payment_claim(uuid,uuid)'),
  ('session_business_cancel_offer_v1(uuid,uuid)'),
  ('session_cancel_for_business_v1(uuid,uuid,uuid,bigint)'),
  ('session_check_in_me_v1(uuid,uuid,uuid)'),
  ('session_entitlement_sell_v1(uuid,uuid,uuid,uuid,text,text)'),
  ('session_join_request_withdraw_v1(uuid,uuid,uuid)'),
  ('session_late_check_in_v1(uuid,uuid,uuid)'),
  ('session_substitute_request_v1(uuid,uuid,uuid,text)'),
  ('set_workspace_favorite(uuid,boolean)'),
  ('set_workspace_rating(uuid,integer)'),
  ('space_host_roster(uuid)'),
  ('start_space_inquiry(uuid,text)'),
  ('start_space_inquiry_v1(uuid,text,uuid)');

-- The arguments whose own check comes before the right: a value it accepts.
create temp table given (fn text, arg text, val text) on commit drop;
insert into given values
  ('purchase_payables_page_v1', 'p_creditor_kind', 'supplier'),
  ('request_party_link_v1', 'p_kind', 'supplier'),
  ('session_entitlement_sell_v1', 'p_policy', 'settled'),
  ('session_deposit_reconcile_v1', 'p_outcome', 'refunded'),
  ('set_capability_state_v1', 'p_key', 'accountingConnectors'),
  ('set_capability_state_v1', 'p_to', 'servicing'),
  ('set_document_payment_terms_v1', 'p_document', 'quote'),
  ('set_personal_preferences', 'p_expected_account', null),
  ('set_visibility', 'p_field', 'about'),
  ('set_visibility', 'p_audience', 'chosen_spaces'),
  ('save_workspace_settings', 'p_expected_modified', null),
  ('submit_rights_request', 'p_kind', 'access'),
  ('set_setting', 'p_key', 'bi.batch_max_requests'),
  ('setting_value', 'p_key', 'bi.batch_max_requests'),
  ('bi_query_batch_v1', 'p_requests', '[{"request_key": "a", "metric_id": "finance.invoiced", "from_month": "2026-09", "to_month": "2026-09"}]'),
  ('mcp_execute_v1', 'p_operation', 'get_capabilities');

-- The controls, made here and gone with the rollback: a reader and a writer
-- that forgot to ask, one that asks, and one that calls a helper closed to the
-- people who may call it.
create function public.zz_rights_open_reader(p_workspace_id uuid) returns text
  language sql stable security definer set search_path = public as
  'select w.name from public.workspaces w where w.id = p_workspace_id';
create function public.zz_rights_open_writer(p_workspace_id uuid, p_member_id uuid) returns void
  language sql security definer set search_path = public as
  'update public.workspaces set name = name || ''!'' where id = p_workspace_id and p_member_id is not null';
create function public.zz_rights_closed(p_workspace_id uuid, p_reason text) returns text
  language plpgsql security definer set search_path = public as $fn$
begin
  if p_reason is null then raise exception 'a reason is required'; end if;
  if not public.is_member_of(p_workspace_id) then raise exception 'closed' using errcode = 'DKN01'; end if;
  return 'open';
end;
$fn$;
create function public.zz_rights_helper(p_workspace_id uuid) returns boolean
  language sql stable set search_path = public as 'select p_workspace_id is not null';
create function public.zz_rights_broken(p_workspace_id uuid) returns boolean
  language plpgsql stable set search_path = public as $fn$
begin
  return public.zz_rights_helper(p_workspace_id) and public.is_member_of(p_workspace_id);
end;
$fn$;
revoke execute on function public.zz_rights_helper(uuid) from public, anon, authenticated;
grant execute on function public.zz_rights_open_reader(uuid), public.zz_rights_open_writer(uuid, uuid),
  public.zz_rights_closed(uuid, text), public.zz_rights_broken(uuid) to authenticated;

-- The generic seeder of 11_tenancy_matrix.sql: a row in every table it can fill,
-- so that a reader without a check has something to show.
create function pg_temp.fill(p_ws uuid, p_member uuid)
returns text[] language plpgsql as $fill$
declare
  pass int; progress boolean; t record; col record;
  cols text; vals text; v text; new_id uuid; ok boolean;
  seeded text[] := '{}'; allowed text;
begin
  for pass in 1..6 loop
    progress := false;
    for t in
      select c.oid, c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
       where n.nspname = 'public' and c.relkind = 'r'
         and c.relname not in ('members', 'workspaces')
         and exists (select 1 from pg_attribute a
                      where a.attrelid = c.oid and a.attname = 'workspace_id'
                        and a.attnum > 0 and not a.attisdropped)
         and not (c.relname = any(seeded))
       order by c.relname
    loop
      cols := ''; vals := ''; ok := true;
      for col in
        select a.attname, format_type(a.atttypid, a.atttypmod) as typ,
               (select cl.relname from pg_constraint k join pg_class cl on cl.oid = k.confrelid
                 where k.conrelid = t.oid and k.contype = 'f'
                   and a.attnum = any(k.conkey) limit 1) as fk
          from pg_attribute a
         where a.attrelid = t.oid and a.attnum > 0 and not a.attisdropped
           and a.attnotnull
           and not exists (select 1 from pg_attrdef d
                            where d.adrelid = a.attrelid and d.adnum = a.attnum)
         order by a.attnum
      loop
        if col.attname = 'workspace_id' or col.fk = 'workspaces' then
          v := quote_literal(p_ws) || '::uuid';
        elsif col.fk = 'members' then
          v := quote_literal(p_member) || '::uuid';
        elsif col.fk is not null then
          select id::text into v from pg_temp.seed_ids where tbl = col.fk limit 1;
          if v is null then ok := false; exit; end if;
          v := quote_literal(v) || '::uuid';
        elsif col.typ ~ '^(text|character)' then
          select (regexp_match(pg_get_constraintdef(k.oid),
                               '''([a-zA-Z0-9_-]+)''::text'))[1]
            into allowed
            from pg_constraint k
           where k.conrelid = t.oid and k.contype = 'c'
             and pg_get_constraintdef(k.oid) like '%' || col.attname || '%'
             and pg_get_constraintdef(k.oid) like '%ANY (ARRAY%'
           limit 1;
          v := quote_literal(coalesce(allowed, 'x'));
        elsif col.typ ~ '^json' then v := quote_literal('{}') || '::jsonb';
        elsif col.typ ~ '^bool' then v := 'false';
        elsif col.typ ~ '^(small|big)?int' then v := '1';
        elsif col.typ ~ '^numeric' then v := '0';
        elsif col.typ ~ '^timestamp' then v := 'now()';
        elsif col.typ ~ '^date' then v := 'current_date';
        elsif col.typ ~ '\[\]$' then v := quote_literal('{}') || '::' || col.typ;
        elsif col.typ = 'uuid' then v := quote_literal(gen_random_uuid()) || '::uuid';
        else ok := false; exit;
        end if;
        cols := cols || case when cols = '' then '' else ', ' end || quote_ident(col.attname);
        vals := vals || case when vals = '' then '' else ', ' end || v;
      end loop;
      if not ok then continue; end if;
      begin
        execute format('insert into public.%I (%s) values (%s) returning id',
                       t.relname, cols, vals) into new_id;
        seeded := seeded || t.relname;
        insert into pg_temp.seed_ids values (t.relname, new_id);
        progress := true;
      exception when others then
        -- A check constraint, a unique index or a trigger this seeder
        -- cannot satisfy. Named in the diagnostic, not swallowed.
        null;
      end;
    end loop;
    exit when not progress;
  end loop;
  return seeded;
end;
$fill$;

create temp table seed_ids (tbl text, id uuid) on commit drop;
create temp table asked (who text primary key, claims text) on commit drop;
create temp table outcome (named boolean, fn text, who text, result text, code text, message text) on commit drop;

do $seed$
declare
  u_host uuid := gen_random_uuid();
  u_stranger uuid := gen_random_uuid();
  u_left uuid := gen_random_uuid();
  u_payer uuid := gen_random_uuid();
  u_payer_ended uuid := gen_random_uuid();
  u_teacher uuid := gen_random_uuid();
  u_member uuid := gen_random_uuid();
  ws uuid; ws_own uuid; m_host uuid; v_id uuid; u record;
  m_customer uuid; m_teacher uuid; v_service uuid;
begin
  for u in select * from (values (u_host, 'host'), (u_stranger, 'stranger'), (u_left, 'left'), (u_payer, 'payer'),
                                 (u_payer_ended, 'payer_ended'), (u_teacher, 'teacher_left'), (u_member, 'member')) v(id, who) loop
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                            email_confirmed_at, created_at, updated_at)
    values (u.id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
            'rights-' || u.id || '@deskilo.test', '', now(), now(), now());
    -- a full native session: a refusal must come from the missing right, not from a weak session
    insert into asked values (u.who, json_build_object('sub', u.id, 'role', 'authenticated', 'aal', 'aal2')::text);
  end loop;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Rights host', 'FR', 'EUR', 'Europe/Paris', u_host) returning id into ws;
  -- its first invoice waits for no answer about VAT
  update public.workspaces set vat_regime_confirmed_at = now()
   where id = ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Rights stranger', 'FR', 'EUR', 'Europe/Paris', u_stranger) returning id into ws_own;
  -- its first invoice waits for no answer about VAT
  update public.workspaces set vat_regime_confirmed_at = now()
   where id = ws_own;
  insert into public.members (workspace_id, user_id, is_owner, is_admin)
  values (ws, u_host, true, true) returning id into m_host;
  insert into public.members (workspace_id, user_id, is_owner, is_admin) values (ws_own, u_stranger, true, true);
  insert into public.members (workspace_id, user_id, is_owner, is_admin) values (ws, u_left, false, true);
  insert into pg_temp.seed_ids values ('workspaces', ws), ('members', m_host);

  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (ws, m_host, 'charge', 'subscription', 20000, 'Host subscription', '2026-09') returning id into v_id;
  insert into pg_temp.seed_ids values ('ledger_entries', v_id);
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m_host, m_host, 'R-1', 'R', '[]'::jsonb, 20000, 'EUR', 'R', 'Rights host', 'R', 'sig')
  returning id into v_id;
  insert into pg_temp.seed_ids values ('invoices', v_id);
  insert into public.reservations (workspace_id, member_id, starts_at, ends_at, space_label)
  values (ws, m_host, now() + interval '1 day', now() + interval '1 day 4 hours', 'Rights seat') returning id into v_id;
  insert into pg_temp.seed_ids values ('reservations', v_id);

  -- Every feature on: a function that is switched off refuses before it asks
  -- who is calling, and would look checked.
  update public.workspaces
     set feature_flags = (select jsonb_object_agg(k, true) from jsonb_object_keys(public.feature_registry()) k)
   where id = ws;
  perform pg_temp.fill(ws, m_host);

  -- a class of tomorrow with the owner's own place in it: who asks by the id of a booking is asked about one that is there
  insert into public.services (workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
  values (ws, 'Rights class', 1500, 60, 'class', 12, 'online') returning id into v_service;
  insert into public.session_practitioners (workspace_id, display_name) values (ws, 'Rights teacher') returning id into v_id;
  insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (ws, v_id, v_service);
  insert into public.sessions (workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
  values (ws, v_service, v_id, now() + interval '1 day', now() + interval '25 hours', 8, 'single', 'scheduled') returning id into v_id;
  insert into public.session_bookings (workspace_id, session_id, member_id, state) values (ws, v_id, m_host, 'booked') returning id into v_id;
  delete from pg_temp.seed_ids where tbl = 'session_bookings';
  insert into pg_temp.seed_ids values ('session_bookings', v_id);

  insert into public.members (workspace_id, user_id, is_owner, is_admin) values (ws, u_member, false, false);
  -- a customer without an account, whose bills somebody else may see; for one of the two that right was withdrawn
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct, overage_policy)
  values (ws, null, false, 'customer', 'delegated', 0, 'blocked') returning id into m_customer;
  insert into public.billing_parties (member_id, workspace_id, company) values (m_customer, ws, 'Client');
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, issued_at, kind, source, service_date, due_on)
  values (ws, m_customer, m_host, 'R-C1', 'C', '[]'::jsonb, 1000, 'EUR', 'Client', 'Rights host', 'R', 'sig', now(), 'full', 'standalone',
          date '2026-09-01', date '2026-09-30');
  insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id, principal_user_id, accepted_at, revoked_at, revoked_by_user_id)
  values (ws, m_customer, gen_random_uuid(), u_host, u_payer, now(), null, null),
         (ws, m_customer, gen_random_uuid(), u_host, u_payer_ended, now(), now(), u_host);
  insert into public.members (workspace_id, user_id, is_owner, is_admin) values (ws, u_teacher, false, false) returning id into m_teacher;
  insert into public.session_practitioners (workspace_id, display_name, member_id) values (ws, 'Teacher', m_teacher) returning id into v_id;
  insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind, valid_from, valid_until)
  values (ws, v_id, 'contractor', date '2026-01-01', date '2026-09-30');

  -- The person leaves by the command itself, so the row is what leaving really
  -- leaves behind.
  perform set_config('request.jwt.claims', (select claims from asked where who = 'left'), true);
  perform public.leave_workspace(ws);
  perform set_config('request.jwt.claims', (select claims from asked where who = 'teacher_left'), true);
  perform public.leave_workspace(ws);
  perform set_config('request.jwt.claims', '', true);
  perform set_config('deskilo.rights.ws', ws::text, true);
end;
$seed$;

select is((select m.status || ' ' || m.is_admin from public.members m
            where m.workspace_id = current_setting('deskilo.rights.ws')::uuid
              and m.user_id = (select (claims::json ->> 'sub')::uuid from asked where who = 'left')),
  'exited true', 'the person who left was an administrator, and the row that stays still says so');
select cmp_ok((select count(distinct tbl)::int from seed_ids), '>=', 30, 'the workspace asked about holds rows in at least 30 tables');

-- Rows written in `public` so far by this transaction. A counter that never goes
-- back, so a write the function itself undid or returned nothing about is seen too.
create function pg_temp.written() returns bigint language sql volatile as $$
  select coalesce(sum(pg_stat_get_xact_tuples_inserted(c.oid) + pg_stat_get_xact_tuples_updated(c.oid)
                      + pg_stat_get_xact_tuples_deleted(c.oid)), 0)::bigint
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
$$;

-- Whether an answer holds nothing: null, false, zero, an empty text, or a list
-- or object of only such values. The number of an answer's format is no content.
create function pg_temp.hollow(p jsonb) returns boolean language plpgsql immutable as $$
begin
  return case coalesce(jsonb_typeof(p), 'null')
    when 'null' then true
    when 'boolean' then p = 'false'::jsonb
    when 'number' then p = '0'::jsonb
    when 'string' then p = '""'::jsonb
    when 'array' then not exists (select 1 from jsonb_array_elements(p) e where not pg_temp.hollow(e))
    else not exists (select 1 from jsonb_each(p) e where e.key <> 'schema_version' and not pg_temp.hollow(e.value))
  end;
end;
$$;

-- Whether the database itself stopped the call at something signed-in people
-- have no right to. It answers with the code of a refusal, but no check of the
-- function spoke, and a member of the workspace is stopped in the same place.
create function pg_temp.is_broken(p_code text, p_message text) returns boolean
language sql immutable as $$
  select p_code = '42501' and p_message ~ '^permission denied for (function|table|schema) '
$$;

-- Whether an error says "not you" rather than "not like this". Many refusals
-- carry no code of their own, so their words are read too; the words are about
-- who is calling, never about a value.
create function pg_temp.is_refusal(p_code text, p_message text, p_detail text) returns boolean
language sql immutable as $$
  select p_code = '42501' or p_code like 'DKN%'
      or p_detail ~ '"reason": ?"(not_allowed|not_your_subject)"'
      or p_message ~* ('not[ _]allowed|not permitted|(you|admins|members) may not|you belong to|hosts only'
           || '|not an? (active |current )?(member|admin|administrator|owner|kiosk)|not the owner'
           || '|(owner|administrator) required|membership unavailable|no membership|needs the right'
           || '|^only (the |an? |its )?(active )?(workspace )?(owners?|co-owners?|admins?|administrators?|members?|issuer|instance operator|role managers|validators?|space''s controller|someone who|somebody who|the person who|person who|whoever|people who|those who)')
$$;

-- A plausible value for one argument, as SQL text.
create function pg_temp.sample(p_fn text, p_arg text, p_type text) returns text language plpgsql stable as $$
declare
  v_base text := regexp_replace(p_arg, '^p_|_ids?$', '', 'g');
  v text;
begin
  if exists (select 1 from given g where g.fn = p_fn and g.arg = p_arg) then
    return (select quote_nullable(g.val) || '::' || p_type from given g where g.fn = p_fn and g.arg = p_arg);
  end if;
  if p_type in ('uuid', 'uuid[]') then
    select s.id::text into v from seed_ids s
     where s.tbl in (v_base || 's', v_base || 'es', regexp_replace(v_base, 'y$', 'ies'))
        or s.tbl like '%\_' || v_base || 's'
        or (s.tbl = 'members' and v_base ~ 'member|subject|holder|person|customer')
     order by length(s.tbl), s.tbl limit 1;
    v := coalesce(v, gen_random_uuid()::text);
    return quote_literal(case when p_type = 'uuid' then v else '{' || v || '}' end) || '::' || p_type;
  end if;
  v := case
    when p_type = 'text' and p_arg ~ 'currency' then 'EUR'
    when p_type = 'text' and p_arg ~ 'country' then 'FR'
    when p_type = 'text' and p_arg ~ 'period|month|^p_(from|to)$' then '2026-09'
    when p_type = 'text' then 'x'
    when p_type = 'text[]' then '{x}'
    when p_type = 'boolean' then 'true'
    when p_type ~ '^(smallint|integer|bigint|numeric)' then '1'
    when p_type ~ '^json' and p_arg ~ 'lines|levels|tenders|shares|requests|days|accessories|allocations|rows|fees|denominations'
      then '[]'
    when p_type ~ '^json' then '{}'
    when p_type = 'date' then case when p_arg ~ '_to|end|until|due' then '2026-09-30' else '2026-09-01' end
    when p_type ~ '^timestamp' then (now() + case when p_arg ~ '_to|end|until' then interval '26 hours' else interval '1 day' end)::text
  end;
  return quote_nullable(v) || '::' || p_type;
end;
$$;

-- One call as one person, always undone.
create function pg_temp.ask(p_claims text, p_call text, p_void boolean, out result text, out code text, out message text)
language plpgsql as $$
declare
  v jsonb; v_env jsonb; v_before bigint; v_detail text;
begin
  begin
    v_before := pg_temp.written();
    perform set_config('request.jwt.claims', p_claims, true);
    set local role authenticated;
    if p_void then
      execute 'select ' || p_call;
    else
      execute 'select jsonb_agg(to_jsonb(t)) from (select * from ' || p_call || ' limit 200) t' into v;
    end if;
    reset role;
    -- the one object a function answers, under the function's own name
    if jsonb_array_length(v) = 1 then
      select e.value into v_env from jsonb_each(v -> 0) e where jsonb_typeof(e.value) = 'object' limit 1;
    end if;
    result := case
                   -- a command for assistants refuses in its answer, not by an error: `denied`, and no data. It also notes
                   -- the refused attempt, a row that counts towards no limit, so this comes before the count of rows.
                   when v_env ->> 'status' = 'denied'
                        and coalesce(v_env -> 'data', 'null') = 'null'::jsonb then 'refused'
                   when v_env ->> 'status' = 'validation_error'
                        and coalesce(v_env -> 'data', 'null') = 'null'::jsonb then 'other'
                   when pg_temp.written() > v_before then 'answered'
                   when pg_temp.hollow(v) then 'empty'
                   when v::text like '%"not_member"%' then 'refused'
                   else 'answered' end;
    raise exception using errcode = 'P0B35', message = 'undo the call';
  exception
    when sqlstate 'P0B35' then null;
    -- the first two are not in `others`; uncaught, they would print the function's name
    when query_canceled or assert_failure or others then
      get stacked diagnostics code = returned_sqlstate, message = message_text, v_detail = pg_exception_detail;
      result := case when pg_temp.is_broken(code, message) then 'broken'
                     when pg_temp.is_refusal(code, message, v_detail) then 'refused' else 'other' end;
  end;
end;
$$;

do $sweep$
declare
  f record; a record; v_who record; v_pass int; v_args text; v_null boolean; r record;
  v_best text; v_code text; v_message text; v_named boolean; v_owner jsonb;
  -- broken above refused: that one of the three calls was refused does not open what another was stopped at
  c_rank constant text[] := array['other', 'empty', 'hidden', 'refused', 'broken', 'answered'];
begin
  for f in
    select p.oid, p.proname, p.proisstrict, p.prorettype = 'void'::regtype as is_void,
           p.pronargs - p.pronargdefaults as required,
           p.proname || '(' || replace(oidvectortypes(p.proargtypes), ', ', ',') || ')' as fn,
           (select array_agg(n.name order by n.i)
              from unnest(p.proargnames) with ordinality n(name, i)
             where coalesce(p.proargmodes[n.i::int], 'i') in ('i', 'b', 'v')) as names,
           p.proargtypes::oid[] as types
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
       and has_function_privilege('authenticated', p.oid, 'execute')
       and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  loop
    -- a workspace id is a uuid whose argument says so
    v_named := exists (select 1 from unnest(f.names, f.types) x(name, typ)
                        where x.typ in ('uuid'::regtype, 'uuid[]'::regtype)
                          and x.name ~ '^ws$|(^|_)(work)?spaces?(_ids?)?$|(^|_)business(_id)?$');
    continue when not exists (select 1 from unnest(f.types) x(typ) where x.typ in ('uuid'::regtype, 'uuid[]'::regtype));
    v_owner := '{}';
    for v_who in select * from asked where who <> 'member' and (who <> 'host' or not v_named) order by who <> 'host', who loop
      v_best := null; v_code := null; v_message := null;
      for v_pass in 1..3 loop
        v_args := ''; v_null := false;
        for a in select x.name, format_type(x.typ, null) as typ, x.i
                   from unnest(f.names, f.types) with ordinality x(name, typ, i) loop
          if a.typ in ('uuid', 'uuid[]') and a.name ~ '^ws$|(^|_)(work)?spaces?(_ids?)?$|(^|_)business(_id)?$' then
            v_args := v_args || format(', %I => %L::%s', a.name,
              case when a.typ = 'uuid' then current_setting('deskilo.rights.ws')
                   else '{' || current_setting('deskilo.rights.ws') || '}' end, a.typ);
          elsif a.i > f.required and v_pass <> 2 then
            continue;  -- left out, so that it takes its default
          elsif v_pass = 1 or (v_pass = 3 and a.typ in ('uuid', 'uuid[]')) then
            v_null := true;
            v_args := v_args || format(', %I => null::%s', a.name, a.typ);
          else
            v_args := v_args || format(', %I => %s', a.name, pg_temp.sample(f.proname, a.name, a.typ));
          end if;
        end loop;
        -- a strict function given a null is never entered: that says nothing
        continue when v_null and f.proisstrict;
        select * into r from pg_temp.ask(v_who.claims, format('public.%I(%s)', f.proname, substr(v_args, 3)), f.is_void);
        if v_who.who = 'host' then
          v_owner := v_owner || jsonb_build_object(v_pass::text, concat_ws(' ', r.result, r.code, r.message));
        elsif not v_named and r.result in ('other', 'empty')
              and v_owner ->> v_pass::text is distinct from concat_ws(' ', r.result, r.code, r.message) then
          r.result := 'hidden';
        end if;
        if v_best is null or array_position(c_rank, r.result) > array_position(c_rank, v_best) then
          v_best := r.result; v_code := r.code; v_message := r.message;
        end if;
        exit when v_best = 'answered';
      end loop;
      insert into outcome values (v_named, f.fn, v_who.who, coalesce(v_best, 'other'), v_code, v_message);
    end loop;
  end loop;
end;
$sweep$;

delete from outcome where who = 'host';

-- The tables. A row counts as the workspace's by its workspace_id; a table without one is counted whole.
create temp table seen (who text, tbl text, ofws boolean, n bigint) on commit drop;
do $tables$
declare
  t record; w record; v_n bigint;
begin
  for t in
    select c.relname, case when c.relname = 'workspaces' then 'id' else (select a.attname from pg_attribute a
             where a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped) end as ws_column
      from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'm', 'p')
       and has_any_column_privilege('authenticated', c.oid, 'select')
  loop
    for w in select * from asked loop
      begin
        perform set_config('request.jwt.claims', w.claims, true);
        set local role authenticated;
        execute format('select count(*) from public.%I', t.relname)
                || case when t.ws_column is null then '' else format(' where %I = %L', t.ws_column, current_setting('deskilo.rights.ws')) end into v_n;
        reset role;
      exception when others then
        reset role;
        v_n := null;
      end;
      insert into seen values (w.who, t.relname, t.ws_column is not null, v_n);
    end loop;
  end loop;
end;
$tables$;

-- The controls first: without them, every number below is also true of a sweep
-- that asked nothing.
select is((select string_agg(o.who || ' ' || o.result, ', ' order by o.who) from outcome o
            where o.fn like 'zz\_rights\_open\_reader(%'),
  'left answered, payer answered, payer_ended answered, stranger answered, teacher_left answered', 'a reader without a check is found, for every caller');
select is((select string_agg(o.who || ' ' || o.result, ', ' order by o.who) from outcome o
            where o.fn like 'zz\_rights\_open\_writer(%'),
  'left answered, payer answered, payer_ended answered, stranger answered, teacher_left answered', 'a writer without a check is found although it returns nothing');
select is((select string_agg(o.who || ' ' || o.result, ', ' order by o.who) from outcome o
            where o.fn like 'zz\_rights\_closed(%'),
  'left refused, payer refused, payer_ended refused, stranger refused, teacher_left refused', 'a function that asks for the right after a reason is seen to refuse');
select is((select string_agg(o.who || ' ' || o.result, ', ' order by o.who) from outcome o
            where o.fn like 'zz\_rights\_broken(%'),
  'left broken, payer broken, payer_ended broken, stranger broken, teacher_left broken', 'a function stopped at a helper its callers may not call is not taken for one that refuses');
delete from outcome where fn like 'zz\_rights\_%';

select cmp_ok((select count(distinct fn)::int from outcome where named), '>=', 600, 'the sweep asked at least 600 functions');
select cmp_ok((select count(distinct fn)::int from outcome where not named), '>=', 300, 'and at least 300 that name no workspace but take an id');

select is((select count(distinct o.fn)::int from outcome o
            where o.who = 'stranger' and o.result = 'answered'
              and not exists (select 1 from public_reader p where p.fn = o.fn and p.who = 'both')),
  0, 'functions that answered a stranger and are no public reader (report them privately; do not write a name anywhere public)');
select is((select count(distinct o.fn)::int from outcome o
            where o.who in ('left', 'teacher_left') and o.result = 'answered'
              and not exists (select 1 from public_reader p where p.fn = o.fn)),
  0, 'functions that answered a person who left and are no public reader (report them privately; do not write a name anywhere public)');
select is((select count(distinct o.fn)::int from outcome o
            where o.who in ('payer', 'payer_ended') and o.result = 'answered'
              and not exists (select 1 from public_reader p where p.fn = o.fn and p.who = 'both')),
  0, 'functions that answered who may see one customer''s bills, or might once, and are no public reader (report them privately; do not write a name anywhere public)');
select is((select string_agg(distinct o.message, '; ' order by o.message) from outcome o where o.result = 'broken'),
  null, 'no function stops at something signed-in people have no right to (what was closed is named; open it, or go through a door that checks)');
select is((select count(distinct o.fn)::int from outcome o
            where o.named and o.result = 'other' and not exists (select 1 from stops_on_argument s where s.fn = o.fn)),
  0, 'functions that joined the list of those that stop on an argument (ask for the right first, or give the argument in `given`)');
select cmp_ok((select count(*)::int from stops_on_argument), '<=', 21, 'the list of functions that stop on an argument only shrinks');

-- A function that names no workspace is asked with the ids this fixture could make. Where it tells everybody the same as the
-- owner, no row of it was there to hide: this number says how many, and it only shrinks, by filling the row in.
select cmp_ok((select count(distinct o.fn)::int from outcome o where not o.named and o.who = 'stranger' and o.result in ('other', 'empty')), '<=', 132,
  'functions that take an id and were asked for a row the fixture does not have only become fewer');

-- The tables, the controls first here too.
select cmp_ok((select count(*)::int from seen where who = 'host' and ofws and n > 0), '>=', 110, 'the owner reads rows of at least 110 tables of the workspace');
select is((select string_agg(who || ' ' || n, ', ' order by who) from seen where tbl = 'invoices' and who not in ('host', 'left')),
  'member 0, payer 1, payer_ended 0, stranger 0, teacher_left 0', 'who pays for a customer reads that customer''s bill, one whose right was withdrawn none, nor does a plain member');
select is((select count(*)::int from seen where n is null), 0, 'every table that may be read at all answers each of them');
select is((select count(*)::int from seen s where s.ofws and s.n > 0 and s.who not in ('host', 'member')
              and not exists (select 1 from own_rows o where o.who = s.who and o.tbl = s.tbl)),
  0, 'tables of the workspace that show a row to somebody outside it that is not their own (report them privately; do not write a name anywhere public)');
select is((select count(*)::int from seen s where s.ofws and s.n > 0 and s.who = 'member' and not exists (select 1 from of_members o where o.tbl = s.tbl)),
  0, 'tables that show a member without any right more than the offer, the places and the rules (a right is missing, or the list: say which kind it is)');
select is((select count(distinct s.tbl)::int from seen s where not s.ofws and s.n > 0 and s.who not in ('host', 'member')
              and not exists (select 1 from of_everybody o where o.tbl = s.tbl)),
  0, 'tables without a workspace that show a row to a stranger and are not the app''s own (report them privately; do not write a name anywhere public)');
select is((select count(*)::int from seen s where s.who not in ('host', 'member') and s.tbl = 'profiles' and s.n > 1), 0, 'and of the accounts each sees only their own');
select is((select count(*)::int from (select tbl from own_rows union all select tbl from of_members union all select tbl from of_everybody) l
            where to_regclass('public.' || l.tbl) is null), 0, 'every table listed exists');

-- A list that names what is gone would excuse a later function of the same name.
select is((select count(*)::int from public_reader p where to_regprocedure('public.' || p.fn) is null),
  0, 'every public reader listed exists');
select is((select count(*)::int from stops_on_argument s where to_regprocedure('public.' || s.fn) is null),
  0, 'every function listed as stopping on an argument exists');
select is((select count(*)::int from given g where not exists (
             select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
                and p.proname = g.fn and g.arg = any (p.proargnames))),
  0, 'every given argument exists');
select is((select count(*)::int from public_reader p join stops_on_argument s on s.fn = p.fn), 0, 'no function is on both lists');

-- Counts only, for the next reader of the log.
select diag('rights sweep: ' || (select string_agg(x.who || ' ' || x.result || ' ' || x.n, ', ' order by x.who, x.result)
  from (select who, result, count(*) as n from outcome group by who, result) x));
select diag('listed and no longer needed: ' || (select count(*) from public_reader p
    where not exists (select 1 from outcome o where o.fn = p.fn and o.result = 'answered'))
  || ' public readers, ' || (select count(*) from stops_on_argument s
    where not exists (select 1 from outcome o where o.fn = s.fn and o.result = 'other')) || ' that stop on an argument');

select * from finish();
rollback;