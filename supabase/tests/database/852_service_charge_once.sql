-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5143: a service charge is filed once, at the price shown. Under one request id the charge is filed once and the
-- repeat answers the first event; the same id with another quantity is refused (DKG30); two ids are two charges; a
-- unit price other than the one that applies is refused (DK409) and files nothing, the deal's price included; months
-- 00 and 13 are refused (DKG11), for a quota extension too; a member does not file another member's charge (DKN01).
-- Rolled back.
begin;
select plan(14);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005143' || lpad(n::text, 4, '0'))::uuid;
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
-- a charge of member 202 under request n: quantity, period and the unit price shown
create function pg_temp.charge(p_request int, p_quantity int, p_period text, p_unit int) returns text language sql as $$
  select format('select (public.record_service_charge_v1(%L, %L, %L, %L, %s, %L, %s) - ''replayed'')::text',
    pg_temp.u(100), pg_temp.u(900 + p_request), pg_temp.u(202), pg_temp.u(301), p_quantity, p_period, p_unit);
$$;
grant execute on function pg_temp.charge(int, int, text, int) to authenticated;
create function pg_temp.charges() returns int language sql as $$
  select count(*)::int from public.events where workspace_id = pg_temp.u(100) and type = 'service_charge';
$$;

do $setup$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'charge' || n || '@deskilo.test', '', now(), now(), now()
    from generate_series(1, 3) n;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
  values (pg_temp.u(100), 'Charged once', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Pilote', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
          '{"moneyTab": true, "invoicing": true}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at)
  values (pg_temp.u(201), pg_temp.u(100), pg_temp.u(1), true, true, '2026-01-01');
  insert into public.members (id, workspace_id, user_id, joined_at)
  values (pg_temp.u(202), pg_temp.u(100), pg_temp.u(2), '2026-01-01'),
         (pg_temp.u(203), pg_temp.u(100), pg_temp.u(3), '2026-01-01');
  insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(100), 'Standard', 20, true);
  insert into public.services (id, workspace_id, name, price_cents) values (pg_temp.u(301), pg_temp.u(100), 'Coffee', 150);
end
$setup$;

-- ── once per request id ──
select set_config('t.first', pg_temp.run_as(2, pg_temp.charge(1, 2, '2026-11', 150)), true);
select is(current_setting('t.first')::jsonb ->> 'unit_cents', '150', 'the charge is filed at the price shown');
select is(pg_temp.run_as(2, pg_temp.charge(1, 2, '2026-11', 150)), current_setting('t.first'),
          'the same request again answers the first event');
select is(pg_temp.charges(), 1, 'and one charge is pending');
select is(pg_temp.run_as(2, pg_temp.charge(1, 3, '2026-11', 150)), 'ERR DKG30',
          'the same request id with another quantity is refused');
select is(pg_temp.charges(), 1, 'and files nothing');
select isnt(pg_temp.run_as(2, pg_temp.charge(2, 2, '2026-11', 150)), current_setting('t.first'),
            'another request id is another charge');
select is(pg_temp.charges(), 2, 'two charges are pending');

-- ── the price shown ──
select is(pg_temp.run_as(2, pg_temp.charge(3, 1, '2026-11', 120)), 'ERR DK409',
          'a unit price that is not the one that applies is refused');
select is(pg_temp.charges(), 2, 'and files nothing');
-- #5248: a deal applies only while Price negotiations is on
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || jsonb_build_object('priceNegotiations', true)
 where id = pg_temp.u(100);
insert into public.price_negotiations (workspace_id, member_id, items, valid_from, status)
values (pg_temp.u(100), pg_temp.u(202), jsonb_build_object('services', jsonb_build_object(pg_temp.u(301)::text, 120)),
        date '2020-01-01', 'active');
select is(pg_temp.run_as(2, pg_temp.charge(4, 1, '2026-11', 120)) :: jsonb ->> 'unit_cents', '120',
          'with a deal in force the deal''s price is the one filed');

-- ── the month ──
select is(pg_temp.run_as(2, pg_temp.charge(5, 1, '2026-00', 120)), 'ERR DKG11', 'month 00 is refused');
select is(pg_temp.run_as(2, pg_temp.charge(6, 1, '2026-13', 120)), 'ERR DKG11', 'month 13 is refused');
select is(pg_temp.run_as(2, format('select public.request_quota_extension(%L, ''2026-13'', 2)::text', pg_temp.u(100))),
          'ERR DKG11', 'a quota extension for month 13 is refused');

-- ── who may ──
select is(pg_temp.run_as(3, format('select public.record_service_charge_v1(%L, %L, %L, %L, 1, ''2026-11'', 150)::text',
            pg_temp.u(100), pg_temp.u(999), pg_temp.u(202), pg_temp.u(301))),
          'ERR DKN01', 'a member does not file another member''s charge');

select * from finish();
rollback;
