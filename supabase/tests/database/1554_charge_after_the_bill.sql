-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A charge taken after the bill of its month goes onto the next bill, once: at once, after a wait, for two months billed ahead, beside a
-- month with only its fee billed, after a voided and a corrected bill, over a change of the VAT rate, for packages and half-day books and a
-- shared cost, and for somebody who left. The list finds what stands on no bill, and its action bills it once.
-- Rolled back.
begin;
select no_plan();

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005803' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the month n after the one that runs, as YYYY-MM
create function pg_temp.mo(n int) returns text language sql stable as $$
  select to_char(date_trunc('month', public.workspace_today(pg_temp.u(100))) + make_interval(months => n), 'YYYY-MM');
$$;
-- p_sql as user n: its single answer as text, or 'ERR <sqlstate>'
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || ' ' || sqlerrm || ' ' || coalesce(d, '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
grant execute on function pg_temp.run_as(int, text), pg_temp.u(int), pg_temp.mo(int) to authenticated;
-- the bill of member m for the month n, as the owner makes it
create function pg_temp.bill(m int, n int, p_kind text default 'usage', p_replaces uuid default null) returns uuid language plpgsql as $f$
begin
  return pg_temp.run_as(1, format('select public.create_invoice(%L, %L, %L, %L, false, %L, true)',
    pg_temp.u(100), pg_temp.u(m), pg_temp.mo(n), p_replaces, p_kind))::uuid;
end $f$;
-- a drink of member m, recorded by user n for the month that runs; answers its entry
create function pg_temp.drink(n int, m int) returns uuid language plpgsql as $f$
declare v uuid;
begin
  v := (pg_temp.run_as(n, format('select public.record_service_charge_v1(%L, gen_random_uuid(), %L, %L, 1, %L, 250)',
    pg_temp.u(100), pg_temp.u(m), pg_temp.u(301), pg_temp.mo(0)))::jsonb ->> 'id')::uuid;
  -- the person says yes where the space asks them
  if not exists (select 1 from public.ledger_entries where event_id = v) then
    perform pg_temp.run_as(m - 200, format('select public.respond_to_event(%L, true)', v));
  end if;
  return v;
end $f$;
-- the same, asked for and not accepted yet
create function pg_temp.asked(m int) returns uuid language plpgsql as $f$
begin
  return pg_temp.run_as(m - 200, format('select public.record_service_charge(%L, %L, %L, 1, %L)', pg_temp.u(100), pg_temp.u(m), pg_temp.u(301), pg_temp.mo(0)))::uuid;
end $f$;
-- the owner says yes to p_event
create function pg_temp.yes(p_event uuid) returns void language plpgsql as $f$
declare v text := pg_temp.run_as(1, format('select public.respond_to_event(%L, true)', p_event));
begin
  if v like 'ERR%' then raise exception '%', v; end if;
end $f$;
-- the month an accepted request is billed in
create function pg_temp.billed_in(p_event uuid) returns text language sql as $$
  select string_agg(period, ',' order by period) from public.ledger_entries where event_id = p_event $$;
-- what the list says of member m: state, month and next month
create function pg_temp.listed(m int) returns text language sql as $$
  select coalesce(string_agg(c ->> 'state' || ' ' || (c ->> 'period') || ' ' || (c ->> 'to_period'), ',' order by c ->> 'state' collate "C"), 'none')
    from jsonb_array_elements(pg_temp.run_as(1, format('select public.charges_without_bill_v1(%L)', pg_temp.u(100)))::jsonb -> 'charges') c
   where c ->> 'member_id' = pg_temp.u(m)::text $$;
-- the drinks a bill holds: how many, their amount and their rate
create function pg_temp.held(p_invoice uuid) returns text language sql as $$
  select count(*) || '/' || coalesce(sum((l ->> 'amount_cents')::int), 0) || '/' || coalesce(max(trim_scale((l ->> 'vat_percent')::numeric)), 0)
    from public.invoices i cross join lateral jsonb_array_elements(i.lines) l where i.id = p_invoice and l ->> 'kind' = 'service';
$$;
-- what the statement of member m says for month n, below zero for what is to pay
create function pg_temp.said(m int, n int) returns int language sql as $$
  select pg_temp.run_as(1, format('select public.member_statement(%L, %L) ->> ''credits_cents''', pg_temp.u(m), pg_temp.mo(n)))::int $$;

do $setup$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'after' || n || '@deskilo.test', '', now(), now(), now()
    from generate_series(1, 9) n;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, address, legal_id, vat_regime, vat_id, booking_rules, feature_flags)
  values (pg_temp.u(100), 'After the bill', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Pilote', 'Pezenas', '34120', '1 rue du Pilote, 34120 Pezenas', '30326504500014',
          'vat_registered', 'FR40303265045',
          '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1}',
          '{"moneyTab": true, "invoicing": true, "services": true, "usageInvoices": true, "subscriptionInvoices": true, "invoiceSettlement": true, "carnets": true, "packages": true, "roomRentals": true, "expenseRepartition": true}');
  update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(100);
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at, status)
  select pg_temp.u(200 + n), pg_temp.u(100), pg_temp.u(n), n = 1, n = 1, now() - interval '400 days', 'active' from generate_series(1, 9) n
  on conflict (id) do nothing;
  update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '2 rue du Port', city = 'Pezenas', postal_code = '34120', country_code = 'FR'
   where id in (select pg_temp.u(n) from generate_series(1, 9) n);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
  values (pg_temp.u(311), pg_temp.u(100), 'Normal', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
  insert into public.services (id, workspace_id, name, price_cents, active) values (pg_temp.u(301), pg_temp.u(100), 'Drink', 250, true);
end $setup$;

-- ── one drink after the bill ─────────────────────────────────────────────
create temp table t (k text primary key, id uuid, n int);
grant all on t to authenticated;
insert into t select 'before', pg_temp.drink(1, 202);
insert into t select 'jan', pg_temp.bill(202, 0);
insert into t (k, n) select 'said', pg_temp.said(202, 0);
insert into t select 'after', pg_temp.drink(1, 202);
select is(pg_temp.held((select id from t where k = 'jan')), '1/250/20', 'the bill of the month holds the drink taken before it');
select is((select period from public.ledger_entries where event_id = (select id from t where k = 'after')), pg_temp.mo(1), 'the drink after the bill is of the next month');
select is(pg_temp.said(202, 0), (select n from t where k = 'said'), 'the statement of the billed month stays as the bill says');
insert into t select 'feb', pg_temp.bill(202, 1);
select is(pg_temp.held((select id from t where k = 'feb')), '1/250/20', 'the next bill holds it once');
select is((select l -> 'text' -> 'values' ->> 'day' from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
            where i.id = (select id from t where k = 'feb') and l ->> 'kind' = 'service'),
  public.workspace_today(pg_temp.u(100))::text, 'and its line says the day it was taken');
select is((select occurred_on from public.ledger_entries where event_id = (select id from t where k = 'after')), public.workspace_today(pg_temp.u(100)), 'so does the entry');
select is(pg_temp.said(202, 1), -250, 'the statement of the next month says the same amount as its bill');
select is((select occurred_on from public.ledger_entries where event_id = (select id from t where k = 'before')), null, 'a drink on the bill of its own month reads as it always did');
insert into t select 'third', pg_temp.drink(1, 202);
select is(pg_temp.billed_in((select id from t where k = 'third')), pg_temp.mo(2), 'two months billed ahead: the third one takes it');
select is(pg_temp.listed(202), 'none', 'nothing of this person is without a bill');

-- ── asked for before the bill, accepted after it ─────────────────────────
insert into t select 'waits', pg_temp.asked(203);
select is(pg_temp.billed_in((select id from t where k = 'waits')), null, 'a request that waits is no entry yet');
insert into t select 'jan3', pg_temp.bill(203, 0);
select lives_ok($$ select pg_temp.yes((select id from t where k = 'waits')) $$, 'it is accepted after the bill went out');
select is((select (payload ->> 'period') || ' ' || (payload ->> 'wanted_period') || ' ' || (payload ->> 'day') from public.events where id = (select id from t where k = 'waits')),
  pg_temp.mo(1) || ' ' || pg_temp.mo(0) || ' ' || public.workspace_today(pg_temp.u(100)), 'the request says the month of the bill and its own day');
insert into t select 'feb3', pg_temp.bill(203, 1);
select is(pg_temp.held((select id from t where k = 'jan3')) || ' ' || pg_temp.held((select id from t where k = 'feb3')), '0/0/0 1/250/20', 'and stands on the next bill, once');

-- ── the bill of the fee is no bill of the use ────────────────────────────
insert into t select 'fee', pg_temp.bill(204, 0, 'subscription');
insert into t select 'with fee', pg_temp.drink(1, 204);
select is(pg_temp.billed_in((select id from t where k = 'with fee')), pg_temp.mo(0), 'a month with only its fee billed takes the drink');
insert into t select 'use', pg_temp.bill(204, 0, 'usage');
select is(pg_temp.held((select id from t where k = 'use')), '1/250/20', 'on the bill for its use');

-- ── a voided and a corrected bill ────────────────────────────────────────
insert into t select 'void', pg_temp.bill(205, 0);
select is(left(pg_temp.run_as(1, format('select public.void_invoice(%L)', (select id from t where k = 'void'))), 3) = 'ERR', false, 'the bill is voided');
insert into t select 'free', pg_temp.drink(1, 205);
select is(pg_temp.billed_in((select id from t where k = 'free')), pg_temp.mo(0), 'a voided bill frees its month');
insert into t select 'first', pg_temp.bill(205, 0);
insert into t select 'second', pg_temp.bill(205, 0, 'usage', (select id from t where k = 'first'));
select is(pg_temp.held((select id from t where k = 'second')), '1/250/20', 'a corrected bill holds what the first one held');
insert into t select 'behind', pg_temp.drink(1, 205);
select is(pg_temp.billed_in((select id from t where k = 'behind')), pg_temp.mo(1), 'and closes its month again');
select set_config('deskilo.invoice_unseen', (select id::text from t where k = 'second'), true);
select is(public.member_open_charge_period(pg_temp.u(205), pg_temp.mo(0)), pg_temp.mo(0), 'while a replacement is worked out the month is open');
select set_config('deskilo.invoice_unseen', '', true);

-- ── packages, half-day books, a shared cost and a room ───────────────────
insert into public.packages (id, workspace_id, name, days, price_cents) values (pg_temp.u(401), pg_temp.u(100), 'Five days', 5, 5000);
insert into public.credit_products (id, workspace_id, name, half_days, price_cents) values (pg_temp.u(402), pg_temp.u(100), 'Ten half-days', 10, 9000);
update public.members set overage_policy = 'package' where id = pg_temp.u(206);
insert into t select 'jan6', pg_temp.bill(206, 0);
select unalike(pg_temp.run_as(6, format('select public.buy_package(%L, %L)', pg_temp.u(100), pg_temp.u(401))), 'ERR%', 'a package is bought after the bill');
select unalike(pg_temp.run_as(1, format('select public.sell_credit(%L, %L, %L)', pg_temp.u(100), pg_temp.u(206), pg_temp.u(402))), 'ERR%', 'and a half-day book sold');
insert into public.expense_repartitions (id, workspace_id, title, amount_cents, method, period, shares)
  values (pg_temp.u(403), pg_temp.u(100), 'Heating', 700, 'custom', pg_temp.mo(0), jsonb_build_array(jsonb_build_object('member_id', pg_temp.u(206), 'amount_cents', 700)));
select public.apply_expense_repartition(pg_temp.u(403));
select is((select string_agg(amount_cents || ' ' || period || ' ' || vat_percent::int, ',' order by amount_cents) from public.ledger_entries where member_id = pg_temp.u(206)),
  '700 ' || pg_temp.mo(1) || ' 20,5000 ' || pg_temp.mo(1) || ' 20,9000 ' || pg_temp.mo(1) || ' 20', 'all three stand in the next month at the rate of today');
select is((select period from public.quota_extensions where member_id = pg_temp.u(206)), pg_temp.mo(0), 'the days bought are of this month');
insert into public.levels (id, workspace_id, name, sort_order, kind) values (pg_temp.u(501), pg_temp.u(100), 'Next door', 1, 'external');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values (pg_temp.u(502), pg_temp.u(100), pg_temp.u(501), 'Studio', 0, 0, 10, 10);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(503), pg_temp.u(100), 'S1', 'Neighbour');
insert into public.room_rentals (id, workspace_id, office_id, supplier_id, available_from, currency, status)
  values (pg_temp.u(504), pg_temp.u(100), pg_temp.u(502), pg_temp.u(503), '2026-01-01', 'EUR', 'active');
