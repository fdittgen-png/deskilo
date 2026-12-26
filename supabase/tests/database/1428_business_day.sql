-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- The day, the VAT rate and the month of a sale are those of the business's own calendar.
--
-- Three businesses (Auckland, Paris, New York) whose rate goes from 20 to 10 percent on 1 January 2027. The day of a
-- moment is read from business_day itself. For everything that asks for "today", workspace_today is replaced inside
-- this transaction by one that reads the moment under test: a function that asked the server's clock instead of it
-- would answer with the real day and be seen. Two more businesses, 14 hours before and 11 hours behind UTC, sell at the
-- real clock: at every hour at least one of them has another day than UTC.
-- Rolled back.
begin;
select plan(18);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005620' || lpad(n::text, 4, '0'))::uuid;
$$;
-- p_sql as user n: its single answer as text, or 'ERR ' and the refusal
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlerrm;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
grant execute on function pg_temp.run_as(int, text) to authenticated;
grant execute on function pg_temp.u(int) to authenticated;

-- business b (its ids are b + 1 to b + 9) in time zone p_tz, whose rate changes on p_change: an owner, a member, a day
-- package, a carnet, a service and a supplier
create function pg_temp.business(b int, p_tz text, p_change date, p_country text default 'FR') returns void language plpgsql as $f$
begin
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
  values (pg_temp.u(b), 'Day ' || b, p_country, 'EUR', p_tz, pg_temp.u(1), '1 rue du Jour', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
          '{"moneyTab": true, "invoicing": true, "services": true, "placeBooking": true, "carnets": true, "expenseRepartition": true,
            "priceNegotiations": true, "supplyExpenses": true, "scheduledExpenses": true, "premisesLease": true, "salesTax": true}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at)
  values (pg_temp.u(b + 1), pg_temp.u(b), pg_temp.u(1), true, true, '2026-01-01');
  insert into public.members (id, workspace_id, user_id, subscription_pct, overage_policy, joined_at)
  values (pg_temp.u(b + 2), pg_temp.u(b), pg_temp.u(2), 100, 'package', '2026-01-01');
  delete from public.vat_rates where workspace_id = pg_temp.u(b);
  insert into public.vat_rates (id, workspace_id, label, percent, is_default, valid_from, valid_to)
  values (pg_temp.u(b + 3), pg_temp.u(b), 'Standard', 20, true, '2020-01-01', p_change);
  insert into public.vat_rates (id, workspace_id, label, percent, is_default, valid_from, supersedes_id)
  values (pg_temp.u(b + 4), pg_temp.u(b), 'Standard new', 10, false, p_change, pg_temp.u(b + 3));
  insert into public.services (id, workspace_id, name, price_cents) values (pg_temp.u(b + 5), pg_temp.u(b), 'Coffee', 150);
  insert into public.packages (id, workspace_id, name, days, price_cents, active, vat_rate_id)
  values (pg_temp.u(b + 6), pg_temp.u(b), 'Two days', 2, 5000, true, pg_temp.u(b + 3));
  insert into public.credit_products (id, workspace_id, name, half_days, price_cents)
  values (pg_temp.u(b + 7), pg_temp.u(b), 'Carnet', 3, 1500);
  insert into public.suppliers (id, workspace_id, supplier_number, name, status)
  values (pg_temp.u(b + 8), pg_temp.u(b), '1', 'SCI Les Halles', 'active');
end $f$;

-- one of each is sold in business b: a day package, a carnet, a service (entered and put on the bill, its month left to
-- the bill) and a shared expense of the current month; the refusals, if any
create function pg_temp.sell(b int) returns text language plpgsql as $f$
declare v text := ''; r text; v_event public.events;
begin
  r := pg_temp.run_as(2, format('select public.buy_package(%L, %L)', pg_temp.u(b), pg_temp.u(b + 6)));
  if r like 'ERR%' then v := v || r || '; '; end if;
  r := pg_temp.run_as(1, format('select public.sell_credit(%L, %L, %L)', pg_temp.u(b), pg_temp.u(b + 2), pg_temp.u(b + 7)));
  if r like 'ERR%' then v := v || r || '; '; end if;
  r := pg_temp.run_as(1, format('select public.record_service_charge(%L, %L, %L, 1)', pg_temp.u(b), pg_temp.u(b + 2), pg_temp.u(b + 5)));
  if r like 'ERR%' then v := v || r || '; ';
  else
    select * into v_event from public.events where id = r::uuid;
    v_event.payload := v_event.payload - 'period';
    perform public.event_ledger_entry(v_event);
  end if;
  r := pg_temp.run_as(1, format('select public.distribute_expense(%L, ''Heating'', 1000, ''custom'', %L, %L::jsonb)', pg_temp.u(b),
    to_char(public.workspace_today(pg_temp.u(b)), 'YYYY-MM'),
    jsonb_build_array(jsonb_build_object('member_id', pg_temp.u(b + 2), 'amount_cents', 1000))));
  if r like 'ERR%' then v := v || r || '; '; end if;
  return v;
