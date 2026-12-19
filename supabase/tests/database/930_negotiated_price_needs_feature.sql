-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5248: a negotiated price applies only while Price negotiations is on. With the feature on, the deal's price is the
-- price of a service charge, a package and the month's fee, overage rate and discount. With it off, the catalogue's
-- applies, the statement still reports the deal as agreed but not applied, and the deal row is still stored. A charge
-- or package filed with the deal's price keeps its amount. Turned on again, the deal applies again. Rolled back.
begin;
select plan(20);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005248' || lpad(n::text, 4, '0'))::uuid;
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
-- a coffee charged to member 202 under request n at the unit price shown: the unit price filed, or the refusal
create function pg_temp.charge(p_request int, p_unit int) returns text language sql as $$
  select format('select public.record_service_charge_v1(%L, %L, %L, %L, 1, ''2026-11'', %s) ->> ''unit_cents''',
    pg_temp.u(100), pg_temp.u(900 + p_request), pg_temp.u(202), pg_temp.u(301), p_unit);
$$;
grant execute on function pg_temp.charge(int, int) to authenticated;
-- member 202's statement of November 2026
create function pg_temp.statement() returns text language sql as $$
  select format('select public.member_statement(%L, ''2026-11'')::text', pg_temp.u(202));
$$;
grant execute on function pg_temp.statement() to authenticated;
create function pg_temp.flag(p_on boolean) returns void language sql as $$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object('priceNegotiations', p_on)
   where id = pg_temp.u(100);
$$;
create function pg_temp.package_charges() returns text language sql as $$
  select coalesce(string_agg(amount_cents::text, ',' order by created_at, amount_cents), '')
    from public.ledger_entries
   where workspace_id = pg_temp.u(100) and member_id = pg_temp.u(202) and category = 'package';
$$;

do $setup$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'deal' || n || '@deskilo.test', '', now(), now(), now()
    from generate_series(1, 2) n;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
  values (pg_temp.u(100), 'Deals kept', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Pilote', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
          '{"moneyTab": true, "invoicing": true, "priceNegotiations": true}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at)
  values (pg_temp.u(201), pg_temp.u(100), pg_temp.u(1), true, true, '2026-01-01');
  insert into public.members (id, workspace_id, user_id, subscription_pct, overage_policy, joined_at)
  values (pg_temp.u(202), pg_temp.u(100), pg_temp.u(2), 100, 'package', '2026-01-01');
  insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(100), 'Standard', 20, true);
  insert into public.services (id, workspace_id, name, price_cents) values (pg_temp.u(301), pg_temp.u(100), 'Coffee', 150);
  insert into public.packages (id, workspace_id, name, days, price_cents, active)
  values (pg_temp.u(302), pg_temp.u(100), 'Two days', 2, 5000, true);
  delete from public.fee_bands where workspace_id = pg_temp.u(100);
  insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
  values (pg_temp.u(100), 0, 100, 25000, 1200);
  insert into public.price_negotiations (workspace_id, member_id, fee_cents, overage_fee_cents, discount_percent, items, valid_from, status)
  values (pg_temp.u(100), pg_temp.u(202), 15000, 900, 10,
          jsonb_build_object('services', jsonb_build_object(pg_temp.u(301)::text, 120),
                             'packages', jsonb_build_object(pg_temp.u(302)::text, 4000)),
          date '2020-01-01', 'active');
end
$setup$;

-- ── the feature on: the deal applies ──
select is(pg_temp.run_as(2, format('select public.negotiated_item_price(%L, ''services'', %L)::text', pg_temp.u(202), pg_temp.u(301))),
          '120', 'on: the deal''s item price is read');
select is(pg_temp.run_as(2, pg_temp.charge(1, 120)), '120', 'on: a service charge is filed at the deal''s price');
select isnt(pg_temp.run_as(2, format('select public.buy_package(%L, %L)::text', pg_temp.u(100), pg_temp.u(302))), 'null',
            'on: a package is bought');
select is(pg_temp.package_charges(), '4000', 'on: at the deal''s package price');
select set_config('t.on', pg_temp.run_as(2, pg_temp.statement()), true);
select is((current_setting('t.on')::jsonb ->> 'fee_cents')::int, 15000, 'on: the month''s fee is the deal''s');
select is((current_setting('t.on')::jsonb ->> 'overage_rate_cents')::int, 900, 'on: so is the overage rate');
select is((current_setting('t.on')::jsonb ->> 'discount_percent')::numeric, 10::numeric, 'on: and the discount');
select is(current_setting('t.on')::jsonb #>> '{negotiated,applied}', 'true', 'on: the statement says the deal is applied');

-- ── the feature off: the catalogue applies, the deal is kept ──
do $$ begin perform pg_temp.flag(false); end $$;
select is(pg_temp.run_as(2, format('select public.negotiated_item_price(%L, ''services'', %L)::text', pg_temp.u(202), pg_temp.u(301))),
          'null', 'off: no deal price is read');
select is(pg_temp.run_as(2, pg_temp.charge(2, 120)), 'ERR DK409', 'off: the deal''s price is no longer the one that applies');
select is(pg_temp.run_as(2, pg_temp.charge(3, 150)), '150', 'off: a service charge is filed at the catalogue price');
select isnt(pg_temp.run_as(2, format('select public.buy_package(%L, %L)::text', pg_temp.u(100), pg_temp.u(302))), 'null',
            'off: a package is bought');
select is(pg_temp.package_charges(), '4000,5000', 'off: at the catalogue price, and the package filed before keeps its amount');
select set_config('t.off', pg_temp.run_as(2, pg_temp.statement()), true);
select is((current_setting('t.off')::jsonb ->> 'fee_cents')::int, 25000, 'off: the month''s fee is the band''s');
select is((current_setting('t.off')::jsonb ->> 'overage_rate_cents')::int, 1200, 'off: so is the overage rate');
select is((current_setting('t.off')::jsonb ->> 'discount_percent')::numeric, 0::numeric, 'off: and no discount');
select is((current_setting('t.off')::jsonb #>> '{negotiated,active}') || ' ' || (current_setting('t.off')::jsonb #>> '{negotiated,applied}'),
          'true false', 'off: the statement reports the deal as agreed, not applied');
select is((select count(*)::int from public.price_negotiations
            where member_id = pg_temp.u(202) and status = 'active' and fee_cents = 15000),
          1, 'off: the deal is still stored as it was');
select is((select string_agg((payload ->> 'price_cents'), ',' order by created_at, payload ->> 'price_cents')
             from public.events where workspace_id = pg_temp.u(100) and type = 'service_charge'),
          '120,150', 'off: the charge filed with the deal keeps its price');

-- ── on again: the kept deal applies again ──
do $$ begin perform pg_temp.flag(true); end $$;
select is(pg_temp.run_as(2, format('select public.negotiated_item_price(%L, ''services'', %L)::text', pg_temp.u(202), pg_temp.u(301))),
          '120', 'on again: the kept deal applies again');

select * from finish();
rollback;
