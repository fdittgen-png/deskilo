-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1365: a recurring supplier cost falls on the right days, changes its price from a day on, and ends. Days are given to
-- the core by hand, so the expected values below hold on any day the file runs. Money: 24.99 a month from 22 June is
-- six periods by 21 December, 149.94, the next on 22 December.
begin;
select plan(74);

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005385' || lpad(n::text, 4, '1'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.rq(n int) returns uuid language sql as $$
  select ('c0000000-0000-4000-8000-00005385' || lpad(n::text, 4, '0'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- what [p_sql] answers [p_user], as text; a refusal as its sqlstate and detail
create function pg_temp.say(p_user uuid, p_sql text) returns text language plpgsql as $$
declare
  v text;
  v_state text;
  v_detail text;
  v_message text;
begin
  perform pg_temp.act_as(p_user);
  execute p_sql into v;
  reset role;
  return v;
exception when others then
  get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail, v_message = message_text;
  reset role;
  return v_state || ':' || coalesce(nullif(v_detail, ''), v_message);
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- a contract of the business written directly, its supplier s-n, before anything of it is due
create function pg_temp.contract(p_n int, p_starts date, p_cents int, p_unit text default 'month', p_every int default 1,
  p_ends date default null, p_count int default null) returns uuid language plpgsql as $$
declare v_id uuid := pg_temp.u(9000 + p_n);
begin
  insert into public.expense_schedules (id, workspace_id, member_id, supplier_id, title, amount_cents, starts_on, ends_on,
    unit, every, repeat_count, status, next_due, origin, contract_id)
  values (v_id, current_setting('t.a')::uuid, current_setting('t.owner')::uuid, pg_temp.u(8000 + p_n), 'Cost ' || p_n, p_cents,
    p_starts, p_ends, p_unit, p_every, p_count, 'active', p_starts, 'workspace_contract', v_id);
  return v_id;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- the periods of a contract through all its prices up to [p_to]: day=cents, in order
create function pg_temp.periods(p_contract uuid, p_to date default '2026-12-22') returns text language sql as $$
  select coalesce(string_agg(to_char(o.due_on, 'MM-DD') || '=' || o.amount_cents, ' ' order by o.due_on, o.amount_cents), '')
    from public.expense_occurrences o join public.expense_schedules s on s.id = o.schedule_id
   where s.contract_id = p_contract and o.due_on <= p_to and o.status <> 'rejected';
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- the prices of a contract in order: cents from-to status
create function pg_temp.prices(p_contract uuid) returns text language sql as $$
  select string_agg(amount_cents || ' ' || starts_on || ' ' || coalesce(ends_on::text, 'open') || ' ' || status, ' | '
                    order by starts_on, created_datetime, amount_cents)
    from public.expense_schedules where contract_id = p_contract;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.change(p_user int, p_schedule uuid, p_cents bigint, p_from date, p_req int, p_ws text default null)
returns text language sql as $$
  select pg_temp.say(pg_temp.u(p_user), format('select public.change_business_contract_v1(%L, %L, %L, %L, %L)::text',
    coalesce(p_ws, current_setting('t.a')), p_schedule, p_cents, p_from, pg_temp.rq(p_req)));
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.finish_on(p_user int, p_schedule uuid, p_on date, p_reason text, p_req int, p_ws text default null)
returns text language sql as $$
  select pg_temp.say(pg_temp.u(p_user), format('select public.end_business_contract_v1(%L, %L, %L, %L, %L)::text',
    coalesce(p_ws, current_setting('t.a')), p_schedule, p_on, p_reason, pg_temp.rq(p_req)));
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- a bill of the contract's supplier, matched whole to the period of [p_day]; answers the match
create function pg_temp.match(p_n int, p_schedule uuid, p_day date, p_cents int, p_req int) returns text language plpgsql as $$
declare v_bill text;
begin
  v_bill := (pg_temp.say(pg_temp.u(1), format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)::text',
    current_setting('t.a'), gen_random_uuid(), jsonb_build_object('kind', 'bill', 'original_date', '2026-06-01',
      'supplier_id', pg_temp.u(8000 + p_n), 'original_reference', 'B-' || p_req, 'due_on', '2026-12-15', 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Internet', 'gross_cents', p_cents, 'net_cents', p_cents,
        'tax_cents', 0, 'tax_rate_percent', 0)))::text))::jsonb) ->> 'purchase_id';
  perform pg_temp.say(pg_temp.u(1), format('select public.submit_purchase_v1(%L, %L, 1, %L)::text',
    current_setting('t.a'), v_bill, gen_random_uuid()));
  return (pg_temp.say(pg_temp.u(1), format('select public.match_purchase_commitments_v1(%L, %L, 1, %L::jsonb, %L)::text',
    current_setting('t.a'), v_bill, jsonb_build_array(jsonb_build_object(
      'occurrence_id', (select id from public.expense_occurrences where schedule_id = p_schedule and due_on = p_day),
      'line_no', 1, 'allocated_cents', p_cents))::text, pg_temp.rq(p_req)))::jsonb) #>> '{match_ids,0}';
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'u' || i || '@recurring-cost.test', '', now(), now(), now()
  from generate_series(1, 5) i;
