-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- 1456 -- the fee of a payment provider follows the VAT of the business: its status on the day of the fee, and what the
-- business said about the provider. One business with fees of three providers in March, a fee in dollars, and a January
-- file and a closed February from before the migration. Rolled back.
begin;
select plan(39);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0001456' || lpad(n::text, 5, '0'))::uuid $$;

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(n),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','u' || n || '@fees.test','',now(),now(),now()
  from generate_series(1, 2) n;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,vat_regime) values
 (pg_temp.u(10),'Fees','FR','EUR','Europe/Paris',pg_temp.u(1),'dev',
  '{"moneyTab":true,"invoicing":true,"onlinePayments":true,"accountingBook":true,"accountingPeriods":true}', 'exempt');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u(21),pg_temp.u(10),pg_temp.u(1),true,true,'active'),
 (pg_temp.u(22),pg_temp.u(10),pg_temp.u(2),false,false,'active');
insert into public.sites(id,workspace_id,name,legal_id,country_code,is_default) values
 (pg_temp.u(30),pg_temp.u(10),'Atelier','111','FR',true), (pg_temp.u(31),pg_temp.u(10),'Annexe','112','FR',false);

-- the fees: provider, order, day, cents, currency of the fee
create temp table fees(n int, provider text, order_id text, day date, cents int, currency text);
insert into fees values
 (1,'stripe','jan','2026-01-10',1000,'EUR'), (2,'stripe','feb','2026-02-10',1000,'EUR'),
 (3,'stripe','early','2026-03-10',1000,'EUR'), (4,'mollie','free','2026-03-11',500,'EUR'),
 (5,'paypal','billed','2026-03-20',1200,'EUR'), (6,'stripe','late','2026-03-20',1000,'EUR'),
 (7,'stripe','usd1','2026-03-21',700,'USD'), (8,'stripe','usd2','2026-03-22',77,'USD'),
 (9,'stripe','april','2026-04-10',1000,'EUR');
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
select pg_temp.u(100 + n), pg_temp.u(10), pg_temp.u(21), 'credit', 'payment', 50000, 'online', to_char(day, 'YYYY-MM'), day from fees;
insert into public.payment_intents (workspace_id, member_id, provider, order_id, period, amount_cents, currency, status, ledger_entry_id,
                                    capture_id, provider_fee_cents, provider_fee_currency, created_at)
select pg_temp.u(10), pg_temp.u(21), provider, order_id, to_char(day, 'YYYY-MM'), 50000, 'EUR', 'captured', pg_temp.u(100 + n),
       'cap-' || n, cents, currency, day + time '10:00' from fees;

create function pg_temp.map(role text, code text, kind text) returns jsonb language sql as $$
  select public.save_book_mapping(pg_temp.u(10), pg_temp.u(30), role, (public.save_book_account(pg_temp.u(10), pg_temp.u(30),
      null, code, code, kind, true, 'manual', 0) ->> 'id')::uuid, '2020-01-01', 0);
$$;
-- 'role debit/credit' of the lines of one fee, in order
create function pg_temp.lines(p_order text) returns text language sql as $$
  select string_agg((l ->> 'role') || ' ' || (l ->> 'debit_cents') || '/' || (l ->> 'credit_cents'), ', ' order by z.n)
    from jsonb_array_elements(public.compute_postings(pg_temp.u(10), pg_temp.u(30), '2026-01-01', '2026-04-30') -> 'postings') p,
         jsonb_array_elements(p -> 'lines') with ordinality z(l, n)
   where p ->> 'document_number' = p_order and p ->> 'kind' = 'expense'
$$;
-- one kind of finding about the fees, as the check of the days names it
create function pg_temp.named(p_reason text, p_from date default '2026-03-01', p_to date default '2026-03-31', p_site int default 30)
returns text language sql as $$
  select string_agg(concat_ws(' ', f ->> 'provider', f ->> 'currency', f ->> 'amount_cents', f ->> 'documents'), ', ' order by z.n)
    from jsonb_array_elements(public.period_check_v1(pg_temp.u(10), pg_temp.u(p_site), p_from, p_to) -> 'provider' -> 'fees')
         with ordinality z(f, n)
   where f ->> 'reason' = p_reason
