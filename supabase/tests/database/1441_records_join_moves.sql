-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Joining two records (1441), case by case: what lies ahead moves and returns, what was agreed on stops the joining. Every case
-- has two customers of its own, so that no case reads what another left.
begin;
select plan(90);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001437' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'moves-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Moves', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"billingCustomers": true, "managedProfiles": true, "sessions": true, "customRoles": true, "invoicing": true, "standaloneInvoicing": true, "clientRecords": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
do $$ declare r uuid; begin
  insert into public.workspace_roles (workspace_id, key, permissions) values (pg_temp.u(101), 'people', array['manageMembers', 'manageBillingCustomers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(202));
end $$;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency)
values (pg_temp.u(601), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, 12000, 'EUR');
-- case n: 1000 + n stays, 2000 + n goes
insert into public.members (id, workspace_id, status) select pg_temp.u(k + n), pg_temp.u(101), 'customer' from generate_series(1, 70) n, (values (1000), (2000)) x(k)
 where k + n not in (1007, 2007, 2023, 1024, 1025, 1026, 1027, 2024, 2025, 2026, 2027);
-- 7 and 23: somebody who left with a place still booked; a member stays in 7, and a customer, who books no places, in 23
insert into public.members (id, workspace_id, status) values (pg_temp.u(1007), pg_temp.u(101), 'active'), (pg_temp.u(2007), pg_temp.u(101), 'exited'), (pg_temp.u(2023), pg_temp.u(101), 'exited');
-- 24 to 27: what the one that stays has room for
insert into public.members (id, workspace_id, status, max_active_reservations, subscription_pct)
select pg_temp.u(k + n), pg_temp.u(101), case k when 1000 then 'active' else 'exited' end, case n when 25 then 1 when 26 then 2 end, case n when 27 then 0 else 100 end
  from generate_series(24, 27) n, (values (1000), (2000)) x(k);
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, country_code)
select pg_temp.u(k + n), pg_temp.u(101), 'Ines', 'Case ' || n, 'FR' from generate_series(1, 70) n, (values (1000), (2000)) x(k);

