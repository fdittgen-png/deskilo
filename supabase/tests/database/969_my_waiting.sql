-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What waits for a person in each of their businesses: one row per business and side they are active in, with how many
-- requests, people asking to join, links and received invoices wait for them and since when. It counts what
-- respond_to_event would take from them and nothing else, never a business they are paused in, have left or do not belong
-- to; a list they may not open is absent, one that could not be read is absent and named. Rolled back.
begin;
select plan(38);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005449' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text, p_delegated boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.rows_of(n int) returns jsonb language sql as $f$
  select pg_temp.run_as(n, 'select public.my_waiting_v1()::text')::jsonb;
$f$;
-- the row of [ws] as [n] reads it, or null
create function pg_temp.row_of(n int, ws int) returns jsonb language sql as $f$
  select e from jsonb_array_elements(pg_temp.rows_of(n)) e where e ->> 'workspace_id' = pg_temp.u(ws)::text;
$f$;
create function pg_temp.n_of(n int, ws int, kind text) returns int language sql as $f$
  select (pg_temp.row_of(n, ws) -> kind ->> 'count')::int;
$f$;
-- how many waiting requests of [ws] respond_to_event takes from [n], each tried and undone
create function pg_temp.taken(n int, ws int) returns int language plpgsql as $f$
declare e record; k int := 0;
begin
  for e in select id from public.events where workspace_id = pg_temp.u(ws) and status = 'pending'
              and created_at > now() - interval '7 days' loop
    begin
      if pg_temp.run_as(n, format('select ''ok'' from (select public.respond_to_event(%L, false)) x', e.id)) = 'ok' then
        raise exception 'taken' using errcode = 'XX001';
      end if;
    exception when sqlstate 'XX001' then
      k := k + 1;
    end;
  end loop;
  return k;
end $f$;
create function pg_temp.asks(p_id int, ws int, p_type text, p_actor int, p_subject int, p_age interval) returns void language sql as $f$
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at)
  values (pg_temp.u(p_id), pg_temp.u(ws), p_type, case when p_type = 'reservation' then 'created' else 'submitted' end,
          pg_temp.u(p_actor), pg_temp.u(p_subject), '{"amount_cents": 1200}', 'pending', now() - p_age);
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'waiting-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
-- person 1 owns Numa (101) and its test side (105), administers Coworkonti (102), is paused in 103 and has left 106;
-- 104 is somebody else's
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, pair_id, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Agence Numa', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod', pg_temp.u(190),
   '{"invoicing": true, "einvoiceCustomerDelivery": true}', '{"member": ["accessProd"]}'),
  (pg_temp.u(105), 'Agence Numa', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', pg_temp.u(190),
   '{"invoicing": true, "einvoiceCustomerDelivery": false}', '{}'),
  (pg_temp.u(102), 'Coworkonti', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), 'dev', null,
   '{"invoicing": true, "einvoiceCustomerDelivery": true}', '{"admin": ["viewFinances"]}'),
  (pg_temp.u(103), 'Paused', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), 'dev', null, '{}', '{}'),
  (pg_temp.u(104), 'Another', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), 'dev', null, '{}', '{}'),
  (pg_temp.u(106), 'Left', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), 'dev', null, '{}', '{}');
