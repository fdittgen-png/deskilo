-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What is still to pay comes first and is reached to the end, also behind many paid bills, with equal and with missing due dates and with a
-- payment between two pages; the paid ones are a list of their own with the day of payment; the totals are the ones of every open bill.
-- Rolled back.
begin;
select no_plan();

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005804' || lpad(n::text, 4, '0'))::uuid;
$$;
-- p_sql as user n: its single answer as text, or 'ERR <sqlstate>'
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate || ' ' || sqlerrm;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- one page of p_list as user n; p_next is what the page before said, p_supplier the only supplier asked for
create function pg_temp.page(n int, p_list text, p_next jsonb default null, p_limit int default 50, p_kind text default null, p_supplier uuid default null)
returns jsonb language sql as $$
  select pg_temp.run_as(n, format('select public.purchase_payables_page_v2(%L, %L, %L, %L, %s, %L, %L, %L)', pg_temp.u(100), p_list, p_kind, p_supplier,
    p_limit, p_next ->> 'day', p_next ->> 'created', p_next ->> 'id'))::jsonb $$;
-- the numbers of the bills on a page, in its order
create function pg_temp.numbers(p jsonb) returns text language sql as $$
  select coalesce(string_agg(r -> 'purchase' ->> 'original_reference', ' ' order by o), 'none') from jsonb_array_elements(p -> 'rows') with ordinality x(r, o) $$;
-- every page after another, p_size at a time: the numbers in the order they came
create function pg_temp.walk(n int, p_list text, p_size int) returns text language plpgsql as $f$
declare v jsonb; v_next jsonb; v_all text := ''; v_pages int := 0;
begin
  loop
    v := pg_temp.page(n, p_list, v_next, p_size);
    v_all := v_all || ' ' || pg_temp.numbers(v);
    v_next := nullif(v -> 'next', 'null'::jsonb);
    v_pages := v_pages + 1;
    exit when v_next is null or v_pages > 200;
  end loop;
  return trim(v_all);
end $f$;
-- what a page says is owed: kind, currency, what is left, what of it is held, how many
create function pg_temp.owed(p jsonb) returns text language sql as $$
  select coalesce(string_agg(concat_ws('/', t ->> 'creditor_kind', t ->> 'currency', t ->> 'remaining_cents', t ->> 'held_cents', t ->> 'count'), ' ' order by o), 'none')
    from jsonb_array_elements(p -> 'totals') with ordinality x(t, o) $$;
-- a bill n of a supplier, or a claim of a member; all are made at the same moment, so among equal days the number decides
create function pg_temp.bill(n int, p_ref text, p_supplier uuid, p_member uuid, p_cents bigint, p_due date, p_state text default 'open', p_currency text default 'EUR')
returns void language plpgsql as $f$
begin
  insert into public.purchase_documents (id, workspace_id, kind, state, original_reference, currency, submitter_member_id, decided_by_member_id, payer_kind, payer_member_id, supplier_id)
  values (pg_temp.u(1000 + n), pg_temp.u(100), case when p_member is null then 'bill' else 'member_receipt' end, 'approved', p_ref, p_currency, pg_temp.u(203), pg_temp.u(203),
          case when p_member is null then 'unpaid' else 'member' end, p_member, p_supplier);
  insert into public.purchase_obligations (id, workspace_id, purchase_id, creditor_kind, creditor_member_id, creditor_supplier_id, amount_cents, currency, due_on, state)
  values (pg_temp.u(3000 + n), pg_temp.u(100), pg_temp.u(1000 + n), case when p_member is null then 'supplier' else 'member' end, p_member, p_supplier,
          p_cents, p_currency, p_due, p_state);
end $f$;
-- the owner pays p_cents of bill n on p_day
create function pg_temp.pay(n int, p_cents bigint, p_day date) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.record_supplier_payment_v1(%L, %L, %s, %s, %L, %L, ''bank_transfer'', ''wire'')', pg_temp.u(100), pg_temp.u(3000 + n),
    p_cents, (select revision from public.purchase_obligations where id = pg_temp.u(3000 + n)), gen_random_uuid(), p_day)) $$;
grant execute on all functions in schema pg_temp to authenticated;

