-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1556: a period of the books is closed once its last day is over in the time zone of the business. Four businesses, two on real time
-- and two on a chosen date, one of each behind and one ahead of the time of the server: at 23:59 of the last day the server is
-- already in the next day or still in this one. Filing a VAT return closes its period too and follows the same rule. Rolled back.
begin;
select plan(25);
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15560000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what the owner gets from a call, or the code of its refusal with its reason and the first day it names
create function pg_temp.owner(p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := concat_ws(' ', sqlstate, case when d like '{%' then concat_ws(' ', d::jsonb ->> 'reason', d::jsonb ->> 'from', d::jsonb ->> 'what') end);
  end;
  execute 'reset role';
  return coalesce(v, 'done');
end $f$;
create function pg_temp.closes(p_ws int, p_from date, p_to date) returns text language sql as $f$
  select pg_temp.owner(format('select public.close_book_period_v1(%L, %L, %L) ->> ''period_to''', pg_temp.u(p_ws), p_from, p_to))
$f$;
-- the periods of a business that are closed, by their days
create function pg_temp.closed(p_ws int) returns text language sql as $f$
  select coalesce(string_agg(p.reason || ' ' || p.period_from || ' ' || p.period_to, ', ' order by p.period_from), 'none')
    from public.book_periods p where p.workspace_id = pg_temp.u(p_ws) and p.reopened_at is null
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ended@example.test', '', now(), now(), now());
-- 101 and 103 behind the server, 102 and 104 ahead of it; 105 files VAT and keeps periods, 106 files VAT and keeps none
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, feature_flags)
select pg_temp.u((100 + n)::int), 'Ended ' || n, 'dev', 'FR', 'EUR', z, pg_temp.u(1), 'vat_registered', 'FR123456789', 'REG-FR', now(),
       jsonb_build_object('systemDate', true, 'invoicing', true, 'moneyTab', true, 'accountingBook', true, 'vatManagement', true, 'vatDeclarations', true, 'accountingPeriods', n <> 6)
  from unnest(array['America/New_York', 'Pacific/Auckland', 'America/New_York', 'Pacific/Auckland', 'Europe/Paris', 'Europe/Paris']) with ordinality t(z, n);
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at, customer_capacity)
select pg_temp.u(100 + n), pg_temp.u(1), true, true, 'active', 0, '2020-01-01', 'business' from generate_series(1, 6) n
on conflict do nothing;

-- real time for this test: the function that tells a business the time asks this clock instead of the server's
create schema clock;
create table clock.at (t timestamptz not null);
insert into clock.at values ('2031-01-05 10:00+00');
create function clock.now() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
grant usage on schema clock to public;
grant execute on function clock.now() to public;
alter function public.business_now(uuid) set search_path = clock, pg_catalog, public;

-- moves a business to a moment by its own clock on the wall: real time for 101, 102, 105 and 106, a chosen date for 103 and 104
create function pg_temp.at(p_ws int, p_local timestamp) returns void language plpgsql as $f$
declare v timestamptz := p_local at time zone (select w.timezone from public.workspaces w where w.id = pg_temp.u(p_ws));
begin
  if p_ws in (103, 104) then
    insert into public.workspace_clocks as c (workspace_id, chosen_at, stands_at, moved_at, arrived, runs, set_at, set_by)
    values (pg_temp.u(p_ws), v, v, now(), true, false, now(), pg_temp.u(1))
    on conflict (workspace_id) do update set chosen_at = v, stands_at = v;
    perform set_config('deskilo.clock', '', true);
  else
    update clock.at set t = v;
  end if;
end $f$;

-- ── the last day and the day after ──
create function pg_temp.ask(p_ws int, p_local timestamp, p_from date, p_to date) returns text language plpgsql as $f$
begin
  perform pg_temp.at(p_ws, p_local);
  return pg_temp.closes(p_ws, p_from, p_to);
end $f$;
select is(pg_temp.ask(101, '2031-01-31T23:59', '2031-01-01', '2031-01-31'), 'DKB09 not_over 2031-02-01', 'behind the server, 23:59 of the last day: refused, with the day from which it can be closed');
select is(pg_temp.ask(102, '2031-01-31T23:59', '2031-01-01', '2031-01-31'), 'DKB09 not_over 2031-02-01', 'ahead of the server, 23:59 of the last day: refused');
select is(pg_temp.ask(103, '2031-01-31T23:59', '2031-01-01', '2031-01-31'), 'DKB09 not_over 2031-02-01', 'on a chosen date behind the server, 23:59 of the last day: refused');
select is(pg_temp.ask(104, '2031-01-31T23:59', '2031-01-01', '2031-01-31'), 'DKB09 not_over 2031-02-01', 'on a chosen date ahead of the server, 23:59 of the last day: refused');
select is(pg_temp.closed(101) || pg_temp.closed(102) || pg_temp.closed(103) || pg_temp.closed(104), 'nonenonenonenone', 'and nothing is closed');
select is(pg_temp.ask(101, '2031-02-01T00:00', '2031-01-01', '2031-01-31'), '2031-01-31', 'behind the server, 00:00 of the next day: closed');
select is(pg_temp.ask(102, '2031-02-01T00:00', '2031-01-01', '2031-01-31'), '2031-01-31', 'ahead of the server, 00:00 of the next day: closed');
select is(pg_temp.ask(103, '2031-02-01T00:00', '2031-01-01', '2031-01-31'), '2031-01-31', 'on a chosen date behind the server, 00:00 of the next day: closed');
select is(pg_temp.ask(104, '2031-02-01T00:00', '2031-01-01', '2031-01-31'), '2031-01-31', 'on a chosen date ahead of the server, 00:00 of the next day: closed');
select is(pg_temp.closes(103, '2031-02-01', '2031-02-01'), 'DKB09 not_over 2031-02-02', 'today alone is no period that has ended');
select is(pg_temp.closes(103, '2031-02-01', '2031-02-28'), 'DKB09 not_over 2031-03-01', 'nor is a month that runs');