insert into public.room_rental_audience (workspace_id, rental_id, member_id) values (pg_temp.u(100), pg_temp.u(504), pg_temp.u(206));
insert into public.room_rental_fees (workspace_id, rental_id, unit, fee_cents) values (pg_temp.u(100), pg_temp.u(504), 'day', 1200);
insert into public.reservations (id, workspace_id, member_id, office_id, starts_at, ends_at, status, space_label)
  values (pg_temp.u(505), pg_temp.u(100), pg_temp.u(206), pg_temp.u(502), now(), now() + interval '1 minute', 'reserved', 'Studio');
select is((select string_agg(le.period || ' ' || rc.period || ' ' || (le.occurred_on = public.workspace_today(pg_temp.u(100)))::text, ',')
             from public.reservation_charges rc join public.ledger_entries le on le.id = rc.ledger_charge_id where rc.reservation_id = pg_temp.u(505)),
  pg_temp.mo(1) || ' ' || pg_temp.mo(1) || ' true', 'a room booked after the bill is billed next month and keeps its day');
insert into t select 'feb6', pg_temp.bill(206, 1);
select is((select total_cents from public.invoices where id = (select id from t where k = 'feb6')), -pg_temp.said(206, 1), 'its bill and its statement agree');

-- ── the rate of the day, over a change at the turn of the month ──────────
insert into t select 'jan9', pg_temp.bill(209, 0);
insert into t select 'dear', pg_temp.drink(1, 209);
update public.vat_rates set percent = 10 where workspace_id = pg_temp.u(100) and is_default;
insert into t select 'feb9', pg_temp.bill(209, 1);
select is(pg_temp.held((select id from t where k = 'feb9')), '1/250/20', 'the drink keeps the rate of its day when the rate is another one by its bill');
update public.vat_rates set percent = 20 where workspace_id = pg_temp.u(100) and is_default;