do $setup$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'topay' || n || '@deskilo.test', '', now(), now(), now()
    from generate_series(1, 4) n;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
  values (pg_temp.u(100), 'To pay', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"moneyTab": true, "purchases": true, "supplyExpenses": true}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at, status)
  select pg_temp.u(200 + n), pg_temp.u(100), pg_temp.u(n), n = 1, n = 1, now() - interval '400 days', 'active' from generate_series(1, 3) n
  on conflict (id) do nothing;
  insert into public.suppliers (id, workspace_id, supplier_number, name)
  values (pg_temp.u(401), pg_temp.u(100), 'S-1', 'Paid up'), (pg_temp.u(402), pg_temp.u(100), 'S-2', 'Still owed');
end $setup$;

-- ── sixty paid bills and one old open one ────────────────────────────────
select pg_temp.bill(n, 'P' || lpad(n::text, 2, '0'), pg_temp.u(401), null, 1000, public.workspace_today(pg_temp.u(100)) - 5) from generate_series(1, 60) n;
select is((select count(*)::int || coalesce(' ' || min(left(v, 200)), '') from generate_series(1, 60) n cross join lateral (select pg_temp.pay(n, 1000, public.workspace_today(pg_temp.u(100)) - n) as v) p where v like 'ERR%'), '0', 'sixty bills are paid');
select pg_temp.bill(0, 'OLD', pg_temp.u(402), null, 5000, public.workspace_today(pg_temp.u(100)) - 90);
select is(position('OLD' in pg_temp.numbers(pg_temp.run_as(1, format('select public.purchase_payables_page_v1(%L)', pg_temp.u(100)))::jsonb)), 0,
  'the page of released apps keeps its order: the old bill is behind the paid ones');
select is(pg_temp.numbers(pg_temp.page(1, 'open')), 'OLD', 'the open bill stands first, and alone');
select is(pg_temp.owed(pg_temp.page(1, 'open')), 'supplier/EUR/5000/0/1', 'only it is owed');
select is(pg_temp.owed(pg_temp.page(1, 'open', null, 50, null, pg_temp.u(401))) || ' ' || pg_temp.numbers(pg_temp.page(1, 'open', null, 50, null, pg_temp.u(401))), 'none none',
  'a supplier with only paid bills owes nothing');
select is(pg_temp.numbers(pg_temp.page(1, 'paid', null, 3)), 'P01 P02 P03', 'the last paid stands first among the paid ones');
select is(pg_temp.page(1, 'paid', null, 1) -> 'rows' -> 0 ->> 'paid_on', (public.workspace_today(pg_temp.u(100)) - 1)::text, 'with its day of payment');
select is(array_length(string_to_array(pg_temp.walk(1, 'paid', 7), ' '), 1) || ' ' ||
  (select count(distinct x) from unnest(string_to_array(pg_temp.walk(1, 'paid', 7), ' ')) x), '60 60', 'every paid one comes once');

-- ── a payment in parts, taken back ───────────────────────────────────────
select pg_temp.pay(0, 2000, public.workspace_today(pg_temp.u(100)));
select is(pg_temp.numbers(pg_temp.page(1, 'open')) || ' ' || pg_temp.owed(pg_temp.page(1, 'open')), 'OLD supplier/EUR/3000/0/1', 'a bill paid in part is open with what is left');
select pg_temp.pay(0, 3000, public.workspace_today(pg_temp.u(100)));
select is(pg_temp.numbers(pg_temp.page(1, 'open')) || ' ' || pg_temp.numbers(pg_temp.page(1, 'paid', null, 1)), 'none OLD', 'paid in full it changes the list');
select pg_temp.run_as(1, format('select public.reverse_purchase_allocation_v1(%L, %L, %s, ''wrong account'', %L)', pg_temp.u(100),
  (select id from public.purchase_settlement_allocations where obligation_id = pg_temp.u(3000) and amount_cents = 3000),
  (select revision from public.purchase_obligations where id = pg_temp.u(3000)), gen_random_uuid()));
select is(pg_temp.numbers(pg_temp.page(1, 'open')) || ' ' || pg_temp.owed(pg_temp.page(1, 'open')), 'OLD supplier/EUR/3000/0/1', 'a payment taken back puts it among the open ones again');

