-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4674 (1087): twice is once. A carnet sold, a package bought, an expense filed and an expense distributed under one
-- request id act once: the repeat answers the first result, marked replayed, and the database holds one of each; the
-- same id with other arguments is refused (DKG30) and acts not; a request without an id is refused (DKG11). The
-- billing rules are saved over what was read: a rule changed meanwhile refuses the save (DK409), the same save again
-- is unchanged, and the rules the form does not edit are kept. The requests are read by whoever holds
-- workspaceSettings, not by a member. Rolled back.
begin;
select plan(21);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004674' || lpad(n::text, 4, '0'))::uuid;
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
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
grant execute on function pg_temp.run_as(int, text) to authenticated;
grant execute on function pg_temp.u(int) to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'twice' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
values (pg_temp.u(100), 'Twice is once', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Pilote', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
        '{"moneyTab": true, "invoicing": true, "carnets": true, "placeBooking": true, "expenseRepartition": true, "expenses": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at, overage_policy)
values (pg_temp.u(201), pg_temp.u(100), pg_temp.u(1), true, true, '2026-01-01', 'package');
insert into public.members (id, workspace_id, user_id, subscription_pct, joined_at, customer_capacity)
values (pg_temp.u(202), pg_temp.u(100), pg_temp.u(2), 1, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(100), 'Standard', 20, true);
insert into public.packages (id, workspace_id, name, days, price_cents) values (pg_temp.u(301), pg_temp.u(100), 'Pack', 5, 5000);
insert into public.credit_products (id, workspace_id, name, half_days, price_cents) values (pg_temp.u(302), pg_temp.u(100), 'Carnet', 10, 9000);
insert into public.credit_products (id, workspace_id, name, half_days, price_cents) values (pg_temp.u(303), pg_temp.u(100), 'Other', 20, 15000);
delete from public.validation_policies where workspace_id = pg_temp.u(100);

-- ── G1: a carnet ──
select set_config('t.g1', pg_temp.run_as(1, format('select public.sell_credit_once(%L, %L, %L, %L)::text',
  pg_temp.u(100), pg_temp.u(202), pg_temp.u(302), pg_temp.u(901))), true);
select is(pg_temp.run_as(1, format('select (public.sell_credit_once(%L, %L, %L, %L) - ''replayed'')::text',
            pg_temp.u(100), pg_temp.u(202), pg_temp.u(302), pg_temp.u(901))),
          current_setting('t.g1'), 'G1: the carnet sold again under its request id answers the first carnet');
select is((select count(*)::int from public.member_credits where workspace_id = pg_temp.u(100)), 1, 'G1: and the customer holds one carnet');
select is((select count(*)::int from public.ledger_entries where workspace_id = pg_temp.u(100) and member_id = pg_temp.u(202)), 1,
          'G1: charged once');
select is(pg_temp.run_as(1, format('select public.sell_credit_once(%L, %L, %L, %L)::text',
            pg_temp.u(100), pg_temp.u(202), pg_temp.u(303), pg_temp.u(901))),
          'ERR DKG30', 'G1: the same request id for another carnet is refused');
select is((select count(*)::int from public.member_credits where workspace_id = pg_temp.u(100)), 1, 'G1: and sells nothing');

-- ── G2: a package ──
select set_config('t.g2', pg_temp.run_as(1, format('select public.buy_package_once(%L, %L, %L)::text',
  pg_temp.u(100), pg_temp.u(301), pg_temp.u(902))), true);
select is(pg_temp.run_as(1, format('select (public.buy_package_once(%L, %L, %L) - ''replayed'')::text',
            pg_temp.u(100), pg_temp.u(301), pg_temp.u(902))),
          current_setting('t.g2'), 'G2: the package bought again under its request id answers the first');
select is((select count(*)::int from public.quota_extensions where workspace_id = pg_temp.u(100)), 1, 'G2: and extends the quota once');

-- ── G3: an expense filed ──
select set_config('t.g3', pg_temp.run_as(1, format('select public.submit_expense_once(%L, 1250, ''supplies'', %L, ''the same expense'')::text',
  pg_temp.u(100), pg_temp.u(903))), true);
select is(pg_temp.run_as(1, format('select (public.submit_expense_once(%L, 1250, ''supplies'', %L, ''the same expense'') - ''replayed'')::text',
            pg_temp.u(100), pg_temp.u(903))),
          current_setting('t.g3'), 'G3: the expense filed again under its request id answers the first');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(100) and type = 'expense'), 1, 'G3: one expense awaits a decision');
