-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The fees of a month are invoiced once its extras are, each once; credits alone make no document; an invoice names the business
-- where its customer pressed the button; a closed period says who closed it. Rolled back.
--
-- Worked out by hand: a plan of 100 % costs 100.00 and one of 50 % costs 50.00. Person 2 (100 %) has 74.70 of extras. Person 3
-- (50 %) has 87.50 of an approved expense. The owner (no plan) has 87.50 of their own. 100.00 + 50.00 = 150.00 of fees.
begin;
select plan(42);
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005943' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'fees-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code,
                               vat_regime, legal_id, vat_regime_confirmed_at, billing_rules, feature_flags, vat_id)
values (pg_temp.u(101), 'Atelier', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000',
        'vat_registered', 'REG-FR', now(), '{"subscription_auto": true, "subscription_advance_days": 0, "usage_auto": true}',
        '{"invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "usageInvoices": true, "services": true,
          "accountingBook": true, "accountingPeriods": true}', 'FR123456789');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(101), 'Synthetic standard', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
delete from public.fee_bands where workspace_id = pg_temp.u(101);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
values (pg_temp.u(101), 0, 50, 5000, 1000), (pg_temp.u(101), 50, 100, 10000, 1000);
update public.profiles set display_name = 'Person ' || right(id::text, 1), first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 1),
       country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-C'
 where id in (select pg_temp.u(n) from generate_series(1, 6) n);
delete from public.members where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, overage_policy, joined_at, customer_capacity)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', pct, 'blocked', '2020-01-01', 'business'
  from (values (1, 0), (2, 100), (3, 50), (4, 100), (5, 0), (6, 50)) as s(n, pct);
create function pg_temp.first(p_months int) returns date language sql as $f$
  select (date_trunc('month', public.workspace_today(pg_temp.u(101))) + make_interval(months => p_months))::date $f$;
create function pg_temp.month() returns text language sql as $f$ select to_char(pg_temp.first(-1), 'YYYY-MM') $f$;
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, vat_percent)
values (pg_temp.u(101), pg_temp.u(202), 'charge', 'service', 'Day pass', 7470, pg_temp.month(), 20),
       (pg_temp.u(101), pg_temp.u(203), 'credit', 'expense', 'Train ticket', 8750, pg_temp.month(), 0),
       (pg_temp.u(101), pg_temp.u(201), 'credit', 'expense', 'Train ticket', 8750, pg_temp.month(), 0);
-- a transfer that came before any invoice of its month
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, vat_percent, created_at)
values (pg_temp.u(101), pg_temp.u(206), 'credit', 'payment', 'Transfer', 20000, pg_temp.month(), 0, now() - interval '1 hour');

create function pg_temp.issue(p_by int, p_member int, p_kind text, p_replaces uuid default null) returns text language sql as $f$
  select pg_temp.run_as(p_by, format('select public.create_invoice(%L, %L, %L, %L, false, %L)', pg_temp.u(101), pg_temp.u(p_member), pg_temp.month(), p_replaces, p_kind)) $f$;
-- one step of the night run, with the mark the run sets
create function pg_temp.try(p_member int, p_kind text) returns boolean language plpgsql as $f$
declare v boolean;
begin
  perform set_config('deskilo.billing_run', pg_temp.u(101)::text, true);
  v := public.billing_invoice_try(pg_temp.u(101), pg_temp.u(p_member), pg_temp.month(), p_kind, false);
  perform set_config('deskilo.billing_run', '', true);
  return v;
end $f$;
-- the standing invoices of a member for the month: kind, amount and the name of who issued it
create function pg_temp.standing(p_member int) returns text language sql as $f$
  select coalesce(string_agg(i.kind || ' ' || i.total_cents || ' ' || i.issuer_name, ', ' order by i.kind), 'none')
    from public.invoices i where i.member_id = pg_temp.u(p_member) and i.period = pg_temp.month() and i.voided_at is null $f$;