-- ── the order of the open ones ───────────────────────────────────────────
select pg_temp.bill(70 + n, 'E' || n, pg_temp.u(402), null, 100, public.workspace_today(pg_temp.u(100)) + 10) from generate_series(1, 5) n;
select pg_temp.bill(80 + n, 'N' || n, pg_temp.u(402), null, 100, null) from generate_series(1, 4) n;
select pg_temp.bill(90, 'SOON', pg_temp.u(402), null, 100, public.workspace_today(pg_temp.u(100)) + 1);
select pg_temp.bill(91, 'HELD', pg_temp.u(402), null, 700, public.workspace_today(pg_temp.u(100)) + 2, 'held');
select pg_temp.bill(92, 'GONE', pg_temp.u(402), null, 900, public.workspace_today(pg_temp.u(100)) - 200, 'cancelled');
select pg_temp.bill(93, 'CHF', pg_temp.u(402), null, 250, public.workspace_today(pg_temp.u(100)) + 3, 'open', 'CHF');
select pg_temp.bill(94, 'MINE', null, pg_temp.u(202), 400, public.workspace_today(pg_temp.u(100)) + 4);
select pg_temp.bill(95, 'OTHER', null, pg_temp.u(203), 600, public.workspace_today(pg_temp.u(100)) + 5);
select is(pg_temp.walk(1, 'open', s), 'OLD SOON HELD CHF MINE OTHER E1 E2 E3 E4 E5 N1 N2 N3 N4', 'the oldest due date first, each once, by pages of ' || s)
  from unnest(array[1, 2, 3, 4, 50]) s;
select is(pg_temp.owed(pg_temp.page(1, 'open', null, 1)), 'member/EUR/1000/0/2 supplier/CHF/250/0/1 supplier/EUR/4700/700/12',
  'the first page says what every open bill together leaves, each currency apart');
select is(pg_temp.numbers(pg_temp.page(1, 'open', null, 50, 'member')) || ' ' || pg_temp.owed(pg_temp.page(1, 'open', null, 50, 'member')), 'MINE OTHER member/EUR/1000/0/2', 'one kind of creditor alone');
select is(position('GONE' in pg_temp.walk(1, 'paid', 50) || pg_temp.walk(1, 'open', 50)), 0, 'a cancelled one is neither owed nor paid');

-- ── a payment between two pages ──────────────────────────────────────────
create temp table seen as select pg_temp.page(1, 'open', null, 8) as v;
select is(pg_temp.numbers((select v from seen)), 'OLD SOON HELD CHF MINE OTHER E1 E2', 'the first page ends among equal due dates');
select pg_temp.pay(72, 100, public.workspace_today(pg_temp.u(100)));
select is(pg_temp.numbers(pg_temp.page(1, 'open', (select v -> 'next' from seen), 50)), 'E3 E4 E5 N1 N2 N3 N4', 'the bill the page ended with is paid: no open one is lost');

-- ── who sees what ────────────────────────────────────────────────────────
select is(pg_temp.walk(2, 'open', 1) || ' ' || pg_temp.owed(pg_temp.page(2, 'open')), 'MINE member/EUR/400/0/1', 'a member sees their own claim, and its total alone');
select is(pg_temp.walk(2, 'paid', 50), 'none', 'and no paid bill of a supplier');
select is(pg_temp.numbers(pg_temp.page(2, 'open', null, 50, null, pg_temp.u(402))), 'none', 'nor by asking for the supplier');
select alike(pg_temp.run_as(4, format('select public.purchase_payables_page_v2(%L)', pg_temp.u(100))), 'ERR DKN02%', 'somebody from outside is refused');
select alike(pg_temp.run_as(1, format('select public.purchase_payables_page_v2(%L, ''all'')', pg_temp.u(100))), 'ERR DKN02%', 'a list nobody knows is refused');
select alike(pg_temp.run_as(1, format('select public.purchase_payables_page_v2(%L, p_after_id => %L)', pg_temp.u(100), pg_temp.u(1))), 'ERR DKN02%', 'half a cursor is refused');
select ok(not has_function_privilege('anon', 'public.purchase_payables_page_v2(uuid, text, text, uuid, integer, date, timestamptz, uuid)', 'execute'), 'nobody reads it without an account');
select is((select count(*)::int from public.purchase_obligations o cross join lateral public.purchase_obligation_standing(o) s
  where o.workspace_id = pg_temp.u(100) and o.state <> 'cancelled' and s.left_cents is distinct from (public.purchase_obligation_json(o) ->> 'remaining_cents')::bigint), 0,
  'what the list goes by is what each bill says');
select * from finish();
rollback;