$$;
create function pg_temp.act(p int) returns void language sql as $$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p), 'role', 'authenticated')::text, true) $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $$ begin perform pg_temp.act(1); end $$;
set local role authenticated;
do $$ begin
  perform pg_temp.map('bank','512','asset'), pg_temp.map('vat_output','44571','liability'), pg_temp.map('vat_input','445660','asset'),
          pg_temp.map('clearing','5171','asset'), pg_temp.map('fees','6278','expense');
end $$;

-- ── a business without VAT ────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.lines('early'), 'fees 1000/0, clearing 0/1000',
  'a business without VAT: the fee is an expense and no VAT account moves');
select is(pg_temp.named('fee_kind_missing'), 'mollie EUR 500 1, paypal EUR 1200 1, stripe EUR 2000 2',
  'a provider without a choice is named once in the check of the period');
select is(pg_temp.named('fee_other_currency'), 'stripe USD 777 2',
  'fees in another currency are named with their amount, once per provider and currency');
select is(pg_temp.lines('usd1'), null, 'a fee in another currency is neither posted nor converted');
select is(pg_temp.named('fee_vat_to_check'), 'EUR 3700 4, USD 777 2',
  'without VAT, the fees of providers without a choice are named for the accountant');

-- ── the choice per provider ───────────────────────────────────────────────────────────────────────────────────────
select is(public.provider_fee_kinds_v1(pg_temp.u(10)) ->> 'first_open_day', '2026-01-10',
  'with nothing closed or handed out, the day proposed is the one of the first fee');
select is(public.set_provider_fee_kind_v1(pg_temp.u(10), 'mollie', 'vat_free', '2026-03-01', pg_temp.u(201)),
  '{"kind": "vat_free", "provider": "mollie", "effective_from": "2026-03-01"}'::jsonb, 'the choice is answered as it was kept');
select is(public.set_provider_fee_kind_v1(pg_temp.u(10), 'mollie', 'vat_free', '2026-03-01', pg_temp.u(201)),
  '{"kind": "vat_free", "provider": "mollie", "effective_from": "2026-03-01"}'::jsonb, 'the same request twice has the same answer');
select is((select count(*)::int from public.provider_fee_kinds where workspace_id = pg_temp.u(10)), 1, 'and is kept once');
select throws_ok($$ select public.set_provider_fee_kind_v1(pg_temp.u(10), 'mollie', 'reverse_charge', '2026-03-01', pg_temp.u(201)) $$,
  'DKG07', null, 'a request id used for something else is refused');
do $$ begin
  perform public.set_provider_fee_kind_v1(pg_temp.u(10), 'paypal', 'vat_on_invoice', '2026-03-01', pg_temp.u(202)),
          public.set_provider_fee_kind_v1(pg_temp.u(10), 'stripe', 'reverse_charge', '2026-03-01', pg_temp.u(203));
end $$;
select is(pg_temp.lines('early') || ' | ' || pg_temp.lines('free') || ' | ' || pg_temp.lines('billed'),
  'fees 1000/0, clearing 0/1000 | fees 500/0, clearing 0/500 | fees 1200/0, clearing 0/1200',
  'without VAT each kind is an expense against the clearing account');
select is(pg_temp.named('fee_kind_missing'), null, 'a provider with a choice is not named any more');
select is(pg_temp.named('fee_vat_to_check'), 'EUR 2000 2, USD 777 2',
  'the accountant is asked about the services from abroad only');
select is(public.period_check_v1(pg_temp.u(10), pg_temp.u(31), '2026-03-01', '2026-03-31') -> 'provider' -> 'fees', null,
  'the check of a site whose books hold no fees names none');
select throws_ok($$ select public.set_provider_fee_kind_v1(pg_temp.u(10), 'stripe', 'exempt', '2026-03-01', pg_temp.u(204)) $$,
  'DKN02', null, 'a kind the books do not know is refused');
select throws_ok($$ select public.set_provider_fee_kind_v1(pg_temp.u(10), 'nobody', 'vat_free', '2026-03-01', pg_temp.u(204)) $$,
  'DKN02', null, 'a provider the app does not know is refused');

-- ── who may choose ────────────────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.act(2); end $$;
select throws_ok($$ select public.set_provider_fee_kind_v1(pg_temp.u(10), 'stripe', 'vat_free', '2026-03-01', pg_temp.u(205)) $$,
  '42501', 'only someone who manages billing sets the books', 'a member without the right changes nothing');