-- ── somebody who left ────────────────────────────────────────────────────
insert into t select 'leaves', pg_temp.asked(207);
insert into t select 'jan7', pg_temp.bill(207, 0);
update public.members set status = 'exited' where id = pg_temp.u(207);
select pg_temp.yes((select id from t where k = 'leaves'));
select is(pg_temp.billed_in((select id from t where k = 'leaves')), pg_temp.mo(0), 'no later bill comes: the charge stays in its month');
select is(split_part(pg_temp.listed(207), ' ', 1), 'left', 'and the list names it with its reason');
create temp table a (k text primary key, v jsonb);
-- the action on every listed charge of member m, under request n
create function pg_temp.act(m int, n int) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.charges_to_next_bill_v1(%L, %L, %L)', pg_temp.u(100), pg_temp.u(n),
    (select array_agg(id) from public.ledger_entries where member_id = pg_temp.u(m) and kind = 'charge')))::jsonb $$;
select is(pg_temp.act(207, 901) ->> 'moved', '0', 'the action leaves it');
insert into t select 'last', pg_temp.bill(207, 0, 'usage', (select id from t where k = 'jan7'));
select is(pg_temp.held((select id from t where k = 'last')) || ' ' || pg_temp.listed(207), '1/250/20 none', 'the corrected last bill takes it');