delete from public.validation_policies where workspace_id in (select pg_temp.u(n) from generate_series(101, 106) n);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), false, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(103), pg_temp.u(1), false, true, 'paused', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(105), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(106), pg_temp.u(1), false, true, 'exited', '2026-01-01'),
  -- person 2 administers Numa and owns the others
  (pg_temp.u(211), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
  (pg_temp.u(212), pg_temp.u(102), pg_temp.u(2), true, true, 'active', '2026-01-01'),
  (pg_temp.u(213), pg_temp.u(103), pg_temp.u(2), true, true, 'active', '2026-01-01'),
  (pg_temp.u(214), pg_temp.u(104), pg_temp.u(2), true, true, 'active', '2026-01-01'),
  (pg_temp.u(215), pg_temp.u(105), pg_temp.u(2), false, true, 'active', '2026-01-01'),
  (pg_temp.u(216), pg_temp.u(106), pg_temp.u(2), true, true, 'active', '2026-01-01'),
  -- person 3 is a plain member of every one of them, person 4 asks to join Numa, person 5 has nothing anywhere
  (pg_temp.u(221), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(222), pg_temp.u(102), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(223), pg_temp.u(103), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(224), pg_temp.u(104), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(225), pg_temp.u(105), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(226), pg_temp.u(106), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(231), pg_temp.u(101), pg_temp.u(4), false, false, 'pending', '2026-01-01');
-- what the fixture's own rows raised is not part of the question
delete from public.events where workspace_id in (select pg_temp.u(n) from generate_series(101, 106) n);
-- in Numa an expense needs two yeses, so one that has mine still waits for the other
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate)
values (pg_temp.u(101), 'expense', 2, true);
-- on the test side the owner may answer what they asked themselves
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, owner_may_self_validate)
values (pg_temp.u(105), 'expense', 1, true, true);

do $d$ begin
  perform pg_temp.asks(301, 101, 'expense', 221, 221, interval '3 days');       -- a member's, for the owner
  perform pg_temp.asks(302, 101, 'expense', 201, 201, interval '4 days');       -- the owner's own
  perform pg_temp.asks(303, 101, 'expense', 221, 221, interval '5 days');       -- the owner has said yes already
  perform pg_temp.asks(304, 101, 'reservation', 211, 201, interval '1 day');    -- made for the owner by the administrator
  perform pg_temp.asks(305, 101, 'member_join', 231, 231, interval '2 days');   -- somebody asks to join
  perform pg_temp.asks(306, 101, 'expense', 221, 221, interval '8 days');       -- opening the business settles it
  perform pg_temp.asks(311, 102, 'expense', 222, 222, interval '1 day');        -- an administrator's to decide
  perform pg_temp.asks(312, 102, 'member_join', 222, 222, interval '1 day');    -- one whose reading needs a right they lack
  perform pg_temp.asks(321, 103, 'expense', 223, 223, interval '1 day');
  perform pg_temp.asks(331, 104, 'expense', 224, 224, interval '1 day');
  perform pg_temp.asks(341, 105, 'expense', 225, 225, interval '2 hours');
  perform pg_temp.asks(342, 105, 'expense', 205, 225, interval '1 hour');       -- by the owner, about a member
  perform pg_temp.asks(343, 105, 'expense', 205, 205, interval '1 hour');       -- by the owner, about themselves
  perform pg_temp.asks(351, 106, 'expense', 226, 226, interval '1 day');
end $d$;
insert into public.event_decisions (event_id, member_id, decision) values (pg_temp.u(303), pg_temp.u(201), 'accept');

-- Another asks Numa and Coworkonti for a link as a customer; a second one was refused
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_at, decided_at) values
  (pg_temp.u(401), pg_temp.u(104), pg_temp.u(224), pg_temp.u(101), 'requested', pg_temp.u(451), now() - interval '6 days', null),
  (pg_temp.u(402), pg_temp.u(104), pg_temp.u(214), pg_temp.u(101), 'refused', pg_temp.u(452), now() - interval '9 days', now()),
  (pg_temp.u(403), pg_temp.u(104), pg_temp.u(224), pg_temp.u(102), 'requested', pg_temp.u(453), now() - interval '6 days', null);
-- and as a supplier
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(411), pg_temp.u(104), 'S-1', 'Numa');
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, request_id, requested_at)
values (pg_temp.u(404), pg_temp.u(104), 'supplier', pg_temp.u(411), pg_temp.u(101), pg_temp.u(454), now() - interval '1 day');
-- every business received an invoice nobody looked at; Numa has rejected another
insert into public.einvoice_inbox (workspace_id, syntax, document_hash, source_xml, invoice_number, issue_date, currency, supplier_name,
                                   net_cents, tax_cents, gross_cents, status, decided_at)