end $f$;

-- what stands on the account of business b's member: each sale with its month and its rate
create function pg_temp.sold(b int) returns text language sql as $$
  select string_agg(split_part(description, ' ', 1) || ' ' || period || ' ' || trim_scale(vat_percent), ', '
                    order by split_part(description, ' ', 1) collate "C", period)
    from public.ledger_entries where workspace_id = pg_temp.u(b) and kind = 'charge';
$$;
-- the months and rates the services of business b were entered with, and the months whose days a package raised
create function pg_temp.entered(b int) returns text language sql as $$
  select (select string_agg((payload ->> 'period') || ' ' || trim_scale((payload ->> 'vat_percent')::numeric), ', ' order by payload ->> 'period')
            from public.events where workspace_id = pg_temp.u(b) and type = 'service_charge')
      || ' / ' || (select string_agg(period, ', ' order by period) from public.quota_extensions where workspace_id = pg_temp.u(b));
$$;

do $setup$
declare v_later date;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'day' || n || '@deskilo.test', '', now(), now(), now()
    from generate_series(1, 2) n;
  perform pg_temp.business(100, 'Pacific/Auckland', '2027-01-01');
  perform pg_temp.business(110, 'Europe/Paris', '2027-01-01');
  perform pg_temp.business(120, 'America/New_York', '2027-01-01', 'US');
  -- the rate changes on the later of the business's day and the day in UTC
  v_later := greatest((now() at time zone 'Pacific/Kiritimati')::date, (now() at time zone 'UTC')::date);
  perform pg_temp.business(130, 'Pacific/Kiritimati', v_later);
  v_later := greatest((now() at time zone 'Pacific/Pago_Pago')::date, (now() at time zone 'UTC')::date);
  perform pg_temp.business(140, 'Pacific/Pago_Pago', v_later);
end $setup$;

-- ── the day of a moment ──────────────────────────────────────────────────────────────────────────────────────
select is_empty($q$
  select x.b, x.at, x.day, public.business_day(pg_temp.u(x.b), x.at)
    from (values
      (100, '2026-12-31 10:30+00'::timestamptz, '2026-12-31'::date), (100, '2026-12-31 11:30+00', '2027-01-01'),
      (110, '2026-12-31 22:30+00', '2026-12-31'), (110, '2026-12-31 23:30+00', '2027-01-01'),
      (120, '2027-01-01 04:30+00', '2026-12-31'), (120, '2027-01-01 05:30+00', '2027-01-01')) x(b, at, day)
   where public.business_day(pg_temp.u(x.b), x.at) is distinct from x.day $q$,
  'the last and the first half hour of the year are a day of the old and of the new year, in Auckland, Paris and New York');
select is_empty($q$
  select x.b, x.at, x.day, public.business_day(pg_temp.u(x.b), x.at)
    from (values
      (100, '2026-04-04 11:30+00'::timestamptz, '2026-04-05'::date), (100, '2026-04-05 11:30+00', '2026-04-05'),
      (100, '2026-04-05 12:30+00', '2026-04-06'), (100, '2026-09-26 11:30+00', '2026-09-26'),
      (100, '2026-09-26 12:30+00', '2026-09-27'), (100, '2026-09-27 11:30+00', '2026-09-28'),
      (110, '2026-03-28 23:30+00', '2026-03-29'), (110, '2026-03-29 22:30+00', '2026-03-30'),
      (110, '2026-10-24 22:30+00', '2026-10-25'), (110, '2026-10-25 22:30+00', '2026-10-25'),
      (120, '2026-03-08 04:30+00', '2026-03-07'), (120, '2026-03-09 04:30+00', '2026-03-09'),
      (120, '2026-11-01 04:30+00', '2026-11-01'), (120, '2026-11-02 04:30+00', '2026-11-01')) x(b, at, day)
   where public.business_day(pg_temp.u(x.b), x.at) is distinct from x.day $q$,
  'the nights the clocks change keep their day');
select ok(not has_function_privilege('authenticated', 'public.business_day(uuid, timestamptz)', 'execute')
          and not has_function_privilege('anon', 'public.business_day(uuid, timestamptz)', 'execute')
          and not has_function_privilege('authenticated', 'public.workspace_today(uuid)', 'execute'),
  'neither is called by an app');