-- 1 owner of A, 2 a member of A who approves expenses and does not manage the purchases, 3 owner of B, 4 a member of A
-- who manages the purchases and nothing else, 5 a member of A without any such right
do $seed$
declare
  r uuid;
  k text;
begin
  perform pg_temp.act_as(pg_temp.u(1));
  perform set_config('t.a', public.create_workspace('Recurring A', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
  reset role;
  perform pg_temp.act_as(pg_temp.u(3));
  perform set_config('t.b', public.create_workspace('Recurring B', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
  reset role;
  foreach k in array array['t.a', 't.b'] loop
    update public.workspaces
       set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"supplyExpenses": true, "scheduledExpenses": true,
           "purchases": true, "premisesLease": true, "externalRooms": false, "invoicing": true, "inputVat": true,
           "vatManagement": true, "customRoles": true}'
     where id = current_setting(k)::uuid;
  end loop;
  perform set_config('t.owner', (select id from public.members
    where workspace_id = current_setting('t.a')::uuid and user_id = pg_temp.u(1))::text, true);
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at) values
   (current_setting('t.a')::uuid, pg_temp.u(2), false, false, 'active', 100, '2026-01-01'::date),
   (current_setting('t.a')::uuid, pg_temp.u(4), false, false, 'active', 100, '2026-01-01'::date),
   (current_setting('t.a')::uuid, pg_temp.u(5), false, false, 'active', 100, '2026-01-01'::date);
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (current_setting('t.a')::uuid, 'approver', array['approveExpenses']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  values (current_setting('t.a')::uuid, r,
          (select id from public.members where workspace_id = current_setting('t.a')::uuid and user_id = pg_temp.u(2)));
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (current_setting('t.a')::uuid, 'buyer', array['managePurchases']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  values (current_setting('t.a')::uuid, r,
          (select id from public.members where workspace_id = current_setting('t.a')::uuid and user_id = pg_temp.u(4)));
  insert into public.suppliers (id, workspace_id, supplier_number, name, status)
  select pg_temp.u(8000 + i), current_setting('t.a')::uuid, i::text, 'Supplier ' || i, 'active' from generate_series(1, 20) i;
end;
$seed$;
create temp table seed as select (select count(*) from public.ledger_entries) as ledger;

-- ── A: the dates ────────────────────────────────────────────────────────
select is((select string_agg(public.expense_schedule_due('2026-01-31', 'month', 1, k)::text, ' ' order by k) from generate_series(0, 3) k),
  '2026-01-31 2026-02-28 2026-03-31 2026-04-30', 'A: 31 January gives 28 February, 31 March, 30 April');
select is((select string_agg(public.expense_schedule_due('2024-02-29', 'year', 1, k)::text, ' ' order by k) from generate_series(0, 4) k),
  '2024-02-29 2025-02-28 2026-02-28 2027-02-28 2028-02-29', 'A: 29 February comes back in the next leap year');
select is((select string_agg(public.expense_schedule_due('2026-05-13', u, 2, 3)::text, ' ' order by u) from unnest(array['day', 'week']) u),
  '2026-05-19 2026-06-24', 'A: days and weeks are counted the same way');
select is((select string_agg(public.expense_schedule_index('2026-01-31', 'month', 1, d)::text, ' ' order by d)
             from unnest(array['2025-12-01', '2026-01-31', '2026-02-01', '2026-02-28', '2026-03-01', '2026-03-31', '2026-04-01']::date[]) d),
  '0 0 1 1 2 2 3', 'A: the first period on or after a day');
select is(public.expense_schedule_index('2026-01-31', 'month', 3, '2026-05-01'), 2, 'A: every three months, on or after 1 May: 31 July');

-- ── B: 24.99 a month from 22 June, read on 21 December ──────────────────
do $b$ begin perform set_config('t.i', pg_temp.contract(1, '2026-06-22', 2499)::text, true); end $b$;
select is(public.expense_schedule_run(current_setting('t.i')::uuid, '2026-12-21'), 6, 'B: six periods are due on 21 December');
select is((select count(*) || '/' || sum(amount_cents) from public.expense_occurrences where schedule_id = current_setting('t.i')::uuid),
  '6/14994', 'B: six periods, 149.94');
select is((select next_due::text || '/' || occurrences_done || '/' || status from public.expense_schedules where id = current_setting('t.i')::uuid),
  '2026-12-22/6/active', 'B: the next is 22 December');
select is(public.expense_schedule_run(current_setting('t.i')::uuid, '2026-12-21'), 0, 'B: a second run adds none');

-- ── C: a new price ──────────────────────────────────────────────────────
do $c$ begin perform set_config('t.c1', pg_temp.change(1, current_setting('t.i')::uuid, 2999, '2026-12-01', 1), true); end $c$;
select is(current_setting('t.c1')::jsonb - 'id', jsonb_build_object('contract_id', current_setting('t.i'),
  'previous_id', current_setting('t.i'), 'effective_from', '2026-12-22'),
  'C: 29.99 from 1 December counts from the period of 22 December');
select is(pg_temp.periods(current_setting('t.i')::uuid, '2026-12-21'),
  '06-22=2499 07-22=2499 08-22=2499 09-22=2499 10-22=2499 11-22=2499', 'C: the six periods keep 24.99');
select is(pg_temp.prices(current_setting('t.i')::uuid), '2499 2026-06-22 2026-12-21 ended | 2999 2026-12-22 open active',
  'C: the old price ends the day before, the new one runs, in one contract');
do $c$ begin perform public.expense_schedule_run((current_setting('t.c1')::jsonb ->> 'id')::uuid, '2026-12-22'); end $c$;
select is(pg_temp.periods(current_setting('t.i')::uuid),
  '06-22=2499 07-22=2499 08-22=2499 09-22=2499 10-22=2499 11-22=2499 12-22=2999', 'C: the seventh is 29.99');
select is(pg_temp.change(1, current_setting('t.i')::uuid, 2999, '2026-12-01', 1), current_setting('t.c1'),
  'C: the same request answers the same and changes nothing');
select is((select count(*)::int from public.expense_schedules where contract_id = current_setting('t.i')::uuid), 2, 'C: readback: two prices');
select is(pg_temp.change(1, current_setting('t.i')::uuid, 3999, '2026-12-01', 2), 'DKX13:effective_from', 'C: an ended price has no period left');
select is(pg_temp.change(1, (current_setting('t.c1')::jsonb ->> 'id')::uuid, 3999, '2026-08-01', 3), 'DKX13:effective_from',
  'C: a price from before the one in force is refused, the earlier periods have their own');

-- a price change inside a series of the 31st keeps the 31st
do $d$ begin
  perform pg_temp.contract(2, '2026-01-31', 1000);
  perform public.expense_schedule_run(pg_temp.u(9002), '2026-04-30');
end $d$;
select is(pg_temp.periods(pg_temp.u(9002), '2026-04-30'), '01-31=1000 02-28=1000 03-31=1000 04-30=1000', 'D: a series of the 31st');
select is(pg_temp.change(1, pg_temp.u(9002), 1200, '2026-02-28', 10)::jsonb ->> 'effective_from', '2026-02-28', 'D: a new price from 28 February');
select is(pg_temp.periods(pg_temp.u(9002), '2026-05-31'), '01-31=1000 02-28=1200 03-31=1200 04-30=1200 05-31=1200',
  'D: the expected periods are written again at the new price and fall on the 31st again');

-- a contract of a fixed number of periods keeps its number
do $e$ begin
  perform pg_temp.contract(3, '2099-01-15', 1000, 'month', 1, null, 12);
  perform pg_temp.contract(4, '2026-01-15', 1000, 'month', 1, '2099-12-31');
end $e$;
select is(pg_temp.change(1, pg_temp.u(9003), 1100, '2099-04-01', 11)::jsonb ->> 'effective_from', '2099-04-15', 'E: a price known in advance');
select is((select string_agg(coalesce(repeat_count::text, '-') || '/' || status || '/' || next_due, ' ' order by starts_on)
             from public.expense_schedules where contract_id = pg_temp.u(9003)), '12/active/2099-01-15 9/active/2099-04-15',
  'E: three periods at the old price, the nine that remain at the new one');
select is(pg_temp.change(1, pg_temp.u(9003), 1200, '2100-02-01', 12), 'DKX13:effective_from', 'E: after the last period none is left');
select is(pg_temp.change(1, pg_temp.u(9004), 1100, '2026-01-01', 13)::jsonb ->> 'effective_from', '2026-01-15',
  'E: a price from before the start counts from the first period');
select is(pg_temp.periods(pg_temp.u(9004), '2026-02-28'), '01-15=1100 02-15=1100', 'E: and every period has it, once');

-- ── F: a matched period keeps its price ─────────────────────────────────
do $f$ begin
  perform pg_temp.contract(5, '2026-06-22', 2499);
  perform public.expense_schedule_run(pg_temp.u(9005), '2026-11-30');
  perform set_config('t.m', pg_temp.match(5, pg_temp.u(9005), '2026-10-22', 2499, 20), true);
end $f$;
select ok(current_setting('t.m') ~ '^[0-9a-f-]{36}$', 'F: the period of 22 October is matched to its bill');
select is(pg_temp.change(1, pg_temp.u(9005), 2999, '2026-09-01', 21), 'DKX13:effective_from', 'F: a matched later period refuses the change');
select is(pg_temp.prices(pg_temp.u(9005)), '2499 2026-06-22 open active', 'F: readback: nothing changed');
select is(pg_temp.change(1, pg_temp.u(9005), 2499, '2026-11-01', 22), 'DKX13:amount', 'F: the price it has is no change');
select is(pg_temp.change(1, pg_temp.u(9005), 0, '2026-11-01', 23), 'DKX13:amount', 'F: a price of zero is refused');
do $f$ begin
  perform pg_temp.say(pg_temp.u(1), format('select public.reverse_commitment_match_v1(%L, %L, %L, %L)::text',
    current_setting('t.a'), current_setting('t.m'), 'wrong month', pg_temp.rq(24)));
end $f$;
select is(pg_temp.change(1, pg_temp.u(9005), 2999, '2026-09-01', 25)::jsonb ->> 'effective_from', '2026-09-22', 'F: once the match is reversed the price changes');
select is(pg_temp.periods(pg_temp.u(9005), '2026-11-30'), '06-22=2499 07-22=2499 08-22=2499 09-22=2999 10-22=2999 11-22=2999',
  'F: each month once, the reversed one at the new price');
do $f$ begin
  perform pg_temp.contract(6, '2026-06-01', 5000);
  update public.expense_schedules set supplier_id = pg_temp.u(8005) where id = pg_temp.u(9006);
end $f$;
select is(pg_temp.change(1, pg_temp.u(9006), 2999, '2099-01-01', 26), 'DKX14:this supplier already has a live contract of this amount and rhythm',
  'F: another live contract of the supplier with the new price and rhythm');

-- ── G: the end ──────────────────────────────────────────────────────────
do $g$ begin
  perform pg_temp.contract(7, '2026-06-22', 2499);
  perform public.expense_schedule_run(pg_temp.u(9007), '2026-11-30');
  perform pg_temp.match(7, pg_temp.u(9007), '2026-10-22', 2499, 30);
  perform set_config('t.e', pg_temp.finish_on(1, pg_temp.u(9007), '2026-08-31', '  moved to fibre ', 31), true);
end $g$;
select is(current_setting('t.e')::jsonb, jsonb_build_object('id', pg_temp.u(9007), 'contract_id', pg_temp.u(9007),
  'ends_on', '2026-08-31', 'removed', 2), 'G: an end on 31 August removes the open periods of September and November');
select is(pg_temp.periods(pg_temp.u(9007)), '06-22=2499 07-22=2499 08-22=2499 10-22=2499', 'G: the matched one stays');
select is((select concat_ws('/', status, ends_on, coalesce(next_due::text, 'none'), end_reason, (ended_by_member_id = current_setting('t.owner')::uuid)::text)
             from public.expense_schedules where id = pg_temp.u(9007)), 'ended/2026-08-31/none/moved to fibre/true', 'G: with its reason and who ended it');
select is(pg_temp.finish_on(1, pg_temp.u(9007), '2026-08-31', '  moved to fibre ', 31), current_setting('t.e'), 'G: the same request answers the same');
select is(pg_temp.finish_on(1, pg_temp.u(9007), '2026-07-31', 'other', 31) like 'DKG30:%', true, 'G: another end under the same request is refused');
select is(pg_temp.finish_on(1, pg_temp.u(9004), '2099-06-30', repeat('x', 301), 32), 'DKX13:reason', 'G: a reason of 301 characters is refused');
do $g$ begin perform pg_temp.finish_on(1, (current_setting('t.c1')::jsonb ->> 'id')::uuid, '2026-10-31', '', 33); end $g$;
select is(pg_temp.periods(pg_temp.u(9001)), '06-22=2499 07-22=2499 08-22=2499 09-22=2499 10-22=2499', 'G: an end reaches the periods of an earlier price');
select is((select string_agg(status, ' ') from public.expense_schedules where contract_id = pg_temp.u(9001)), 'ended ended', 'G: no price of it runs on');
do $g$ begin
  perform pg_temp.contract(8, '2099-01-01', 2499);
  perform pg_temp.finish_on(1, pg_temp.u(9008), '2026-12-01', '', 34);
end $g$;
select is(pg_temp.prices(pg_temp.u(9008)), '2499 2099-01-01 2099-01-01 ended', 'G: a contract that has not begun can be ended');

-- ── H: rights and other businesses ──────────────────────────────────────
do $h$ begin perform pg_temp.contract(9, '2099-01-01', 2499); end $h$;
select is(left(pg_temp.change(2, pg_temp.u(9009), 2999, '2099-01-01', 40), 5), 'DKN01', 'H: a change needs the right to manage purchases');
select is(left(pg_temp.finish_on(2, pg_temp.u(9009), '2099-01-01', '', 41), 5), 'DKN01', 'H: so does an end');
select is(pg_temp.say(pg_temp.u(2), format('select public.cancel_expense_schedule(%L)::text', pg_temp.u(9009))), 'DKX13:contract',
  'H: the end of a person''s own schedule does not end a contract');
select is(pg_temp.change(3, pg_temp.u(9009), 2999, '2099-01-01', 42, current_setting('t.b')), 'DKX13:schedule', 'H: a contract of another business is unknown to a change');
select is(pg_temp.finish_on(3, pg_temp.u(9009), '2099-01-01', '', 43, current_setting('t.b')), 'DKX13:schedule', 'H: and to an end');
do $h$ begin
  update public.expense_schedules set contract_id = gen_random_uuid() where id = pg_temp.u(9008);
end $h$;
select is(pg_temp.change(1, pg_temp.u(9008), 2999, '2099-01-01', 44) || ' ' || pg_temp.finish_on(1, pg_temp.u(9008), '2099-01-01', '', 45)
  || ' ' || pg_temp.say(pg_temp.u(1), format('select public.cancel_expense_schedule(%L)::text', pg_temp.u(9008))),
  'DKX13:lease DKX13:lease DKX13:lease', 'H: the cost of a lease changes and ends with its lease');
select is(pg_temp.prices(pg_temp.u(9009)), '2499 2099-01-01 open active', 'H: readback: no refused call changed the contract');

-- ── I: saving writes the past periods ───────────────────────────────────
select ok(pg_temp.say(pg_temp.u(1), format('select public.save_business_contract_v1(%L, %L::jsonb, %L)::text', current_setting('t.a'),
  jsonb_build_object('supplier_id', pg_temp.u(8010), 'title', 'Cleaning', 'amount_cents', 4000, 'unit', 'week', 'every', 1,
    'starts_on', public.workspace_today(current_setting('t.a')::uuid) - 70)::text, pg_temp.rq(50))) like '%contract_id%', 'I: a weekly cost from ten weeks ago is saved');
select is((select count(*)::int from public.expense_occurrences o join public.expense_schedules s on s.id = o.schedule_id
            where s.supplier_id = pg_temp.u(8010)), 11, 'I: its eleven periods exist when the save returns');

-- ── J: a schedule that ran before continues by the periods it has written ───────────
do $j$ begin
  perform pg_temp.contract(11, '2026-01-31', 1000);
  insert into public.expense_occurrences (schedule_id, workspace_id, member_id, due_on, amount_cents)
  select pg_temp.u(9011), current_setting('t.a')::uuid, current_setting('t.owner')::uuid, d, 1000
    from unnest(array['2026-01-31', '2026-02-28', '2026-03-28']::date[]) d;
  update public.expense_schedules set occurrences_done = 3, next_due = '2026-04-28' where id = pg_temp.u(9011);
end $j$;
-- BEGIN UPGRADE 1365_recurring_cost_dates.sql
-- The next day of every live schedule, worked out again by the number of periods it has written: a contract from
-- 31 January that has written 31 January, 28 February and 28 March continues on 30 April. "The first date after the
-- last one" would give it a second March, on the 31st. What is written stays. Only a day within the month is ever lost
-- to a short month, so a schedule whose count and next day name different months (its rows were brought in another way)
-- is left as it is.
update public.expense_schedules s
   set next_due = public.expense_schedule_due(s.starts_on, s.unit, s.every, s.occurrences_done)
 where s.status = 'active' and s.next_due is not null and s.unit in ('month', 'year')
   and s.next_due <> public.expense_schedule_due(s.starts_on, s.unit, s.every, s.occurrences_done)
   and date_trunc('month', s.next_due) =
       date_trunc('month', public.expense_schedule_due(s.starts_on, s.unit, s.every, s.occurrences_done));
-- END UPGRADE
select is((select next_due::text from public.expense_schedules where id = pg_temp.u(9011)), '2026-04-30', 'J: after 28 March comes 30 April');
do $j$ begin perform public.expense_schedule_run(pg_temp.u(9011), '2026-05-31'); end $j$;
select is(pg_temp.periods(pg_temp.u(9011), '2026-05-31'), '01-31=1000 02-28=1000 03-28=1000 04-30=1000 05-31=1000',
  'J: what was written stays, and March is expected once');

-- ── K: categories ──────────────────────────────────────────────────────
do $k$ begin
  alter table public.expense_categories disable trigger expense_categories_rules;
  delete from public.expense_categories where workspace_id = current_setting('t.b')::uuid and code in ('rent', 'subscriptions');
  alter table public.expense_categories enable trigger expense_categories_rules;
  insert into public.expense_categories (workspace_id, code, label) values (current_setting('t.b')::uuid, 'c_loyer', ' Loyer ');
  perform public.expense_categories_seed(current_setting('t.b')::uuid);
end $k$;
select is((select string_agg(code, ' ' order by sort_order) from public.expense_categories
            where workspace_id = current_setting('t.b')::uuid and code in ('rent', 'subscriptions', 'c_loyer')),
  'subscriptions c_loyer', 'K: a business with its own category "Loyer" gets Subscriptions and no second Rent');
-- ── L: a lease writes its periods when it is activated ──────────────────
create function pg_temp.lease(p_n int, p_starts date, p_req int) returns text language sql as $$
  select (pg_temp.say(pg_temp.u(1), format('select public.save_premises_lease_v1(%L, null, 0, %L::jsonb, %L)::text', current_setting('t.a'),
    jsonb_build_object('supplier_id', pg_temp.u(8000 + p_n), 'premises', 'Shop ' || p_n, 'starts_on', p_starts, 'notice_months', 3)::text,
    pg_temp.rq(p_req)))::jsonb) ->> 'id';
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- a charge of a lease from a day on; answers the lease's status, or the refusal
create function pg_temp.term(p_lease text, p_rev int, p_kind text, p_cents int, p_from date, p_req int) returns text language plpgsql as $$
declare v text := pg_temp.say(pg_temp.u(1), format('select public.add_lease_term_v1(%L, %L, %s, %L, %L, %s, 1, %L, %L)::text',
  current_setting('t.a'), p_lease, p_rev, p_kind, '', p_cents, p_from, pg_temp.rq(p_req)));
begin
  return case when left(v, 1) = '{' then v::jsonb ->> 'status' else v end;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- the price of a lease from [p_from]: cents, last day, next due day, status
create function pg_temp.price_from(p_lease text, p_from date) returns text language sql as $$
  select concat_ws('/', amount_cents, coalesce(ends_on::text, 'open'), coalesce(next_due::text, 'none'), status)
    from public.expense_schedules where contract_id = p_lease::uuid and starts_on = p_from;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.written(p_lease text) returns int language sql as $$
  select count(*)::int from public.expense_occurrences o join public.expense_schedules s on s.id = o.schedule_id
   where s.contract_id = p_lease::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $l$ begin
  perform set_config('t.l', pg_temp.lease(12, '2026-01-31', 60), true);
  perform set_config('t.day', public.workspace_today(current_setting('t.a')::uuid)::text, true);
end $l$;
select is(pg_temp.term(current_setting('t.l'), 1, 'rent', 100000, '2026-01-31', 61), 'active', 'L: a rent from 31 January activates the lease');
select is(pg_temp.periods(current_setting('t.l')::uuid, '2026-04-30'), '01-31=100000 02-28=100000 03-31=100000 04-30=100000',
  'L: its past periods stand on the right days when the activation returns');
select is(pg_temp.written(current_setting('t.l')), public.expense_schedule_index('2026-01-31', 'month', 1, current_setting('t.day')::date + 1),
  'L: every period up to today, and none after');
do $l$ begin
  perform pg_temp.match(12, (select id from public.expense_schedules where contract_id = current_setting('t.l')::uuid), '2026-03-31', 100000, 62);
end $l$;
select is(pg_temp.term(current_setting('t.l'), 2, 'rent', 110000, '2026-03-15', 63), 'active', 'L: a new rent from a past day');
select is(pg_temp.periods(current_setting('t.l')::uuid, '2026-05-15'), '01-31=100000 02-28=100000 03-15=110000 03-31=100000 04-15=110000 05-15=110000',
  'L: takes the place of the open periods and leaves the matched one');
select is(pg_temp.price_from(current_setting('t.l'), '2026-01-31'), '100000/2026-03-14/none/ended', 'L: the replaced rent has ended and expects nothing');
do $l$ declare v_before int := pg_temp.written(current_setting('t.l')); begin
  perform pg_temp.say(pg_temp.u(1), format('select public.sweep_expense_schedules(%L)::text', current_setting('t.a')));
  perform set_config('t.added', (pg_temp.written(current_setting('t.l')) - v_before)::text, true);
end $l$;
select is(current_setting('t.added'), '0', 'L: a later sweep adds none');
select is((pg_temp.say(pg_temp.u(1), format('select public.give_lease_notice_v1(%L, %L, 3, %L, %L, %L, %L)::text', current_setting('t.a'),
  current_setting('t.l'), '2026-04-01', '2026-04-30', 'moved', pg_temp.rq(64)))::jsonb) ->> 'status', 'ended', 'L: the lease ended on 30 April');
select is(pg_temp.periods(current_setting('t.l')::uuid, '2099-12-31'), '01-31=100000 02-28=100000 03-15=110000 03-31=100000 04-15=110000',
  'L: no period is expected after its end');
select is(pg_temp.price_from(current_setting('t.l'), '2026-03-15'), '110000/2026-04-30/none/ended', 'L: and the rent in force has ended with it');

-- a change confirmed after the scheduled expenses were switched off: the replaced price expects nothing more, the new
-- one is written by the sweep once they are on again
do $l$ declare v_event uuid; begin
  perform set_config('t.l2', pg_temp.lease(13, '2026-01-31', 65), true);
  perform pg_temp.term(current_setting('t.l2'), 1, 'service_charge_advance', 5000, '2026-01-31', 66);
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (current_setting('t.a')::uuid, 'lease_change', 'submitted', current_setting('t.owner')::uuid, current_setting('t.owner')::uuid,
    jsonb_build_object('fn', 'add_term', 'lease_id', current_setting('t.l2'), 'kind', 'service_charge_advance', 'label', '',
      'new_amount_cents', 6000, 'every_months', 1, 'effective_from', '2026-03-31'), 'pending') returning id into v_event;
  update public.workspaces set feature_flags = feature_flags || '{"scheduledExpenses": false}' where id = current_setting('t.a')::uuid;
  update public.events set status = 'confirmed' where id = v_event;
end $l$;
select is(pg_temp.periods(current_setting('t.l2')::uuid, '2099-12-31'), '01-31=5000 02-28=5000',
  'L: a change confirmed while the scheduled expenses are off writes no period');
do $l$ begin
  update public.workspaces set feature_flags = feature_flags || '{"scheduledExpenses": true}' where id = current_setting('t.a')::uuid;
  perform pg_temp.say(pg_temp.u(1), format('select public.sweep_expense_schedules(%L)::text', current_setting('t.a')));
end $l$;
select is(pg_temp.periods(current_setting('t.l2')::uuid, '2026-04-30'), '01-31=5000 02-28=5000 03-31=6000 04-30=6000',
  'L: switched on again, the sweep writes them at the new price');
do $l$ begin
  perform pg_temp.say(pg_temp.u(1), format('select public.settle_lease_charges_v1(%L, %L, 3, %L, %L, 20000, %L, %L)::text', current_setting('t.a'),
    current_setting('t.l2'), '2026-02-01', '2026-03-31', '2026-04-15', pg_temp.rq(68)));
end $l$;
select is(pg_temp.periods(current_setting('t.l2')::uuid, '2026-04-30'), '01-31=5000 02-28=5000 03-31=6000 04-15=9000 04-30=6000',
  'L: a settlement of 200.00 against 110.00 of advances has its period of 90.00 when it returns');

-- ── M: who reads ────────────────────────────────────────────────────────
-- the contract of section B, made by the owner, with its five periods; the own schedule of the member 2 with one period;
-- the lease of section L with its two rents; and a rented room with two periods
do $m$ begin
  insert into public.expense_schedules (id, workspace_id, member_id, title, amount_cents, starts_on, unit, every, status, next_due)
  select pg_temp.u(9020), workspace_id, id, 'Own outlay', 700, '2026-06-01', 'month', 1, 'ended', null
    from public.members where user_id = pg_temp.u(2) and workspace_id = current_setting('t.a')::uuid;
  insert into public.expense_occurrences (schedule_id, workspace_id, member_id, due_on, amount_cents)
  select id, workspace_id, member_id, '2026-06-01', 700 from public.expense_schedules where id = pg_temp.u(9020);
  insert into public.levels (id, workspace_id, name, kind) values (pg_temp.u(9030), current_setting('t.a')::uuid, 'Rented', 'external');
  insert into public.offices (id, workspace_id, level_id, name, x, y, w, h)
  values (pg_temp.u(9031), current_setting('t.a')::uuid, pg_temp.u(9030), 'Studio', 0, 0, 10, 10);
  insert into public.room_rentals (id, workspace_id, office_id, supplier_id, available_from, available_until, cost_kind, cost_cents,
    period, currency, status)
  values (pg_temp.u(9032), current_setting('t.a')::uuid, pg_temp.u(9031), pg_temp.u(8014), '2026-06-01', '2026-07-31', 'fixed_per_period',
    30000, 'month', 'EUR', 'active');
end $m$;
-- what the person [p_user] reads, as schedules/periods: the contract, the own schedule, the lease, the room
create function pg_temp.reads(p_user int) returns text language sql as $$
  select pg_temp.say(pg_temp.u(p_user), format('select string_agg(
      (select count(*) from public.expense_schedules s where coalesce(s.contract_id, s.id) = x.id) || ''/'' ||
      (select count(*) from public.expense_occurrences o where o.schedule_id = any (x.schedules)), '' '' order by x.n)
    from (values %s) x (n, id, schedules)',
    (select string_agg(format('(%s, %L::uuid, %L::uuid[])', c.n, c.id,
              (select array_agg(s.id) from public.expense_schedules s where coalesce(s.contract_id, s.id) = c.id)), ', ' order by c.n)
       from (values (1, pg_temp.u(9001)), (2, pg_temp.u(9020)), (3, current_setting('t.l')::uuid), (4, pg_temp.u(9032))) c (n, id))));
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.reads(4), '2/5 0/0 0/0 0/0', 'M: who manages the purchases reads the contracts of the business, whoever made them, and no other schedule');
select is(pg_temp.reads(5), '0/0 0/0 0/0 0/0', 'M: a member without such a right reads none');
select is(pg_temp.reads(3), '0/0 0/0 0/0 0/0', 'M: nor does another business');
select is(pg_temp.reads(2), '2/5 1/1 2/5 1/2', 'M: who approves expenses reads them all, with the lease and the room');
select is(pg_temp.reads(1), '2/5 1/1 2/5 1/2', 'M: so does the owner');
select is((select string_agg(pg_temp.say(pg_temp.u(x.usr), format('select public.reads_business_contract(%L)::text', x.id)), ' ' order by x.n)
  from (values (1, 4, pg_temp.u(9001)), (2, 4, (select id from public.expense_schedules where contract_id = pg_temp.u(9032))),
               (3, 4, pg_temp.u(9999)), (4, 5, pg_temp.u(9001)), (5, 3, pg_temp.u(9001))) x (n, usr, id)),
  'true false false false false', 'M: the rule answers yes for a contract of the business to who manages its purchases, no in every other case');

select is((select count(*) from public.ledger_entries), (select ledger from seed), 'N: no entry was written on any member''s account');

select * from finish();
rollback;