select pg_temp.u(n), 'ubl', repeat('a', 64), '<i/>', 'F-1', date '2026-10-01', 'EUR', 'ACME', 100, 20, 120, 'received', null::timestamptz
  from generate_series(101, 106) n
union all
select pg_temp.u(101), 'ubl', repeat('b', 64), '<i/>', 'F-2', date '2026-10-01', 'EUR', 'ACME', 100, 20, 120, 'rejected', now();

-- ── whose businesses ────────────────────────────────────────────────────────────────────────────────────────────────
select is((select string_agg(right(e ->> 'workspace_id', 3), ',' order by e ->> 'workspace_id') from jsonb_array_elements(pg_temp.rows_of(1)) e),
  '101,102,105', 'a row for each business and side the person is active in');
select is(pg_temp.row_of(1, 103), null, 'a paused membership counts nothing');
select is(pg_temp.row_of(1, 106), null, 'nor one that has ended');
select is(pg_temp.row_of(1, 104), null, 'nor a business of another account');
select is(pg_temp.row_of(4, 101), null, 'somebody still asking to join reads nothing');
select is(pg_temp.rows_of(5), '[]'::jsonb, 'somebody without a business reads an empty list');

-- ── requests: exactly what respond_to_event would take ──────────────────────────────────────────────────────────────
select is(pg_temp.n_of(1, 101, 'requests'), 2,
  'the owner: a member''s expense and a booking made for them; not their own, not the one they decided, not a lapsed one');