-- A row of [p_table] with [p_row]; a column that must have a value and is not named gets a plain one of its type. Keys and
-- triggers rest meanwhile: a case needs the row the joining reads, not the products and rooms around it.
create function pg_temp.fill(p_table text, p_row jsonb, p_moves boolean default false) returns uuid language plpgsql as $$
declare v jsonb := '{}'; a record; v_there boolean; begin
  for a in select x.attname as n, x.atttypid::regtype::text as t from pg_attribute x
            where x.attrelid = ('public.' || p_table)::regclass and x.attnum > 0 and not x.attisdropped and x.attgenerated = ''
              and x.attnotnull and not x.atthasdef and x.attidentity = '' loop
    v := v || jsonb_build_object(a.n, case when a.n = 'workspace_id' then to_jsonb(pg_temp.u(101)) when a.n = 'currency' then to_jsonb('EUR'::text) when a.t = 'uuid' then to_jsonb(gen_random_uuid())
           when a.t in ('integer', 'bigint', 'numeric', 'smallint', 'double precision') then to_jsonb(1) when a.t = 'date' then to_jsonb(public.workspace_today(pg_temp.u(101)))
           when a.t = 'timestamp with time zone' then to_jsonb(now()) when a.t = 'jsonb' then '{}'::jsonb when a.t = 'boolean' then to_jsonb(false) when a.t like '%range' then to_jsonb('empty'::text) else to_jsonb(coalesce(
           -- the first of the values the column allows
           (select (regexp_match(pg_get_constraintdef(k.oid), '''([^'']+)''::text'))[1] from pg_constraint k join pg_attribute y on y.attrelid = k.conrelid and y.attname = a.n
             where k.contype = 'c' and k.conrelid = ('public.' || p_table)::regclass and k.conkey = array[y.attnum] and pg_get_constraintdef(k.oid) ~ 'ANY \(ARRAY' limit 1), 'x')) end);
  end loop;
  v := v || (select jsonb_build_object('workspace_id', m.workspace_id, 'company_id', m.company_id, 'site_id', m.site_id) from public.members m where m.id = pg_temp.u(201)) || p_row;
  if not v ? 'id' then v := v || jsonb_build_object('id', gen_random_uuid()); end if;
  set local session_replication_role = replica;
  execute format('insert into public.%1$I (%2$s) select %2$s from jsonb_populate_record(null::public.%1$I, $1)', p_table,
                 (select string_agg(quote_ident(k), ', ') from jsonb_object_keys(v) k
                   where exists (select 1 from pg_attribute where attrelid = ('public.' || p_table)::regclass and attname = k))) using v;
  -- a row that moves is held against its keys again: what it names has to be there, in a plain row of its own
  for a in select k.confrelid::regclass::text as t, (select jsonb_object_agg(r.attname, v -> c.attname) from unnest(k.conkey, k.confkey) x(c, r)
                    join pg_attribute c on c.attrelid = k.conrelid and c.attnum = x.c join pg_attribute r on r.attrelid = k.confrelid and r.attnum = x.r) as named
             from pg_constraint k where k.contype = 'f' and p_moves and k.conrelid = ('public.' || p_table)::regclass
              and k.confrelid::regclass::text not in ('members', 'workspaces', 'auth.users') loop
    if a.named ? 'id' and a.named ->> 'id' is not null then
      execute format('select exists (select 1 from %s where id = $1)', a.t) into v_there using (a.named ->> 'id')::uuid;
      if not v_there then perform pg_temp.fill(a.t, a.named); end if;
    end if;
  end loop;
  set local session_replication_role = origin;
  return (v ->> 'id')::uuid;
end $$;
create function pg_temp.q(n int, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb; v_detail text; begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u(n)::text, true);
  execute p_sql into v; return v;
exception when others then get stacked diagnostics v_detail = pg_exception_detail;
  return jsonb_build_object('code', sqlstate, 'detail', v_detail, 'said', sqlerrm);
end $$;
create function pg_temp.look(n int, p_as int default 1) returns jsonb language sql as $$
  select coalesce(j -> 'one_stays', j) from pg_temp.q(p_as, format('select public.records_join_preview_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.u(1000 + n), pg_temp.u(2000 + n))) j;
$$;
create function pg_temp.why(n int, p_as int default 1) returns text language sql as $$
  select coalesce(j ->> 'said', (select string_agg(x, ',') from jsonb_array_elements_text(j -> 'refused') x), '') from pg_temp.look(n, p_as) j;
$$;
create function pg_temp.joins(n int) returns jsonb language sql as $$
  select pg_temp.q(1, format('select public.records_join_v1(%L, %L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(1000 + n), pg_temp.u(2000 + n), pg_temp.look(n) ->> 'revision', gen_random_uuid()));
$$;
create function pg_temp.back(n int) returns jsonb language sql as $$
  select pg_temp.q(1, format('select public.records_separate_v1(%L, %L, %L)', pg_temp.u(101), (select id from public.record_joinings where goes_id = pg_temp.u(2000 + n) and separated_at is null), gen_random_uuid()));
$$;
-- Whose the row of case n is: stays, goes or somebody else's.
create function pg_temp.whose(p_table text, p_column text, p_id uuid) returns text language plpgsql as $$
declare v uuid; begin
  execute format('select %I from public.%I where id = $1', p_column, p_table) into v using p_id;
  return case substr(v::text, 33, 1) when '1' then 'stays' when '2' then 'goes' else v::text end;
end $$;

-- ── what moves, and returns when the two are separated ──
create temp table rows_ahead (n int, kind text, t text, c text, id uuid);
do $$ declare g uuid; s uuid; e uuid; begin
  -- a class ahead, and one that was attended
  s := pg_temp.fill('sessions', jsonb_build_object('starts_at', now() + interval '3 days', 'ends_at', now() + interval '3 days 1 hour'));
  insert into rows_ahead values (1, 'bookings', 'session_bookings', 'member_id', pg_temp.fill('session_bookings', jsonb_build_object('session_id', s, 'member_id', pg_temp.u(2001), 'state', 'booked')));
  s := pg_temp.fill('sessions', jsonb_build_object('starts_at', now() - interval '3 days', 'ends_at', now() - interval '71 hours'));
  insert into rows_ahead values (101, 'past', 'session_bookings', 'member_id', pg_temp.fill('session_bookings', jsonb_build_object('session_id', s, 'member_id', pg_temp.u(2001), 'state', 'booked')));
  -- a course with a class ahead
  s := pg_temp.fill('sessions', jsonb_build_object('starts_at', now() + interval '4 days', 'ends_at', now() + interval '4 days 1 hour'));
  e := pg_temp.fill('session_enrolments', jsonb_build_object('member_id', pg_temp.u(2002), 'state', 'active'), true);
  insert into rows_ahead values (2, 'courses', 'session_enrolments', 'member_id', e);
  perform pg_temp.fill('session_bookings', jsonb_build_object('session_id', s, 'member_id', pg_temp.u(2002), 'state', 'booked', 'enrolment_id', e));
  -- a pass half used, one that is used up
  insert into rows_ahead values (3, 'passes', 'session_entitlements', 'member_id', pg_temp.fill('session_entitlements', jsonb_build_object('member_id', pg_temp.u(2003), 'product_id', pg_temp.u(601), 'state', 'active', 'source_kind', 'grant', 'granted_by_member_id', pg_temp.u(201), 'grant_reason', 'gift', 'sessions_left', 5, 'product', jsonb_build_object('sessions', 10)), true)),
    (103, 'past', 'session_entitlements', 'member_id', pg_temp.fill('session_entitlements', jsonb_build_object('member_id', pg_temp.u(2003), 'state', 'active', 'source_kind', 'grant', 'granted_by_member_id', pg_temp.u(201), 'grant_reason', 'gift', 'sessions_left', 0)));
  perform pg_temp.fill('session_entitlement_uses', jsonb_build_object('entitlement_id', (select id from rows_ahead where n = 3), 'reservation_id', gen_random_uuid(), 'created_datetime', now() - interval '9 days'));
  insert into rows_ahead values (4, 'subscriptions', 'session_subscriptions', 'member_id', pg_temp.fill('session_subscriptions', jsonb_build_object('member_id', pg_temp.u(2004), 'opened_by_member_id', pg_temp.u(201), 'product_id', pg_temp.u(601), 'state', 'active'), true));
  insert into rows_ahead values (5, 'addresses', 'customer_addresses', 'member_id', pg_temp.fill('customer_addresses', jsonb_build_object('member_id', pg_temp.u(2005), 'street', '1 rue Haute', 'postal_code', '69001')));
  insert into rows_ahead values (6, 'item_codes', 'customer_item_codes', 'customer_id', pg_temp.fill('customer_item_codes', jsonb_build_object('customer_id', pg_temp.u(2006), 'code', 'A-1'), true));
  -- a place booked ahead with nothing agreed on it
  insert into rows_ahead values (7, 'places', 'reservations', 'member_id', pg_temp.fill('reservations', jsonb_build_object('member_id', pg_temp.u(2007), 'status', 'reserved', 'seat_id', gen_random_uuid(), 'starts_at', now() + interval '2 days', 'ends_at', now() + interval '2 days 3 hours'), true));
end $$;
select is(pg_temp.why(r.n), '', r.kind || ': nothing stands against it') from rows_ahead r where r.n < 100 order by r.n;
select is(pg_temp.look(r.n) -> 'moves' ->> r.kind, '1', r.kind || ': the preview counts it') from rows_ahead r where r.n < 100 order by r.n;
select is(pg_temp.joins(r.n) ->> 'said', null, r.kind || ': joined') from rows_ahead r where r.n < 100 order by r.n;
select is(pg_temp.whose(r.t, r.c, r.id), case when r.n > 100 then 'goes' else 'stays' end, r.kind || ' of ' || r.t || ': whose it is afterwards') from rows_ahead r order by r.n;
select is((select sessions_left from public.session_entitlements where id = (select id from rows_ahead where n = 3)), 5, 'the pass keeps what is left of it');
-- used since: a pass, and a place that was charged
do $$ begin
  perform pg_temp.fill('session_entitlement_uses', jsonb_build_object('entitlement_id', (select id from rows_ahead where n = 3), 'reservation_id', gen_random_uuid(), 'created_datetime', now()));
  perform pg_temp.fill('reservation_charges', jsonb_build_object('member_id', pg_temp.u(1007), 'period', '2026-01', 'unit', 'hour', 'reservation_id', (select id from rows_ahead where n = 7)));
end $$;
select is(pg_temp.back(3) ->> 'code', 'DKU24', 'a pass used since is not taken back');
select is(pg_temp.back(7) ->> 'code', 'DKU24', 'nor a place that was charged since');
select is(pg_temp.back(r.n) ->> 'said', null, r.kind || ': separated') from rows_ahead r where r.n in (1, 5) order by r.n;
select is(pg_temp.whose(r.t, r.c, r.id), 'goes', r.kind || ': returned') from rows_ahead r where r.n in (1, 5) order by r.n;

-- ── what stops it ──
create temp table stops (n int, reason text, said text);
do $$ declare s uuid; r uuid; begin
  s := pg_temp.fill('sessions', jsonb_build_object('starts_at', now() + interval '3 days', 'ends_at', now() + interval '3 days 1 hour'));
  perform pg_temp.fill('session_bookings', jsonb_build_object('session_id', s, 'member_id', pg_temp.u(k + 11), 'state', 'booked')) from (values (1000), (2000)) x(k);
  r := pg_temp.fill('client_records', jsonb_build_object('member_id', pg_temp.u(1012), 'purpose', 'x', 'author_member_id', pg_temp.u(201), 'state', 'active'));
  perform pg_temp.fill('client_record_holds', jsonb_build_object('record_id', r));
  perform pg_temp.fill('client_records', jsonb_build_object('member_id', pg_temp.u(2013), 'purpose', 'x', 'author_member_id', pg_temp.u(201), 'state', 'active'));
  update public.billing_parties set legal_id = case when member_id = pg_temp.u(1014) then '111111111' else '222222222' end where member_id in (pg_temp.u(1014), pg_temp.u(2014));
  perform pg_temp.fill('billing_party_links', jsonb_build_object('member_id', pg_temp.u(k + 15), 'state', 'confirmed', 'decided_at', now())) from (values (1000), (2000)) x(k);
  perform pg_temp.fill('member_employment', jsonb_build_object('member_id', pg_temp.u(1016)));
  perform pg_temp.fill('session_practitioners', jsonb_build_object('member_id', pg_temp.u(1017)));
  r := pg_temp.fill('reservations', jsonb_build_object('member_id', pg_temp.u(2018), 'status', 'reserved', 'seat_id', gen_random_uuid(), 'starts_at', now() + interval '2 days', 'ends_at', now() + interval '2 days 3 hours'));
  perform pg_temp.fill('reservation_charges', jsonb_build_object('member_id', pg_temp.u(2018), 'period', '2026-01', 'unit', 'hour', 'reservation_id', r, 'invoice_id', gen_random_uuid()));
  perform pg_temp.fill('reservations', jsonb_build_object('member_id', pg_temp.u(2019), 'status', 'reserved', 'rented', true, 'seat_id', gen_random_uuid(), 'starts_at', now() + interval '2 days', 'ends_at', now() + interval '2 days 3 hours'));
  perform pg_temp.fill('reservations', jsonb_build_object('member_id', pg_temp.u(2020), 'status', 'checked_in', 'seat_id', gen_random_uuid(), 'starts_at', now() - interval '1 hour', 'ends_at', now() + interval '3 hours'));
  perform pg_temp.fill('reservations', jsonb_build_object('member_id', pg_temp.u(2023), 'status', 'reserved', 'seat_id', gen_random_uuid(), 'starts_at', now() + interval '2 days', 'ends_at', now() + interval '2 days 3 hours'));
  perform pg_temp.fill('customer_quotes', jsonb_build_object('subject_member_id', pg_temp.u(2021), 'status', 'sent', 'reference', 'Q-1'));
  perform pg_temp.fill('customer_orders', jsonb_build_object('subject_member_id', pg_temp.u(2022), 'status', 'confirmed', 'reference', 'O-1', 'confirmed_at', now(), 'revision', 1, 'current_revision', 1));
end $$;
insert into stops values (11, 'both_booked', 'a class both have booked'), (12, 'legal_hold', 'a client record that is held'), (14, 'legal_id', 'different registration numbers'),
  (15, 'both_linked', 'each linked to another business'), (16, 'works_here', 'one of them works here'), (17, 'teaches', 'one of them teaches'),
  (18, 'place_booked', 'a place booked ahead with an invoice on it'), (19, 'place_booked', 'a rented place'), (20, 'place_booked', 'a place that is in use'),
  (21, 'quote_open', 'a quote that was sent'), (22, 'order_open', 'an order that was confirmed'),
  (23, 'place_booked', 'a place where the one that stays is a customer, who books none');
select is(pg_temp.why(s.n), s.reason, s.said || ' stops it, and nothing else does') from stops s order by s.n;
select is(pg_temp.why(13, 2), 'client_record', 'a client record the one who joins does not read');
select is(pg_temp.joins(11) ->> 'code', 'DKU22', 'the joining refuses what the preview refuses');
-- ── what the one that stays has room for ──
-- 24 has a booking at the same time, 25 as many as they may, 26 one less than that, 27 no half-days
create temp table room (n int, id uuid);
do $$ declare d timestamptz := date_trunc('week', now()) + interval '8 days 9 hours'; k int; begin
  for k in 24..27 loop
    insert into room values (k, pg_temp.fill('reservations', jsonb_build_object('member_id', pg_temp.u(2000 + k), 'status', 'reserved', 'seat_id', gen_random_uuid(), 'starts_at', d, 'ends_at', d + interval '3 hours'), true));
    if k < 27 then
      perform pg_temp.fill('reservations', jsonb_build_object('member_id', pg_temp.u(1000 + k), 'status', 'reserved', 'seat_id', gen_random_uuid(),
        'starts_at', d + case when k = 24 then interval '1 hour' else interval '1 day' end, 'ends_at', d + case when k = 24 then interval '2 hours' else interval '27 hours' end), true);
    end if;
  end loop;
end $$;
select is(pg_temp.why(24), 'place_booked', 'a booking at the same time as one of the member who stays');
select is(pg_temp.why(25), 'place_booked', 'one booking more than they may have');
select is(pg_temp.why(27), 'place_booked', 'more half-days than they have');
select is(pg_temp.why(26), '', 'the last booking they may have fits');
select is(pg_temp.whose('reservations', 'member_id', (select id from room where n = 26)), 'goes', 'and the preview leaves it where it is');
select is(pg_temp.joins(25) ->> 'code', 'DKU22', 'the joining refuses what does not fit');
select is(pg_temp.joins(26) ->> 'said', null, 'and does what fits');
select is(pg_temp.whose('reservations', 'member_id', (select id from room where n = 26)), 'stays', 'the booking moved');
do $$ begin perform pg_temp.fill('session_entitlement_uses', jsonb_build_object('entitlement_id', gen_random_uuid(), 'reservation_id', (select id from room where n = 26))); end $$;
select is(pg_temp.back(26) ->> 'code', 'DKU24', 'a booking paid with a half-day pass since is not taken back');
-- ── every other reason of the list, a column at a time ──
-- [side] says which of the two records carries the row; the table and column are those of the list
create temp table each_one (n int, t text, c text, side text, reason text);
insert into each_one values
  (28, 'session_practitioner_accounts', 'member_id', 'stays', 'teaches'), (29, 'session_practitioner_engagement_members', 'member_id', 'goes', 'teaches'),
  (30, 'session_practitioner_billing_customers', 'member_id', 'goes', 'teaches'), (31, 'employment_terms', 'member_id', 'stays', 'works_here'),
  (32, 'employee_bank_revisions', 'member_id', 'goes', 'works_here'), (33, 'workspace_role_members', 'member_id', 'goes', 'works_here'),
  (34, 'class_guest_keys', 'member_id', 'goes', 'login_goes'), (35, 'reservation_charges', 'member_id', 'goes', 'unbilled'),
  (36, 'session_join_requests', 'member_id', 'goes', 'decision_open'), (37, 'workspace_field_values', 'member_id', 'stays', 'legal_hold'),
  (38, 'payment_intents', 'member_id', 'goes', 'payment_open'), (39, 'events', 'subject_member_id', 'goes', 'decision_open'),
  (40, 'service_fulfilments', 'subject_member_id', 'goes', 'order_open'), (41, 'session_room_hires', 'customer_member_id', 'goes', 'hire_open'),
  (42, 'session_room_hire_charges', 'customer_member_id', 'goes', 'unbilled'), (43, 'standalone_invoice_drafts', 'subject_member_id', 'goes', 'order_open');
-- the rows the cases above have made of the other columns
insert into each_one values (0, 'session_bookings', 'member_id', 'goes', 'both_booked'), (0, 'reservations', 'member_id', 'goes', 'place_booked'), (0, 'customer_quotes', 'subject_member_id', 'goes', 'quote_open'),
  (0, 'customer_orders', 'subject_member_id', 'goes', 'order_open'), (0, 'session_practitioners', 'member_id', 'either', 'teaches'), (0, 'member_employment', 'member_id', 'either', 'works_here'),
  (0, 'client_records', 'member_id', 'either', 'legal_hold'),
  -- these two have their cases in 1491_joined_records_link.sql
  (0, 'remote_business_links', 'member_id', 'goes', 'both_connected'), (0, 'remote_link_invitations', 'member_id', 'goes', 'both_connected');
select is((select string_agg(d.table_name || '.' || d.column_name, ' ' order by d.table_name collate "C") from public.member_column_decisions d where d.stops_when is not null
             and not exists (select 1 from each_one e where e.t = d.table_name and e.c = d.column_name and e.reason = d.stops_for)), null, 'every column that stops a joining has a case here');
do $$ declare e each_one; begin
  for e in select * from each_one where n > 0 order by n loop
    perform pg_temp.fill(e.t, jsonb_build_object(e.c, pg_temp.u(case e.side when 'stays' then 1000 else 2000 end + e.n)) || case e.t
      when 'reservation_charges' then jsonb_build_object('period', '2026-01', 'unit', 'hour', 'ledger_charge_id', gen_random_uuid())
      when 'session_join_requests' then jsonb_build_object('state', 'requested', 'session_id', gen_random_uuid()) when 'workspace_field_values' then jsonb_build_object('held_until', now() + interval '1 year', 'hold_basis', 'tax')
      when 'payment_intents' then '{"status": "created", "period": "2026-01"}' when 'events' then '{"status": "pending", "type": "member_status_change", "action": "submitted", "payload": {}}'
      when 'service_fulfilments' then '{"state": "started"}'
      when 'session_room_hires' then jsonb_build_object('starts_at', now() + interval '2 days', 'ends_at', now() + interval '2 days 1 hour', 'unit', 'hour')
      when 'session_room_hire_charges' then '{"unit": "hour"}'
      when 'standalone_invoice_drafts' then jsonb_build_object('status', 'draft', 'origin_order_id', gen_random_uuid(), 'lines', '[]'::jsonb)
      else '{}' end::jsonb);
  end loop;
end $$;
select is(pg_temp.why(e.n), e.reason, e.t || ' of the record that ' || e.side || ' stops it: ' || e.reason) from each_one e where e.n > 0 order by e.n;

-- ── what a joined record still takes, by the commands that write it ──
create temp table late (consent uuid, note uuid, record uuid, place uuid);
do $$ declare r uuid; n uuid := gen_random_uuid(); p uuid; begin
  r := pg_temp.fill('client_records', jsonb_build_object('member_id', pg_temp.u(2050), 'purpose', 'Care', 'category', 'operational', 'author_member_id', pg_temp.u(201), 'state', 'active'));
  perform pg_temp.fill('client_record_note_revisions', jsonb_build_object('record_id', r, 'member_id', pg_temp.u(2050), 'note_id', n, 'revision', 1, 'category', 'operational',
    'body', 'Left knee', 'author_member_id', pg_temp.u(201), 'written_by_member_id', pg_temp.u(201)));
  perform pg_temp.fill('client_record_consents', jsonb_build_object('member_id', pg_temp.u(2050), 'purpose', 'Photos', 'document_version', 'v1', 'version', 1, 'decision', 'given',
    'source', 'staff', 'evidence', 'signed', 'recorded_by_member_id', pg_temp.u(201)));
  p := pg_temp.fill('reservations', jsonb_build_object('member_id', pg_temp.u(2050), 'status', 'completed', 'seat_id', gen_random_uuid(), 'starts_at', now() - interval '2 days', 'ends_at', now() - interval '45 hours'), true);
  insert into late values (null, n, r, p);
end $$;
select is(pg_temp.joins(50) ->> 'said', null, 'a customer with a client record, a consent and a visit is joined');
create function pg_temp.consent(p_decision text, p_version int) returns text language sql as $$
  select coalesce(j ->> 'code', 'version ' || (j ->> 'version')) from pg_temp.q(1, format('select public.client_consent_record_v1(%L, gen_random_uuid(), %L, ''Photos'', ''v1'', %L, %s, ''said at the desk'')', pg_temp.u(101), pg_temp.u(2050), p_decision, p_version)) j;
$$;
create function pg_temp.note(p_note uuid, p_revision int) returns text language sql as $$
  select coalesce(j ->> 'code', 'revision ' || (j ->> 'revision')) from pg_temp.q(1, format('select public.client_record_note_write_v1(%L, gen_random_uuid(), %L, %L, %s, ''operational'', ''Right knee'')', pg_temp.u(101), (select record from late), p_note, p_revision)) j;
$$;
select is(pg_temp.consent('withdrawn', 1), 'version 2', 'a consent it gave is withdrawn');
select is(pg_temp.consent('given', 2), 'DKU22', 'a new one is not given for it');
select is(pg_temp.note((select note from late), 1), 'revision 2', 'a note about it is corrected');
select is(pg_temp.note(gen_random_uuid(), 0), 'DKU22', 'a new note is not written about it');
select isnt(public.upsert_usage_record((select place from late)), null, 'the use of a place it had booked is counted');
select is((select member_id from public.usage_records where reservation_id = (select place from late)), pg_temp.u(2050), 'for the record that booked it');
select is((select string_agg(x ->> 'reservation_id', ',') from jsonb_array_elements(pg_temp.q(1, format('select public.usage_records_read_v1(%L, %L, %L)', pg_temp.u(101),
            (select period from public.usage_records where reservation_id = (select place from late)), pg_temp.u(1050))) -> 'records') x), (select place::text from late), 'and is listed for the one that stays');

-- ── who may ask ──
create function pg_temp.asked(p_claims jsonb) returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claims', p_claims::text, true);
  perform set_config('request.jwt.claim.sub', p_claims ->> 'sub', true);
  perform public.records_join_preview_v1(pg_temp.u(101), pg_temp.u(1060), pg_temp.u(2060));
  return 'answered';
exception when others then return sqlstate;
end $$;
select is(pg_temp.asked(jsonb_build_object('sub', pg_temp.u(2), 'role', 'authenticated')), 'answered', 'who manages the members and the customers may ask');
select is(pg_temp.asked(jsonb_build_object('sub', pg_temp.u(2), 'role', 'authenticated', 'client_id', gen_random_uuid())), 'DKN01', 'an assistant may not, in the name of the same person');
select is(pg_temp.q(1, format('select public.records_separate_v1(%L, %L, gen_random_uuid())', pg_temp.u(101), gen_random_uuid())) ->> 'code', 'DKQ06', 'a joining nobody made is not taken back');
update public.workspace_roles set permissions = array['manageMembers'] where workspace_id = pg_temp.u(101) and key = 'people';
select is(pg_temp.asked(jsonb_build_object('sub', pg_temp.u(2), 'role', 'authenticated')), 'DKN01', 'the right to manage members alone is not enough');
update public.workspaces set feature_flags = feature_flags || '{"billingCustomers": false}' where id = pg_temp.u(101);
select isnt(pg_temp.asked(jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')), 'answered', 'nor is it offered where customers are switched off');
select * from finish();
rollback;