-- ── the real clock ───────────────────────────────────────────────────────────────────────────────────────────
select is(public.workspace_today(pg_temp.u(130)), public.business_day(pg_temp.u(130), now()), 'today is the day of now');
select is(pg_temp.sell(130) || pg_temp.sell(140), '', 'both sell at this hour');
select is(pg_temp.sold(130), (select format('Carnet %1$s %2$s, Coffee %1$s %2$s, Heating %1$s %2$s, Two %1$s %2$s', to_char(d, 'YYYY-MM'),
            case when d < (select valid_from from public.vat_rates where id = pg_temp.u(134)) then 20 else 10 end)
            from public.business_day(pg_temp.u(130), now()) d), '14 hours before UTC, month and rate are of the day over there');
select is(pg_temp.sold(140), (select format('Carnet %1$s %2$s, Coffee %1$s %2$s, Heating %1$s %2$s, Two %1$s %2$s', to_char(d, 'YYYY-MM'),
            case when d < (select valid_from from public.vat_rates where id = pg_temp.u(144)) then 20 else 10 end)
            from public.business_day(pg_temp.u(140), now()) d), 'and 11 hours behind it too');

-- ── the last and the first half hour of the year ─────────────────────────────────────────────────────────────
-- today, at the moment under test
create or replace function public.workspace_today(p_workspace_id uuid) returns date
language sql stable security definer set search_path = public as $$
  select public.business_day(p_workspace_id, current_setting('t.at')::timestamptz)
$$;
-- half past eleven on 31 December, or half past midnight on 1 January, on the clock of business b
create function pg_temp.moment(b int, p_new_year boolean) returns void language sql as $$
  select set_config('t.at', ((case when p_new_year then timestamp '2027-01-01 00:30' else timestamp '2026-12-31 23:30' end)
                             at time zone w.timezone)::text, true) from public.workspaces w where w.id = pg_temp.u(b);
$$;
-- the lease of business b as its owner reads it
create function pg_temp.lease(b int) returns public.premises_leases language sql as $$
  select l from public.premises_leases l where l.workspace_id = pg_temp.u(b);
$$;
create temp table seen (b int, what text, answer text);

do $year$
declare
  b int;
  v text;
begin
  foreach b in array array[100, 110, 120] loop
    perform pg_temp.moment(b, false);
    insert into seen values (b, 'refused', pg_temp.sell(b));
    insert into seen values (b, 'rate of a day not named',
      trim_scale(public.workspace_default_vat_percent(pg_temp.u(b))) || ' ' || trim_scale(public.workspace_tariff_vat_percent(pg_temp.u(b))));
    v := pg_temp.run_as(1, format('select public.save_premises_lease_v1(%L, null, 0, %L::jsonb, %L)', pg_temp.u(b),
      jsonb_build_object('supplier_id', pg_temp.u(b + 8), 'premises', '12 rue des Halles', 'starts_on', '2026-01-01', 'notice_months', 3), gen_random_uuid()));
    v := pg_temp.run_as(1, format('select public.add_lease_term_v1(%L, %L, 1, ''service_charge_advance'', '''', 20000, 1, ''2026-01-01'', %L)',
      pg_temp.u(b), (pg_temp.lease(b)).id, gen_random_uuid()));
    insert into seen values (b, 'settled', left(pg_temp.run_as(1, format('select public.settle_lease_charges_v1(%L, %L, 2, ''2026-01-01'', ''2027-01-01'', 1, ''2027-02-01'', %L)',
      pg_temp.u(b), (pg_temp.lease(b)).id, gen_random_uuid())), 40));
    v := pg_temp.run_as(1, format('select public.give_lease_notice_v1(%L, %L, 2, ''2026-09-01'', ''2027-01-01'', ''We move'', %L)',
      pg_temp.u(b), (pg_temp.lease(b)).id, gen_random_uuid()));
    insert into seen values (b, 'lease', (pg_temp.lease(b)).status || ' ' || (public.premises_lease_json(pg_temp.lease(b)) ->> 'status'));
    insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
    values (pg_temp.u(b), pg_temp.u(b + 2), 'credit', 'payment', 700, 'Paid', '2026-12');
    insert into seen values (b, 'spare', pg_temp.run_as(1, format('select public.member_account(%L) ->> ''credit_cents''', pg_temp.u(b + 2))));

    perform pg_temp.moment(b, true);
    insert into seen values (b, 'refused', pg_temp.sell(b));
    insert into seen values (b, 'rate of a day not named',
      trim_scale(public.workspace_default_vat_percent(pg_temp.u(b))) || ' ' || trim_scale(public.workspace_tariff_vat_percent(pg_temp.u(b))));
    insert into seen values (b, 'lease', public.premises_lease_json(pg_temp.lease(b)) ->> 'status');
    insert into seen values (b, 'settled', left(pg_temp.run_as(1, format('select public.settle_lease_charges_v1(%L, %L, 3, ''2026-01-01'', ''2027-01-01'', 1, ''2027-02-01'', %L) ->> ''revision''',
      pg_temp.u(b), (pg_temp.lease(b)).id, gen_random_uuid())), 40));
    insert into seen values (b, 'spare', pg_temp.run_as(1, format('select public.member_account(%L) ->> ''credit_cents''', pg_temp.u(b + 2))));
    v := pg_temp.run_as(1, format('select public.propose_price_negotiation(%L, 9000)', pg_temp.u(b + 2)));
    insert into seen values (b, 'deal', (select valid_from::text from public.price_negotiations where member_id = pg_temp.u(b + 2)));
    insert into seen values (b, 'licence', pg_temp.run_as(1, format('select public.workspace_licence_status(%L) ->> ''evaluated_on''', pg_temp.u(b))));
  end loop;