select throws_ok($$ select public.provider_fee_kinds_v1(pg_temp.u(10)) $$, 'DKN01', null, 'and does not read the choices');
do $$ begin perform pg_temp.act(1); end $$;
select throws_ok($$ insert into public.provider_fee_kinds (workspace_id, provider, kind, effective_from)
                    values (pg_temp.u(10), 'stripe', 'vat_free', '2026-03-01') $$, '42501', null, 'the table itself takes no writing');

-- ── the status of the business, by the day ────────────────────────────────────────────────────────────────────────
reset role;
update public.workspaces set vat_regime = 'vat_registered' where id = pg_temp.u(10);
select is((select string_agg(vat_regime || ' ' || (valid_from = public.workspace_today(pg_temp.u(10)))::text, ', ' order by valid_from)
             from public.workspace_vat_statuses where workspace_id = pg_temp.u(10)), 'exempt false, vat_registered true',
  'a change of the status is kept with its day, and what stood there counts for every day before');
set local role authenticated;
select is(pg_temp.lines('early'), 'fees 1000/0, clearing 0/1000', 'a status that changes today leaves the fees of March');
reset role;
-- the same change, made in the middle of March
update public.workspace_vat_statuses set valid_from = '2026-03-15' where workspace_id = pg_temp.u(10) and vat_regime = 'vat_registered';
set local role authenticated;
select is(pg_temp.lines('early') || ' | ' || pg_temp.lines('late'),
  'fees 1000/0, clearing 0/1000 | fees 1000/0, vat_input 200/0, vat_output 0/200, clearing 0/1000',
  'the status changes in the middle of a month: each fee follows the status of its day');
select is(pg_temp.named('fee_vat_to_check'), 'EUR 1000 1', 'only the days without VAT are named for the accountant');

-- ── a business that charges VAT ───────────────────────────────────────────────────────────────────────────────────
reset role;
delete from public.workspace_vat_statuses where workspace_id = pg_temp.u(10);
set local role authenticated;
select is(pg_temp.lines('early'), 'fees 1000/0, vat_input 200/0, vat_output 0/200, clearing 0/1000',
  'a service from abroad: the VAT of the fee is owed and deducted, as before');
select is(pg_temp.lines('billed'), 'fees 1000/0, vat_input 200/0, clearing 0/1200',
  'VAT on the invoice of the provider is contained in the fee');
select is(pg_temp.lines('free'), 'fees 500/0, clearing 0/500', 'a fee free of VAT has no VAT line');
select is(pg_temp.lines('feb'), 'fees 1000/0, vat_input 200/0, vat_output 0/200, clearing 0/1000',
  'a fee before the first choice is posted as before');
do $$ begin perform public.set_provider_fee_kind_v1(pg_temp.u(10), 'stripe', 'vat_free', '2026-03-15', pg_temp.u(206)); end $$;
select is(pg_temp.lines('early') || ' | ' || pg_temp.lines('late'),
  'fees 1000/0, vat_input 200/0, vat_output 0/200, clearing 0/1000 | fees 1000/0, clearing 0/1000',
  'a later choice leaves the earlier days as they were');

-- ── what was closed or handed out before the migration ────────────────────────────────────────────────────────────
reset role;
update public.workspaces set vat_regime = 'not_subject' where id = pg_temp.u(10);
delete from public.workspace_vat_statuses where workspace_id = pg_temp.u(10);
delete from public.provider_fee_kinds where workspace_id = pg_temp.u(10);
insert into public.book_exports (workspace_id, format_id, period_from, period_to, sha256, byte_count, row_count, document_count, closed_period)
values (pg_temp.u(10), 'fr_fec', '2026-01-01', '2026-01-31', repeat('a', 64), 1, 1, 1, false);
insert into public.book_periods (workspace_id, period_from, period_to, reason) values (pg_temp.u(10), '2026-02-01', '2026-02-28', 'owner');
-- the marks as the migration sets them, in its own words
-- BEGIN UPGRADE 1456_provider_fee_vat.sql
    update public.book_periods set fee_vat_always = true where reopened_at is null;
    update public.book_exports set fee_vat_always = true;
-- END UPGRADE
insert into public.book_periods (workspace_id, period_from, period_to, reason) values (pg_temp.u(10), '2026-03-01', '2026-03-31', 'owner');
set local role authenticated;
select is(pg_temp.lines('jan') || ' | ' || pg_temp.lines('feb'),
  'fees 1000/0, vat_input 200/0, vat_output 0/200, clearing 0/1000 | fees 1000/0, vat_input 200/0, vat_output 0/200, clearing 0/1000',
  'a month handed out and a month closed before the migration keep their posting');