create function pg_temp.total(p_member int) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.preview_invoice(%L, %L, %L) ->> ''total_cents''', pg_temp.u(101), pg_temp.u(p_member), pg_temp.month())) $f$;

-- ── the fee after the extras ──
select ok(pg_temp.try(202, 'usage'), 'the night run invoices the extras');select is(pg_temp.standing(202), 'usage 7470 Person 1', 'for 74.70, in the name of the owner');
select is(pg_temp.issue(1, 202, 'full'), 'ERR DKI07', 'the whole month is refused from then on');
select ok(pg_temp.try(202, 'subscription'), 'the night run issues the fee that is left');
select is(pg_temp.standing(202), 'subscription 10000 Person 1, usage 7470 Person 1', 'for 100.00, beside the extras');
select ok(not pg_temp.try(202, 'subscription'), 'a second night issues no second fee');
select ok(pg_temp.issue(1, 204, 'subscription') not like 'ERR%', 'a fee issued by hand');
select ok(not pg_temp.try(204, 'subscription'), 'is not issued again at night');
select lives_ok($$ select public.billing_business_run(pg_temp.u(101)) $$, 'a whole night run goes through');
select is(public.billing_business_run(pg_temp.u(101)), 0, 'a second night invoices nothing');
select is(pg_temp.standing(202), 'subscription 10000 Person 1, usage 7470 Person 1', 'the fee beside the extras still stands once');
select is((select max(n) from (select count(*) n from public.invoices where workspace_id = pg_temp.u(101) and voided_at is null
             group by member_id, period, kind) c), 1::bigint, 'and nobody has two invoices of a kind for a month');

-- ── credits alone ──
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
select is(public.invoice_lines_for(pg_temp.u(201), pg_temp.month(), 'full'), '[]'::jsonb, 'the own expense of the owner is no line of a document');
select set_config('request.jwt.claims', '', true);
select is(pg_temp.issue(1, 201, 'full'), 'ERR DKN02', 'issuing it by hand: nothing to invoice');
select ok(not pg_temp.try(201, 'usage'), 'nor at night');
select is(pg_temp.standing(201), 'none', 'so there is no credit note');
select is(pg_temp.total(201), '-8750', 'and the 87.50 stay on the account');
select is(pg_temp.run_as(1, format('select string_agg(m ->> ''member_id'', '','') from jsonb_array_elements(public.preview_invoices_v1(%L, %L, array[%L]::uuid[]) -> ''members'') m',
  pg_temp.u(101), pg_temp.month(), pg_temp.u(201))), 'null', 'the list of who has a month to invoice leaves it out');
select ok(pg_temp.standing(203) in ('none', 'subscription 5000 Person 1'), 'of the fee and a larger expense, the night makes the fee or nothing');
select ok(pg_temp.standing(203) <> 'none' or pg_temp.try(203, 'subscription'), 'the fee of 50.00 is issued');
select ok(not pg_temp.try(203, 'usage'), 'and the 87.50 beside it make no credit note');
select is(pg_temp.standing(203), 'subscription 5000 Person 1', 'the fee stands alone');

-- ── a month of 0.00 ──
select throws_ok(format($$ insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period)
  values (%L, %L, 'charge', 'service', 'Free trial', 0, %L) $$, pg_temp.u(101), pg_temp.u(205), pg_temp.month()), '23514', null, 'the account takes no entry of 0.00');
select is(pg_temp.total(205), '0', 'so a month of 0.00 is one without a line');
select is(pg_temp.issue(1, 205, 'full'), 'ERR DKN02', 'which is nothing to invoice');
select ok(not pg_temp.try(205, 'usage'), 'nor at night');
select is(pg_temp.standing(205), 'none', 'so there is no invoice of 0.00');
select set_config('deskilo.billing_run', pg_temp.u(101)::text, true);
select ok(public.billing_invoice_try(pg_temp.u(101), pg_temp.u(205), pg_temp.month(), 'usage', true), 'unless the business wants one each month');
select set_config('deskilo.billing_run', '', true);
select is(pg_temp.standing(205), 'usage 0 Person 1', 'and then it stands for 0.00');

-- ── a document that takes the place of another ──
select ok(pg_temp.issue(1, 202, 'usage', (select id from public.invoices where member_id = pg_temp.u(202) and kind = 'usage')) not like 'ERR%', 'the extras are corrected');
select is(pg_temp.standing(202), 'subscription 10000 Person 1, usage 7470 Person 1', 'for the same lines, the fee untouched');

-- ── who issued it ──
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, vat_percent)
values (pg_temp.u(101), pg_temp.u(201), 'charge', 'service', 'Coffee', 9750, pg_temp.month(), 20);
select ok(pg_temp.issue(1, 201, 'usage') not like 'ERR%', 'the owner invoices their own use');
select is(pg_temp.standing(201), 'usage 1000 Atelier', '97.50 less 87.50, issued by the business and not by its customer');
select is((select issuer_member_id from public.invoices where member_id = pg_temp.u(201)), pg_temp.u(201), 'who pressed stays on the row');
select is((select string_agg(public.invoice_issued_by(pg_temp.u(101), m, c.id, 'Atelier'), ', ' order by m.id, c.id) from public.members m, public.members c
            where m.id in (pg_temp.u(201), pg_temp.u(202)) and c.id in (pg_temp.u(202), pg_temp.u(203))),
  'Person 1, Person 1, Atelier, Atelier', 'a person is named only where they may issue and are not the customer');

-- ── a credit larger than the fee ──
-- Worked out by hand: a payment of 200.00 and a fee of 50.00 leave 150.00 to the customer, an expense of 87.50 and a fee of 50.00
-- leave 37.50. The account takes a payment made before an invoice of its month as used up by that invoice, whatever its amount, and
-- it does not count an expense. What is left over comes back through the credit note of the month alone: an invoice of the fee
-- without it would use up the whole 200.00 or the whole 87.50, and the customer would owe 50.00.
create function pg_temp.net(p_member int) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.member_account(%L) ->> ''net_position_cents''', pg_temp.u(p_member))) $f$;
do $$ begin
  perform pg_temp.try(203, 'subscription');
  perform pg_temp.try(206, 'subscription');
  -- the business had started before the month, so its night run invoices the use of the month
  update public.billing_runs set started_on = pg_temp.first(-3) where workspace_id = pg_temp.u(101);
end $$;
select is(public.billing_business_run(pg_temp.u(101)), 2, 'the whole night run issues the two credit notes');
select is(pg_temp.net(206), '15000', 'of 200.00 paid and a fee of 50.00 the customer keeps 150.00');
select is(pg_temp.net(203), '3750', 'of an expense of 87.50 and a fee of 50.00 they keep 37.50');
select is(pg_temp.standing(206) || ', ' || pg_temp.standing(203), 'subscription 5000 Person 1, usage -20000 Person 1, subscription 5000 Person 1, usage -8750 Person 1',
  'each fee stands beside its credit note');
select is(public.billing_business_run(pg_temp.u(101)), 0, 'a second night invoices nothing');
select is(pg_temp.net(206) || ' ' || pg_temp.net(203), '15000 3750', 'and changes neither account');

-- ── who closed a period ──
select is(pg_temp.run_as(1, format('select public.close_book_period_v1(%L, %L, %L) ->> ''closed_by''', pg_temp.u(101), pg_temp.first(-3), pg_temp.first(-2) - 1)),
  'Person 1', 'a closed period says who closed it');
select * from finish();
rollback;