end $year$;

-- what the three businesses answered to [p_what], as one line when they all answered the same
create function pg_temp.answers(p_what text) returns text language sql as $$
  select string_agg(distinct x.line, ' | ') from (
    select b, string_agg(answer, ', ' order by ctid) as line from seen where what = p_what group by b having count(*) > 0) x;
$$;

select is(pg_temp.answers('refused'), ', ', 'everything is sold on both sides of midnight');
select is((select string_agg(distinct pg_temp.sold(b), ' | ') from unnest(array[100, 110, 120]) b),
  'Carnet 2026-12 20, Carnet 2027-01 10, Coffee 2026-12 20, Coffee 2027-01 10, Heating 2026-12 20, Heating 2027-01 10, Two 2026-12 20, Two 2027-01 10',
  'a carnet, a service, a shared expense and a day package have the month and the rate of one day, in all three');
select is((select string_agg(distinct pg_temp.entered(b), ' | ') from unnest(array[100, 110, 120]) b),
  '2026-12 20, 2027-01 10 / 2026-12, 2027-01', 'the service is entered, and the days are raised, in the same month');
select is(pg_temp.answers('rate of a day not named'), '20 20, 10 10', 'the rate of a day nobody names is the one of the business''s day');
select is(pg_temp.answers('lease'), 'notice_given notice_given, ended', 'a lease ends on its last day in the business''s calendar');
select is(pg_temp.answers('settled'), 'ERR a period is settled once it is over, 4', 'and a period is settled from its last day on');
select is(pg_temp.answers('spare'), '0, 700', 'a payment for December is spare from the first of January on');
select is(pg_temp.answers('deal') || ' ' || pg_temp.answers('licence'), '2027-01-01 2027-01-01',
  'a deal without a first day begins with the business''s month, and its licence is read on its day');

-- ── a certificate that begins and ends today ─────────────────────────────────────────────────────────────────
do $certificate$
begin
  perform pg_temp.moment(120, true);
  insert into seen values (120, 'certificate', left(pg_temp.run_as(1, format(
    'select public.set_tax_exemption_certificate(%L, %L, ''nonprofit'', ''NY'', ''ST-119.1'', null, null, '''')', pg_temp.u(120), pg_temp.u(122))), 3));
end $certificate$;
select is((select valid_from::text from public.tax_exemption_certificates where member_id = pg_temp.u(122)), '2027-01-01',
  'a certificate without a first day begins on the business''s day');
do $certificate$
begin
  insert into seen values (120, 'in force', (public.sales_tax_certificate_of(pg_temp.u(120), pg_temp.u(122), 'NY', null) is not null)::text);
  perform pg_temp.run_as(1, format('select public.end_tax_exemption_certificate(%L, null)',
    (select id from public.tax_exemption_certificates where member_id = pg_temp.u(122))));
  perform pg_temp.moment(120, false);
  insert into seen values (120, 'in force', (public.sales_tax_certificate_of(pg_temp.u(120), pg_temp.u(122), 'NY', null) is not null)::text);
end $certificate$;
select is(pg_temp.answers('in force'), 'true, false', 'it counts on that day and not half an hour before midnight');
select is((select valid_to::text from public.tax_exemption_certificates where member_id = pg_temp.u(122)), '2027-01-01',
  'ended without a day, it ends on the business''s day');

select * from finish();
rollback;