select is(pg_temp.run_as(1, format('select public.submit_expense_once(%L, 1300, ''supplies'', %L, ''the same expense'')::text',
            pg_temp.u(100), pg_temp.u(903))),
          'ERR DKG30', 'G3: the same request id for another amount is refused');

-- ── G4: an expense distributed ──
select set_config('t.g4', pg_temp.run_as(1, format(
  'select public.distribute_expense_once(%L, ''Share'', 2000, ''custom'', ''2026-11'', jsonb_build_array(jsonb_build_object(''member_id'', %L, ''amount_cents'', 2000)), %L)::text',
  pg_temp.u(100), pg_temp.u(202), pg_temp.u(904))), true);
select is(pg_temp.run_as(1, format(
            'select (public.distribute_expense_once(%L, ''Share'', 2000, ''custom'', ''2026-11'', jsonb_build_array(jsonb_build_object(''member_id'', %L, ''amount_cents'', 2000)), %L) - ''replayed'')::text',
            pg_temp.u(100), pg_temp.u(202), pg_temp.u(904))),
          current_setting('t.g4'), 'G4: the distribution sent again under its request id answers the first');
select is((select count(*)::int from public.expense_repartitions where workspace_id = pg_temp.u(100)), 1, 'G4: one distribution');
select is(pg_temp.run_as(1, format('select public.sell_credit_once(%L, %L, %L, null)::text',
            pg_temp.u(100), pg_temp.u(202), pg_temp.u(302))),
          'ERR DKG11', 'a request without a request id is refused');

-- ── who reads the requests ──
select is(pg_temp.run_as(1, format('select count(*)::text from public.command_request where workspace_id = %L', pg_temp.u(100))), '4',
          'the owner reads the four requests');
select is(pg_temp.run_as(2, format('select count(*)::text from public.command_request where workspace_id = %L', pg_temp.u(100))), '0',
          'a member reads none');

-- ── G5: the billing rules over what was read ──
update public.workspaces set billing_rules = '{"repartition": {"method": "equal"}}'::jsonb where id = pg_temp.u(100);
-- B read the rules (nothing stored: the defaults) and turns the subscription run off
select is(pg_temp.run_as(1, format('select public.set_billing_rules_v2(%L, %L, %L) ->> ''status''', pg_temp.u(100),
            '{"subscription_auto": true, "usage_auto": true}', '{"subscription_auto": false, "usage_auto": true}')),
          'saved', 'G5: a save over what was read is saved');
select is((select billing_rules -> 'repartition' ->> 'method' from public.workspaces where id = pg_temp.u(100)), 'equal',
          'G5: and the rules the form does not edit are kept');
-- A read the same and saves its own change
select is(pg_temp.run_as(1, format('select public.set_billing_rules_v2(%L, %L, %L) ->> ''status''', pg_temp.u(100),
            '{"subscription_auto": true, "usage_auto": true}', '{"subscription_auto": true, "usage_auto": false}')),
          'ERR DK409', 'G5: a save from rules changed meanwhile is refused');
select is((select billing_rules ->> 'subscription_auto' || ' ' || coalesce(billing_rules ->> 'usage_auto', '-') from public.workspaces where id = pg_temp.u(100)),
          'false true', 'G5: and the other person''s change stands');
select is(pg_temp.run_as(1, format('select public.set_billing_rules_v2(%L, %L, %L) ->> ''status''', pg_temp.u(100),
            '{"subscription_auto": true, "usage_auto": true}', '{"subscription_auto": false, "usage_auto": true}')),
          'unchanged', 'G5: B''s save retried after a lost answer is unchanged');
select is(pg_temp.run_as(2, format('select public.set_billing_rules_v2(%L, %L, %L) ->> ''status''', pg_temp.u(100),
            '{}', '{"usage_auto": false}')),
          'ERR DKN01', 'G5: a member does not change the billing rules');

select * from finish();
rollback;
