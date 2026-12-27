-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1430: a business that lets the app issue its invoices gets every one of them on the day it chose.
--  * the months due, for every day of 36 months with 0, 1, 3 and 28 days before the month: each comes up on its day, and with
--    five nights left out around that day it still does; nothing of the past, nothing for a day looked through already;
--  * a customer without an address between two others stops nobody, stands in the list with the reason, and is issued once in
--    the night after the address is entered; the same for a studio subscription, billed without anybody opening the app;
--  * voided, paused, back from a pause, joined or let in during the month, switched on in the month, run twice in a night;
--  * a business that fails, or meets another run, between two others changes nothing for them, and its day does not move;
--  * the day is that of the business, in Auckland and in New York;
--  * the use of the month that is over comes at night for a month that ended since the business started, and for an earlier one
--    only when whoever issues invoices starts the run;
--  * what was not issued is read by whoever issues invoices, and stays when the person leaves. Rolled back.
begin;
select plan(81);

-- ── the months due, without a clock ──
-- The months of 36 that never came up when a run looked every night but the nights left out: p_out nights around the day of
-- each month, the day itself in the middle. A month counts when it comes up on its day, or on the first night after them.
create function pg_temp.lost(p_advance int, p_out int) returns text language plpgsql as $f$
declare
  d date;
  v_looked date := '2027-01-15';
  v_seen jsonb := '{}';
  v_lost text := '';
  p text;
  m date;
begin
  for d in select g::date from generate_series('2027-01-16'::date, '2030-02-28'::date, '1 day') g loop
    -- left out: within p_out / 2 days of the day of the month at hand, or of the next
    continue when p_out > 0 and exists (
      select 1 from generate_series(0, 1) n,
             lateral (select (date_trunc('month', d) + make_interval(months => n))::date - p_advance as day) x
       where abs(d - x.day) <= p_out / 2);
    for p in select public.billing_periods_due(d, p_advance, v_looked) loop
      if not v_seen ? p then v_seen := v_seen || jsonb_build_object(p, d); end if;
    end loop;
    v_looked := d;
  end loop;
  for m in select g::date from generate_series('2027-02-01'::date, '2030-01-01'::date, '1 month') g loop
    p := to_char(m, 'YYYY-MM');
    if (v_seen ->> p)::date is distinct from
       greatest(m - p_advance + case when p_out > 0 then p_out / 2 + 1 else 0 end, '2027-01-16'::date) then
      v_lost := v_lost || p || '=' || coalesce(v_seen ->> p, 'never') || ' ';
    end if;
  end loop;
  return v_lost;
end $f$;
select is(pg_temp.lost(a, 0), '', a || ' days before the month: each of 36 months comes up on its day')
  from unnest(array[0, 1, 3, 28]) a;
select is(pg_temp.lost(a, 5), '', a || ' days before the month: with five nights left out around its day each still comes up, on the next night')
  from unnest(array[0, 1, 3, 28]) a;
create function pg_temp.due(p_today date, p_advance int, p_looked date) returns text language sql as $f$
  select coalesce(string_agg(p, ' '), '') from public.billing_periods_due(p_today, p_advance, p_looked) p
$f$;
select is(pg_temp.due('2027-01-01', 0, '2026-12-31'), '2027-01', 'zero days: the first of January is the day of January');
select is(pg_temp.due('2027-01-01', 0, '2027-01-01'), '', 'looked through already, it is not asked again');
select is(pg_temp.due('2028-02-01', 28, '2028-01-31') || '/' || pg_temp.due('2028-02-02', 28, '2028-02-01'), '/2028-03',
  '28 days before March of a leap year is 2 February');
select is(pg_temp.due('2027-02-01', 28, '2027-01-31'), '2027-03', 'and 1 February in another year');
select is(pg_temp.due('2027-05-20', 3, '2027-02-02'), '2027-05', 'after three months without a run only the month at hand, never one of the past');
select is(pg_temp.due('2027-05-20', 3, '2027-05-19'), '', 'a day looked through in the month asks for nothing: switching on makes up nothing');

-- ── five businesses ──
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005619' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'by-itself-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 30) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code,
                               vat_regime, vat_id, legal_id, vat_regime_confirmed_at, billing_rules, feature_flags)