select is(pg_temp.lines('early'), 'fees 1000/0, clearing 0/1000', 'a month closed since then follows the status of the business');
select is(pg_temp.named('fee_kind_missing', '2026-01-01', '2026-02-28'), null, 'no choice is asked for days that keep their posting');

-- ── a choice never reaches a closed month ─────────────────────────────────────────────────────────────────────────
select throws_ok($$ select public.set_provider_fee_kind_v1(pg_temp.u(10), 'stripe', 'vat_free', '2026-03-15', pg_temp.u(207)) $$,
  'DKB08', null, 'a choice whose day lies in a closed month is refused');
select throws_ok($$ select public.set_provider_fee_kind_v1(pg_temp.u(10), 'stripe', 'vat_free', '2026-01-15', pg_temp.u(207)) $$,
  'DKB08', null, 'so is one that would reach a closed month from a day before it');
select is(public.provider_fee_kinds_v1(pg_temp.u(10)) ->> 'first_open_day', '2026-04-01', 'the day proposed is the first open one');
do $$ begin perform public.set_provider_fee_kind_v1(pg_temp.u(10), 'stripe', 'vat_free', '2026-04-01', pg_temp.u(208)); end $$;
select is((select p -> 'choices' from jsonb_array_elements(public.provider_fee_kinds_v1(pg_temp.u(10)) -> 'providers') p
            where p ->> 'provider' = 'stripe'), '[{"kind": "vat_free", "effective_from": "2026-04-01"}]'::jsonb,
  'and a choice from that day is kept and read back');

-- ── a file made before its days were over ─────────────────────────────────────────────────────────────────────────
reset role;
insert into public.book_exports (workspace_id, format_id, period_from, period_to, sha256, byte_count, row_count, document_count, closed_period,
                                 exported_at, fee_vat_always)
values (pg_temp.u(10), 'fr_fec', '2026-01-01', '2026-12-31', repeat('b', 64), 1, 1, 1, false, '2026-03-12 12:00+01', true);
set local role authenticated;
select is(pg_temp.lines('early') || ' | ' || pg_temp.lines('late'),
  'fees 1000/0, vat_input 200/0, vat_output 0/200, clearing 0/1000 | fees 1000/0, clearing 0/1000',
  'a file of a whole year keeps the posting up to the day it was made, not of the days after it');

-- ── the first answer about the VAT ────────────────────────────────────────────────────────────────────────────────
reset role;
delete from public.provider_fee_kinds where workspace_id = pg_temp.u(10);
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment) values
 (pg_temp.u(11),'New','FR','EUR','Europe/Paris',pg_temp.u(1),'dev');
update public.workspaces set vat_regime = 'vat_registered', vat_regime_confirmed_at = now() where id in (pg_temp.u(10), pg_temp.u(11));
set local role authenticated;
select is(pg_temp.lines('late') || ' | ' || pg_temp.lines('april'),
  'fees 1000/0, clearing 0/1000 | fees 1000/0, vat_input 200/0, vat_output 0/200, clearing 0/1000',
  'who says for the first time that the business charges VAT says it for the open days before too, never for a closed month');
reset role;
select is((select count(*)::int from public.workspace_vat_statuses where workspace_id = pg_temp.u(11)), 0,
  'with nothing closed or handed out the first answer holds for every day');

-- ── a status that waited for the end of a closed period ───────────────────────────────────────────────────────────
insert into public.book_periods (workspace_id, period_from, period_to, reason)
values (pg_temp.u(11), public.workspace_today(pg_temp.u(11)) - 5, public.workspace_today(pg_temp.u(11)) + 30, 'owner');
update public.workspaces set vat_regime = 'exempt' where id = pg_temp.u(11);
update public.book_periods set reopened_at = now(), reopened_by_member_id = pg_temp.u(21), reopen_reason = 'owner' where workspace_id = pg_temp.u(11);
update public.workspaces set vat_regime = 'vat_registered' where id = pg_temp.u(11);
select ok(public.workspace_charges_vat_on(pg_temp.u(11), public.workspace_today(pg_temp.u(11)) + 40),
  'after the period is opened again the last status said is the one that holds');

select * from finish();
rollback;