-- ── what is old: the list and its action ─────────────────────────────────
insert into t select 'on it', pg_temp.drink(1, 208);
insert into t select 'jan8', pg_temp.bill(208, 0);
select is(pg_temp.listed(208), 'none', 'a drink on the bill is not in the list');
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent, created_at)
  values (pg_temp.u(100), pg_temp.u(208), 'charge', 'service', 300, 'Drink x1', pg_temp.mo(0), 20, now() + interval '1 minute');
select is(pg_temp.listed(208), 'ready ' || pg_temp.mo(0) || ' ' || pg_temp.mo(1), 'an old one booked after the bill is, though the bill has a line like it');
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent, created_at)
  values (pg_temp.u(100), pg_temp.u(208), 'charge', 'service', 40, 'Print', pg_temp.mo(0), 20, now() - interval '1 minute');
select alike(pg_temp.listed(208), 'check %,ready %', 'one booked before the bill that has no line for it is to be checked');
select alike(pg_temp.run_as(8, format('select public.charges_without_bill_v1(%L)', pg_temp.u(100))), 'ERR DKN01%', 'the list is for whoever issues bills');
select alike(pg_temp.run_as(8, format('select public.charges_to_next_bill_v1(%L, gen_random_uuid(), array[gen_random_uuid()])', pg_temp.u(100))), 'ERR DKN01%', 'so is its action');
insert into t (k, n) select 'credit', (pg_temp.run_as(1, format('select public.member_account(%L)', pg_temp.u(208)))::jsonb ->> 'credit_cents')::int;
insert into a select 'once', pg_temp.act(208, 902);
insert into a select 'same', pg_temp.act(208, 903);
select is((select v ->> 'moved' from a where k = 'once') || ' ' || (select v ->> 'moved' from a where k = 'same'), '2 0', 'the action twice moves each charge once');
select is(pg_temp.said(208, 0) || ' ' || pg_temp.said(208, 1), '-250 -340', 'the billed month says its bill again, the next one what was moved');
select is((pg_temp.run_as(1, format('select public.member_account(%L)', pg_temp.u(208)))::jsonb ->> 'credit_cents')::int, (select n from t where k = 'credit'), 'and no money appears on the account');
insert into t select 'feb8', pg_temp.bill(208, 1);
select is(pg_temp.held((select id from t where k = 'feb8')) || ' ' || pg_temp.listed(208), '2/340/20 none', 'the next bill holds them once and the list is empty');
insert into t select 'jan8b', pg_temp.bill(208, 0, 'usage', (select id from t where k = 'jan8'));
select is(pg_temp.held((select id from t where k = 'jan8b')), '1/250/20', 'a correction of the old bill does not take them back');
select is((select count(*)::int from public.ledger_charge_moves where actor_member_id = pg_temp.u(201) and moved_at is not null and member_id = pg_temp.u(208)), 2, 'who did it and when is kept');
insert into t select 'old', pg_temp.bill(208, -3);
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent, occurred_on, created_at)
  values (pg_temp.u(100), pg_temp.u(208), 'charge', 'service', 60, 'Locked', pg_temp.mo(-3), 20, (pg_temp.mo(-3) || '-10')::date, now() + interval '1 minute');
insert into public.book_periods (workspace_id, period_from, period_to, reason)
  values (pg_temp.u(100), (pg_temp.mo(-3) || '-01')::date, (pg_temp.mo(-2) || '-01')::date - 1, 'owner');
select is(split_part(pg_temp.listed(208), ' ', 1), 'closed', 'a charge of a closed month is listed as such');
select is(pg_temp.act(208, 904) ->> 'moved', '0', 'and not touched');

-- ── what the form asks ───────────────────────────────────────────────────
select is(pg_temp.run_as(2, format('select public.member_charge_month_v1(%L, %L, %L)', pg_temp.u(100), pg_temp.u(202), pg_temp.mo(0)))::jsonb,
  jsonb_build_object('period', pg_temp.mo(0), 'bill_period', pg_temp.mo(2)), 'a person is told the month of the bill beforehand');
select alike(pg_temp.run_as(2, format('select public.member_charge_month_v1(%L, %L, %L)', pg_temp.u(100), pg_temp.u(203), pg_temp.mo(0))), 'ERR DKN01%', 'and not the one of somebody else');
select * from finish();
rollback;