select pg_temp.u((100 + n)::int), 'Business ' || n, 'FR', 'EUR', z, pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000',
       'vat_registered', 'FR123456789', 'REG-FR', now(), '{"subscription_advance_days": 0, "usage_auto": false}',
       '{"invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "usageInvoices": true, "standaloneInvoicing": true,
         "services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "expenses": true, "scheduledExpenses": true}'
  from unnest(array['Europe/Paris', 'Europe/Paris', 'Europe/Paris', 'Pacific/Auckland', 'America/New_York']) with ordinality t(z, n);
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(100 + n) from generate_series(1, 5) n);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(100 + n), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 5) n
on conflict do nothing;
delete from public.fee_bands where workspace_id in (select pg_temp.u(100 + n) from generate_series(1, 5) n);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
select pg_temp.u(100 + n), 0, 100, 4000, 1000 from generate_series(1, 5) n;
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 2), country_code = 'FR',
       street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER'
 where id in (select pg_temp.u(n) from generate_series(1, 30) n);
-- 201 the owner everywhere; 1: 202 and 204 beside 203, who has no address; 205 to 209 the cases of a month; 2 to 5: one customer
create function pg_temp.first() returns date language sql as $f$
  select date_trunc('month', public.workspace_today(pg_temp.u(101)))::date $f$;
create function pg_temp.join_(p_ws int, p_member int, p_user int, p_joined timestamptz default now() - interval '2 years')
returns void language sql as $f$
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, overage_policy, joined_at,
                              customer_capacity)
  values (pg_temp.u(p_member), pg_temp.u(p_ws), pg_temp.u(p_user), p_user = 1, p_user = 1, 'active', 100, 'blocked', p_joined,
          case when p_user = 1 then null else 'business' end)
$f$;
do $$ begin
  perform pg_temp.join_(101, 200 + n, n) from generate_series(1, 9) n;
  perform pg_temp.join_(100 + w, 200 + 10 * w + 1, 1), pg_temp.join_(100 + w, 200 + 10 * w + 2, 10 + w) from generate_series(2, 5) w;
end $$;
update public.profiles set street = '', city = '', postal_code = '', address = '' where id = pg_temp.u(3);
-- what a person's term was changed to, applied on p_on
create function pg_temp.applied(p_member int, p_on date, p_from text, p_to text) returns void language plpgsql as $f$
begin
  perform set_config('deskilo.term_change_applying', 'on', true);
  insert into public.member_term_changes (workspace_id, member_id, kind, from_status, to_status, due_on, applied_on, state, source)
  select m.workspace_id, m.id, 'status', p_from, p_to, p_on, p_on, 'applied', 'immediate' from public.members m where m.id = pg_temp.u(p_member);
  update public.members set status = p_to where id = pg_temp.u(p_member);
  perform set_config('deskilo.term_change_applying', '', true);
end $f$;
-- the nights since p_day are left out in business p_ws
create function pg_temp.looked(p_ws int, p_day date) returns void language sql as $f$
  insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days) values (pg_temp.u(p_ws), p_day, p_day, 0)
  on conflict (workspace_id) do update set looked_through = excluded.looked_through
$f$;
create function pg_temp.invoices(p_member int) returns int language sql as $f$
  select count(*)::int from public.invoices i where i.member_id = pg_temp.u(p_member) and i.kind = 'subscription'
$f$;
create function pg_temp.refusals(p_ws int) returns text language sql as $f$
  select coalesce(string_agg(concat_ws(' ', right(coalesce(r.member_id, r.subject_id)::text, 3), r.kind, r.code, nullif(r.detail, '')),
                             ', ' order by r.kind collate "C", r.subject_id), '')
    from public.billing_refusals r where r.workspace_id = pg_temp.u(p_ws)
$f$;
create function pg_temp.night() returns int language sql as $f$ select public.sweep_billing_invoices() $f$;

-- ── nothing for the time before ──
select is(pg_temp.night(), 0, 'a business whose first day is today gets nothing for the month that has begun');
select is((select count(*)::int from public.billing_runs r where r.workspace_id in (pg_temp.u(101), pg_temp.u(104), pg_temp.u(105))
             and r.looked_through = public.workspace_today(r.workspace_id)), 3, 'each has looked through its own day');

-- ── the nights around the first were left out ──
select is(pg_temp.run_as(1, format('select public.create_invoice(%L, %L, %L, null, false, %L)::text', pg_temp.u(101), pg_temp.u(205),
  to_char(pg_temp.first(), 'YYYY-MM'), 'subscription')) ~ '^[0-9a-f-]{36}$', true, 'one month was issued by hand');