-- ── the other refusals of the same act have their code too, and their words of before ──
select is(pg_temp.closes(103, '2031-01-15', '2031-01-20'), 'DKB09 overlap', 'a day already closed is not closed twice');
select is(pg_temp.closes(103, '2031-01-20', '2031-01-15'), 'DKB09 backwards', 'nor a period that ends before it starts');
create function pg_temp.words(p_ws int, p_from date, p_to date) returns text language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform public.close_book_period_v1(pg_temp.u(p_ws), p_from, p_to);
  return 'closed';
exception when others then return sqlerrm;
end $f$;
select is(pg_temp.words(103, '2031-02-01', '2031-02-28'), 'a period that has not ended cannot be closed', 'an app of before reads the words it knows');

-- ── a period closed before the rule stays closed ──
insert into public.book_periods (workspace_id, period_from, period_to, reason) values (pg_temp.u(104), '2031-02-01', '2031-02-01', 'owner');
select is(public.book_period_closed(pg_temp.u(104), '2031-02-01 05:00+13'), true, 'a day that was closed while it lasted stays closed');

-- ── a VAT return closes its period, so it is filed once the period is over ──
create function pg_temp.file(p_ws int, p_local timestamp) returns text language plpgsql as $f$
begin
  perform pg_temp.at(p_ws, p_local);
  return pg_temp.owner(format('select public.mark_vat_declaration_submitted(public.save_vat_declaration(%L, ''2031-01-01'', ''2031-01-31''), ''manual'', ''R-1'')::text', pg_temp.u(p_ws)));
end $f$;
create function pg_temp.filed(p_ws int) returns text language sql as $f$
  select coalesce(string_agg(d.status, ',' order by d.period_start), 'none') from public.vat_declarations d where d.workspace_id = pg_temp.u(p_ws)
$f$;
select is(pg_temp.file(105, '2031-01-31T23:59'), 'DKB09 not_over 2031-02-01 return', 'a return is not filed on the last day of its period');
select is(pg_temp.filed(105) || ' ' || pg_temp.closed(105), 'none none', 'nothing is filed and nothing is closed');
select is(pg_temp.file(105, '2031-02-01T00:00'), '', 'on the next day it is');
select is(pg_temp.filed(105) || ' ' || pg_temp.closed(105), 'filed vat_filed 2031-01-01 2031-01-31', 'and its period is closed with it');
select is(pg_temp.file(106, '2031-01-31T23:59'), '', 'where no periods are kept, filing closes nothing and is taken as before');
select is(pg_temp.filed(106) || ' ' || pg_temp.closed(106), 'filed none', 'with no period closed');
-- what the tax authority took by itself: its receipt is kept, whatever the clock of the business says
do $do$ begin perform pg_temp.at(105, '2031-02-28T23:59'); end $do$;
do $do$
declare v uuid;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  v := public.save_vat_declaration(pg_temp.u(105), '2031-02-01', '2031-02-28');
  perform set_config('deskilo.hmrc_filing', v::text, true);
  perform public.mark_vat_declaration_submitted(v, 'hmrc_mtd', 'BUNDLE-1');
end $do$;
select is(pg_temp.closed(105), 'vat_filed 2031-01-01 2031-01-31, vat_filed 2031-02-01 2031-02-28', 'a receipt of the authority itself is never lost');

-- ── the day of the last run of the invoices is the one of the business ──
do $do$ begin perform pg_temp.at(103, '2031-02-01T10:00'); end $do$;
select is(public.billing_business_run(pg_temp.u(103)), 0, 'the invoices look through 1 February');
select is(pg_temp.owner(format('select public.billing_run_overview_v1(%L) #>> ''{last_run,looked_through}''', pg_temp.u(103))), '2031-02-01', 'the last run is told with the day of the business');
select isnt(pg_temp.owner(format('select (public.billing_run_overview_v1(%L) #>> ''{last_run,ran_at}'')::date::text', pg_temp.u(103))), '2031-02-01', 'beside the real moment, which is another day');

select * from finish();
rollback;