select is((pg_temp.row_of(1, 101) #>> '{requests,since}')::timestamptz, now() - interval '3 days', 'and since when the oldest waits');
select is(pg_temp.n_of(1, 101, 'joins'), 1, 'somebody asks to join: said once, not among the requests');
select is(pg_temp.n_of(1, 101, 'requests') + pg_temp.n_of(1, 101, 'joins'), pg_temp.taken(1, 101), 'the owner is asked what they can answer');
select is(pg_temp.n_of(2, 101, 'requests') + pg_temp.n_of(2, 101, 'joins'), pg_temp.taken(2, 101), 'and so is the administrator');
select cmp_ok(pg_temp.taken(2, 101), '>', 0, 'who has something to answer');
select is(pg_temp.n_of(1, 102, 'requests') + pg_temp.n_of(1, 102, 'joins'), pg_temp.taken(1, 102), 'and an administrator with fewer rights');
select is(pg_temp.n_of(1, 102, 'joins'), 0, 'a request the rights there do not let them read is not counted');
select is(pg_temp.n_of(3, 101, 'requests') + pg_temp.n_of(3, 101, 'joins'), 0, 'a plain member is asked nothing');
select is(pg_temp.taken(3, 101), 0, 'and could answer nothing');
select is(pg_temp.n_of(1, 105, 'requests'), 3, 'the test side has its own row and its own count, the owner''s own expense with it');
select is(pg_temp.n_of(1, 105, 'requests'), pg_temp.taken(1, 105), 'where the rule lets the owner answer their own, they are asked what is taken from them');
select is(pg_temp.n_of(2, 105, 'requests'), pg_temp.taken(2, 105), 'and the administrator beside them');

-- ── links and invoices: only with the right that opens their page ───────────────────────────────────────────────────
select is(pg_temp.n_of(1, 101, 'links'), 2, 'the links asked of the business, of a customer and of a supplier; not the refused one');
select is((pg_temp.row_of(1, 101) #>> '{links,since}')::timestamptz, now() - interval '6 days', 'since the older of the two');
select is(pg_temp.row_of(1, 102) ? 'links', false, 'without the right to manage members the links are absent, never 0');
select is(pg_temp.row_of(3, 101) ? 'links', false, 'nor does a plain member learn of one');
select is(pg_temp.n_of(1, 105, 'links'), 0, 'no link was asked of the test side');
select is(pg_temp.n_of(1, 101, 'invoices'), 1, 'the received invoice nobody looked at; not the rejected one');
select is(pg_temp.row_of(1, 102) ? 'invoices', false, 'without the right to open the received invoices they are absent');
select is(pg_temp.row_of(3, 101) ? 'invoices', false, 'for a plain member too');
select is(pg_temp.row_of(1, 105) ? 'invoices', false, 'and where the feature is off');
select is((select string_agg(distinct k, ',' order by k) from jsonb_array_elements(pg_temp.rows_of(1)) e, jsonb_object_keys(e) k),
  'failed,invoices,joins,links,other_servers,requests,workspace_id', 'no name and no amount leaves the server');

-- ── who may ask ─────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(1, 'select public.my_waiting_v1()::text', true), 'ERR DKN01', 'an assistant acting for the person is refused, not told that nothing waits');
select is(has_function_privilege('anon', 'public.my_waiting_v1()', 'execute'), false, 'an anonymous caller cannot run it');

-- ── twenty businesses, ten things waiting in each ───────────────────────────────────────────────────────────────────
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(1000 + n), 'Many ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"invoicing": true, "einvoiceCustomerDelivery": true}'
  from generate_series(1, 20) n;
-- the owner of ten, an administrator of the other ten: their requests are judged by the rights they hold
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(2000 + n), pg_temp.u(1000 + n), pg_temp.u(5), n <= 10, true, 'active', timestamptz '2026-01-01' from generate_series(1, 20) n
union all
select pg_temp.u(3000 + n), pg_temp.u(1000 + n), pg_temp.u(3), false, false, 'active', timestamptz '2026-01-01' from generate_series(1, 20) n;
insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
select pg_temp.u(1000 + n), 'expense', 'submitted', pg_temp.u(3000 + n), pg_temp.u(3000 + n), '{"amount_cents": 1200}', 'pending'
  from generate_series(1, 20) n, generate_series(1, 10);
analyze public.events; analyze public.members; analyze public.workspaces;
do $t$
declare t0 timestamptz; v jsonb; v_best numeric; v_took numeric;
begin
  -- the best of four: a machine that is busy with something else says nothing about the statement
  for i in 1..4 loop
    t0 := clock_timestamp();
    v := pg_temp.rows_of(5);
    v_took := extract(epoch from clock_timestamp() - t0) * 1000;
    v_best := least(v_best, v_took);
  end loop;
  perform set_config('t.ms', round(v_best)::text, true);
  perform set_config('t.many', (select count(*) || ' ' || sum((e #>> '{requests,count}')::int) from jsonb_array_elements(v) e), true);
end $t$;
select diag('20 businesses, 200 waiting requests: my_waiting_v1 took ' || current_setting('t.ms') || ' ms');
select is(current_setting('t.many'), '20 200', 'twenty businesses are read in one answer');
-- about 100 ms on a computer of its own; the shared machines of the tests are slower, a read per request slower still
select cmp_ok(current_setting('t.ms')::int, '<', 600, 'without a read of its own for every request');

-- ── a kind that cannot be read ──────────────────────────────────────────────────────────────────────────────────────
create or replace function public.request_deciders(p_event public.events) returns table(member_id uuid) language plpgsql stable as $f$
begin raise exception 'unreadable'; end $f$;
select is(pg_temp.row_of(1, 101) -> 'failed', '["requests", "joins"]'::jsonb, 'requests that cannot be read are named');
select is(pg_temp.row_of(1, 101) ? 'requests' or pg_temp.row_of(1, 101) ? 'joins', false, 'and absent, never 0');
select is(pg_temp.n_of(1, 101, 'links'), 2, 'the rest is read all the same');
select is(pg_temp.row_of(5, 1001) ->> 'failed', '["requests", "joins"]', 'in every business it was to be read in');
select is(pg_get_functiondef('public.my_waiting_v1()'::regprocedure) ~* '57014|query_canceled', false,
  'a call that is cancelled ends as a whole: only a refused read is answered around');

select * from finish();
rollback;