select is(pg_temp.run_as(1, format('select public.void_invoice(%L)::text',
  (select id from public.invoices where member_id = pg_temp.u(205)))) !~ '^ERR', true, 'and voided');
update public.members set joined_at = pg_temp.first() + interval '36 hours' where id = pg_temp.u(206);
do $$ begin
  perform pg_temp.applied(207, (pg_temp.first() - interval '1 month')::date, 'active', 'paused');
  perform pg_temp.applied(208, (pg_temp.first() - interval '2 months')::date, 'active', 'paused');
  perform pg_temp.applied(208, pg_temp.first(), 'paused', 'active');
  perform pg_temp.applied(209, pg_temp.first() + 1, 'pending', 'active');
end $$;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days, price_minor, currency)
values (pg_temp.u(903), pg_temp.u(101), 'membership', 'Two classes a week', null, 'week', 2, null, 5900, 'EUR');
create function pg_temp.open_(p_req int, p_holder int) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_subscription_open_v1(%L, %L, %L, %L, %L, %L, null) ->> ''state''',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_holder), pg_temp.u(903), public.workspace_today(pg_temp.u(101)), 'settled'))
$f$;
select is(pg_temp.open_(2001, 202) || pg_temp.open_(2002, 203) || pg_temp.open_(2003, 204), 'activeactiveactive',
  'three studio subscriptions, the one in the middle for the customer without an address');
do $$ begin perform pg_temp.looked(100 + n, public.workspace_today(pg_temp.u(100 + n)) - 40) from generate_series(1, 5) n; end $$;
-- the second business fails as a whole
create function pg_temp.fails() returns trigger language plpgsql as $f$
begin
  raise exception 'synthetic' using errcode = tg_argv[0];
end $f$;
create trigger synthetic_failure before insert or update on public.billing_runs for each row
  when (new.workspace_id = '00000000-0000-4000-8000-000056190102') execute function pg_temp.fails('XX000');
select is(pg_temp.night(), 12, 'the night issues what is due: four and two studio subscriptions here, two in each of the three others');
select is(pg_temp.invoices(202) || '/' || pg_temp.invoices(203) || '/' || pg_temp.invoices(204), '1/0/1',
  'the customers beside the one without an address have their invoice');
select is(pg_temp.refusals(101), '203 studio_subscription customer_details_missing buyer_address, 203 subscription customer_details_missing buyer_address',
  'the one without stands in the list, with what is missing, for each of the two');
select is((select count(*)::int from public.session_subscription_periods p where p.workspace_id = pg_temp.u(101)), 2,
  'the studio subscriptions beside it are billed, and nobody opened the app');
select is(pg_temp.invoices(205), 1, 'a month voided is not issued again');
select is(pg_temp.invoices(206) + pg_temp.invoices(209), 0, 'who joined or was let in after the first gets none for that month');
select is(pg_temp.invoices(207), 0, 'who is paused gets none, and stands in no list');
select is(pg_temp.invoices(208), 1, 'who is back from a pause on the first gets one, once');
select is(pg_temp.invoices(222) || ' ' || pg_temp.refusals(102), '0 102 invoice_run server_fault XX000',
  'the business that fails has issued nothing and says so');
select is(pg_temp.invoices(232), 1, 'the business after it has its invoice');
select is((select array_agg(r.looked_through - public.workspace_today(r.workspace_id) order by r.workspace_id) from public.billing_runs r
            where r.workspace_id in (select pg_temp.u(100 + n) from generate_series(1, 5) n)), array[0, -40, 0, 0, 0],
  'its day did not move, the others'' did');
select is((select string_agg((i.period = to_char(public.workspace_today(i.workspace_id), 'YYYY-MM'))::text, ' ') from public.invoices i
            where i.member_id in (pg_temp.u(242), pg_temp.u(252))), 'true true', 'in Auckland and in New York the month is that of the business');
select is((select issued || ' ' || not_issued from public.billing_runs where workspace_id = pg_temp.u(101)), '6 2', 'the run says how many it issued and how many not');

-- ── again in the same night, and the second business meets another run ──
drop trigger synthetic_failure on public.billing_runs;
create trigger synthetic_failure before insert or update on public.billing_runs for each row
  when (new.workspace_id = '00000000-0000-4000-8000-000056190102') execute function pg_temp.fails('40P01');
-- when the failure of the second business was last written down: the run that is met must not touch it
create temp table written_before as select last_at from public.billing_refusals where workspace_id = pg_temp.u(102);
select is(pg_temp.night(), 0, 'a second run in the same night issues nothing');
select is((select issued || ' ' || not_issued from public.billing_runs where workspace_id = pg_temp.u(101)), '6 2', 'and the figures of the day stay');
select is((select b.looked_through - public.workspace_today(b.workspace_id) || ' ' || (r.last_at = w.last_at) from public.billing_runs b
             join public.billing_refusals r using (workspace_id) cross join written_before w where b.workspace_id = pg_temp.u(102)), '-40 true',
  'two runs that meet are no failure: the business is left to the next run');
drop trigger synthetic_failure on public.billing_runs;
select is(pg_temp.night(), 2, 'the next night makes up the business that was left out');
select is(pg_temp.invoices(222) || pg_temp.refusals(102), '1', 'and nothing of the failure is left');

-- ── the list, and the address entered ──
create function pg_temp.overview(p_user int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.billing_run_overview_v1(%L)::text', pg_temp.u(101))) $f$;
select is(pg_temp.overview(2), 'ERR DKN01', 'who issues no invoices does not read it');
select is((select string_agg(concat_ws(' ', x ->> 'name', x ->> 'kind', x ->> 'code', x -> 'detail'), ', ' order by x ->> 'kind' collate "C")
             from jsonb_array_elements(pg_temp.overview(1)::jsonb -> 'not_issued') x),
  'Synthetic PERSON 03 studio_subscription customer_details_missing ["buyer_address"], Synthetic PERSON 03 subscription customer_details_missing ["buyer_address"]',
  'whoever issues invoices reads who, what and why');
select is((select concat_ws(' ', v #>> '{last_run,looked_through}', v #>> '{last_run,issued}', v #>> '{last_run,not_issued}', v -> 'expenses', v -> 'failed_runs')
             from (select pg_temp.overview(1)::jsonb as v) o),
  public.workspace_today(pg_temp.u(101)) || ' 6 2 [] []', 'and the last run');
update public.profiles set street = '3 Synthetic Street', city = 'Capital', postal_code = '1000' where id = pg_temp.u(3);
select is(pg_temp.night() || ' ' || pg_temp.invoices(203), '2 1', 'the night after the address is entered issues it');
select is(pg_temp.night() || ' ' || pg_temp.invoices(203) || pg_temp.refusals(101), '0 1', 'once, and the list is empty');

-- ── an approval, a fault, a day changed, switched off and on ──
do $$ begin perform pg_temp.join_(101, 240 + n, n) from generate_series(21, 25) n; perform pg_temp.looked(101, pg_temp.first() - 1); end $$;
update public.workspaces set billing_rules = billing_rules || '{"subscription_auto": false}' where id = pg_temp.u(101);
select is(pg_temp.night(), 0, 'while issuing by itself is off nothing is issued');
select is((select looked_through - public.workspace_today(workspace_id) from public.billing_runs where workspace_id = pg_temp.u(101)), 0, 'and the day moves on');
update public.workspaces set billing_rules = billing_rules || '{"subscription_auto": true}' where id = pg_temp.u(101);
select is(pg_temp.night(), 0, 'switched on in the month, it makes up nothing');
do $$ begin perform pg_temp.looked(101, pg_temp.first() - 1); end $$;
insert into public.validation_policies (workspace_id, event_type, min_amount_cents) values (pg_temp.u(101), 'invoice_issue', 0)
on conflict (workspace_id, event_type) do update set min_amount_cents = 0;
select is(pg_temp.night(), 0, 'where issuing needs an approval, the run issues nothing');
select is((select count(*) || ' ' || string_agg(distinct code, ',') from public.billing_refusals where workspace_id = pg_temp.u(101)), '5 approval_required', 'where issuing needs an approval, the run asks for none and says so');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(101) and type = 'invoice_issue'), 0, 'nobody is asked');
delete from public.validation_policies where workspace_id = pg_temp.u(101) and event_type = 'invoice_issue';
create trigger synthetic_failure before insert on public.invoices for each row
  when (new.member_id = '00000000-0000-4000-8000-000056190262') execute function pg_temp.fails('XX000');
select is(pg_temp.night() || ' ' || pg_temp.refusals(101), '4 262 subscription server_fault XX000', 'a fault of the server at one customer stops nobody else');
update public.members set status = 'exited' where id = pg_temp.u(262);
select is(pg_temp.refusals(101), '262 subscription server_fault XX000', 'what was not issued for a month they were there in stays when they leave');
delete from public.billing_refusals where member_id = pg_temp.u(262);
-- the days before the month raised on the last day of a month, after the run: the month that begins is not lost
select is((select string_agg(p, ' ' order by p) from (select public.billing_periods_due('2027-02-01', 28, '2027-01-31') p
                                           union select public.billing_periods_due('2027-02-01', least(28, 0), '2027-01-31')) x),
  '2027-02 2027-03', 'with the days of the last run beside those of now, no month falls between two runs');

-- ── the reasons ──
select is((select r.code || ' ' || r.detail from public.billing_refusal_reason(s, d) r), x, 'reason: ' || x)
  from (values ('DKI01', 'approval_required', 'approval_required approval_required'),
               ('DKI01', 'invoice_feature_disabled', 'issuing_closed invoice_feature_disabled'),
               ('DKI01', 'buyer_name,seller_vat_id', 'business_details_missing buyer_name,seller_vat_id'),
               ('DKI01', 'buyer_address,buyer_tax_id', 'customer_details_missing buyer_address,buyer_tax_id'),
               ('DKI01', 'vies_unverified', 'vat_number_unverified vies_unverified'),
               ('DKI01', 'vat_rate_unresolved', 'invoice_details_missing vat_rate_unresolved'),
               ('DKN04', 'x', 'refused DKN04'), ('23505', 'x', 'server_fault 23505')) v(s, d, x);

-- ── planned expenses ──
insert into public.expense_schedules (id, workspace_id, member_id, title, amount_cents, starts_on, unit, status, next_due)
select pg_temp.u(700 + n), pg_temp.u(w), pg_temp.u(m), 'Synthetic', 1000, public.workspace_today(pg_temp.u(w)), 'month', 'active',
       public.workspace_today(pg_temp.u(w))
  from (values (1, 101, 202), (2, 101, 203), (3, 101, 204), (4, 102, 222), (5, 103, 232)) v(n, w, m);
create trigger synthetic_failure before insert on public.expense_occurrences for each row
  when (new.schedule_id = '00000000-0000-4000-8000-000056190702') execute function pg_temp.fails('XX000');
create trigger synthetic_collision before insert on public.expense_occurrences for each row
  when (new.schedule_id = '00000000-0000-4000-8000-000056190704') execute function pg_temp.fails('55P03');
select is(public.sweep_expense_schedules() || ' ' || pg_temp.refusals(101) || pg_temp.refusals(102), '3 203 expense_schedule server_fault XX000',
  'a planned expense that cannot be written stops no other, of the business or of another one');
select is(jsonb_path_query_array(pg_temp.overview(1)::jsonb, '$.expenses[*].kind')::text || jsonb_array_length(pg_temp.overview(1)::jsonb -> 'not_issued'),
  '["expense_schedule"]0', 'it is told apart from the invoices');
-- somebody who issues invoices and sees no expenses
update public.workspaces set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"member": ["issueInvoices"]}' where id = pg_temp.u(101);
select is(jsonb_path_query_array(pg_temp.overview(2)::jsonb, '$.expenses[*].kind')::text || (pg_temp.overview(2)::jsonb -> 'last_run' ->> 'looked_through'),
  '[]' || public.workspace_today(pg_temp.u(101)), 'who issues invoices alone reads the last run, and no planned expense');
select is(pg_temp.run_as(2, format('select count(*)::text from public.billing_refusals where workspace_id = %L', pg_temp.u(101))), 'ERR 42501',
  'the list is read through the function alone, not in its table');
select is(pg_temp.run_as(2, format('select count(*)::text from public.billing_runs where workspace_id = %L', pg_temp.u(101))), 'ERR 42501',
  'and so is the last run');
update public.workspaces set role_permissions = role_permissions - 'member' where id = pg_temp.u(101);
select is(pg_temp.run_as(3, format('select (public.export_my_data(%L) #>> ''{invoices_not_issued,0,code}'')', pg_temp.u(101))), 'server_fault',
  'a person exports what could not be made for them');
drop trigger synthetic_failure on public.expense_occurrences;
drop trigger synthetic_collision on public.expense_occurrences;
select is(public.sweep_expense_schedules() || pg_temp.refusals(101), '2', 'the next run writes both, and nothing is left');

-- ── the use of the month that is over ──
create function pg_temp.used(p_ws int) returns text language sql as $f$
  select count(*) || ' ' || count(*) filter (where i.period = to_char(date_trunc('month', public.workspace_today(i.workspace_id)) - interval '1 day', 'YYYY-MM'))
    from public.invoices i where i.workspace_id = pg_temp.u(p_ws) and i.kind = 'usage'
$f$;
update public.workspaces set billing_rules = billing_rules || '{"usage_auto": true, "usage_when_zero": true}' where id in (pg_temp.u(103), pg_temp.u(104));
select is(pg_temp.night() || ' ' || pg_temp.used(103) || ' ' || pg_temp.used(104), '0 0 0 0 0', 'the night issues no use of a month that ended before the business started');
select is(pg_temp.run_as(1, format('select public.sweep_billing_invoices(%L)::text', pg_temp.u(103))) || ' ' || pg_temp.used(103), '2 2 2',
  'whoever issues invoices still has that month issued when they start the run');
update public.billing_runs set started_on = date_trunc('month', public.workspace_today(workspace_id))::date - 1 where workspace_id = pg_temp.u(104);
update public.profiles set street = '', city = '', postal_code = '', address = '' where id = pg_temp.u(14);
select is(pg_temp.night() || ' ' || pg_temp.used(104), '1 1 1', 'a month that ended on the day it started comes at night');
select is(pg_temp.refusals(104), '242 usage customer_details_missing buyer_address', 'and whoever lacks an address stands in the list');
update public.profiles set street = '14 Synthetic Street', city = 'Capital', postal_code = '1000' where id = pg_temp.u(14);
select is(pg_temp.night() || ' ' || pg_temp.used(104), '1 2 2', 'with the address the next night issues it');
select is(pg_temp.night() || ' ' || pg_temp.used(104) || pg_temp.refusals(104), '0 2 2', 'once');
select is((select started_on = date_trunc('month', public.workspace_today(workspace_id))::date - 1 from public.billing_runs where workspace_id = pg_temp.u(104)), true,
  'no run moves the day the business started');

-- ── the right of the night run ends with the business ──
-- What the run may read while the row of a business is written, for a customer of each of the first and the third business.
create function pg_temp.reach() returns trigger language plpgsql as $f$
begin
  perform set_config('r.reach', concat_ws(' ', nullif(current_setting('r.reach', true), ''), right(new.workspace_id::text, 3) || ':'
    || case when public.may_view_member_finances(pg_temp.u(202)) then '101' else '' end
    || case when public.may_view_member_finances(pg_temp.u(232)) then '103' else '' end), true);
  if new.workspace_id = pg_temp.u(102) then raise exception 'synthetic' using errcode = 'XX000'; end if;
  return new;
end $f$;
create trigger synthetic_reach before insert on public.billing_runs for each row
  when (new.workspace_id in ('00000000-0000-4000-8000-000056190101', '00000000-0000-4000-8000-000056190102', '00000000-0000-4000-8000-000056190103'))
  execute function pg_temp.reach();
select is(pg_temp.night() || ' ' || current_setting('r.reach'), '0 101:101 103:103', 'in the night each business is read while its own run is on, and by no other; what the one that failed did is undone');
select is(coalesce(current_setting('deskilo.billing_run', true), ''), '', 'after the last one nothing is left of it, a business that failed among them');
drop trigger synthetic_reach on public.billing_runs;
do $$ begin perform set_config('deskilo.billing_run', pg_temp.u(101)::text, true); end $$;
select is(public.may_view_member_finances(pg_temp.u(202)) || ' ' || public.may_view_member_finances(pg_temp.u(232)), 'true false', 'the run of one business does not read another');
select is(pg_temp.run_as(4, format('select public.may_view_member_finances(%L)::text', pg_temp.u(202))), 'false', 'and a person who is signed in gains nothing by it');
do $$ begin perform set_config('deskilo.billing_run', '', true); end $$;

-- ── whoever calls ──
select is(public.may_view_member_finances(pg_temp.u(202)), false, 'after the run nobody without a session reads the figures of a customer');
select is(pg_temp.run_as(2, format('select public.sweep_billing_invoices(%L)::text', pg_temp.u(101))), 'ERR DKN01', 'who issues no invoices starts no run');
select is(pg_temp.run_as(1, 'select public.sweep_billing_invoices()::text'), 'ERR DKX13 request', 'nobody runs every business from the app');
select is(pg_temp.run_as(1, format('select public.sweep_billing_invoices(%L)::text', pg_temp.u(101))), '0', 'whoever issues invoices runs their own');

select * from finish();
rollback;
