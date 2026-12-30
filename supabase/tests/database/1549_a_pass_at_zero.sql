-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A pass whose price is 0.00 is handed out like any other: the carnet and the day package are there and count down, and no
-- charge of zero is written. One with a price is charged as before. A class pass at 0.00 is active at once, without an
-- invoice of 0.00. The person's own export lists a pass without a charge. Rolled back.
begin;
select plan(13);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005797' || lpad(n::text, 4, '0'))::uuid;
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
    v := 'ERR ' || sqlstate || ' ' || sqlerrm || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the charges of the person [n]: how many and their sum
create function pg_temp.charges(n int) returns text language sql as $f$
  select count(*) || ' ' || coalesce(sum(amount_cents), 0) from public.ledger_entries where member_id = pg_temp.u(n) and kind = 'charge'
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pass5797-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Studio Est', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "services": true, "sessions": true, "sessionPasses": true, "placeBooking": true, "carnets": true, "packages": true, "invoiceCreditNotes": true}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, overage_policy) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', 'blocked'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01', 'package');
update public.profiles set display_name = 'Lena Petit', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR'
 where id = pg_temp.u(2);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.credit_products (id, workspace_id, name, half_days, price_cents) values
  (pg_temp.u(401), pg_temp.u(101), 'Trial carnet', 4, 0), (pg_temp.u(402), pg_temp.u(101), 'Carnet 10', 10, 5000);
insert into public.packages (id, workspace_id, name, days, price_cents) values
  (pg_temp.u(411), pg_temp.u(101), 'Welcome days', 2, 0), (pg_temp.u(412), pg_temp.u(101), 'Five days', 5, 9000);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency) values
  (pg_temp.u(421), pg_temp.u(101), 'session_pass', 'Trial class', 1, 30, 0, 'EUR');

select unalike(pg_temp.run_as(1, format('select public.sell_credit(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(202), pg_temp.u(401))), 'ERR%', 'a carnet at 0.00 is handed out');
select is(pg_temp.charges(202), '0 0', 'without a charge of zero');
select is((select half_days || ' ' || price_cents || ' ' || (ledger_entry_id is null) from public.member_credits where member_id = pg_temp.u(202)), '4 0 true', 'and is there with its half-days');
select is(public.member_credit_balance_of(pg_temp.u(202)), 4, 'to be spent');
select is(pg_temp.run_as(2, format('select jsonb_array_length(public.export_my_data(%L) -> ''member_credits'')::text', pg_temp.u(101))), '1', 'the person''s own export lists it');

select unalike(pg_temp.run_as(2, format('select public.buy_package(%L, %L)::text', pg_temp.u(101), pg_temp.u(411))), 'ERR%', 'a day package at 0.00 is taken');
select is((select sum(half_days)::int from public.quota_extensions where member_id = pg_temp.u(202)) || ' ' || pg_temp.charges(202), '4 0 0', 'its days are there, without a charge of zero');

do $d$ begin
  perform pg_temp.run_as(1, format('select public.sell_credit(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(202), pg_temp.u(402)));
  perform pg_temp.run_as(2, format('select public.buy_package(%L, %L)::text', pg_temp.u(101), pg_temp.u(412)));
end $d$;
select is(pg_temp.charges(202), '2 14000', 'a pass with a price is charged as before');
select is((select count(*)::int from public.member_credits where member_id = pg_temp.u(202) and ledger_entry_id is not null), 1, 'and names its charge');

select set_config('t.e', pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null)::text',
  pg_temp.u(101), pg_temp.u(501), pg_temp.u(202), pg_temp.u(421), 'settled')), false);
select unalike(current_setting('t.e'), 'ERR%', 'a class pass at 0.00 is handed out');
select is((select state || ' ' || source_kind || ' ' || (source_invoice_id is null) || ' ' || (granted_by_member_id = pg_temp.u(201)) from public.session_entitlements where member_id = pg_temp.u(202) and product_id = pg_temp.u(421)), 'active grant true true', 'active at once, without an invoice of 0.00, in the name of who did it');
select is(pg_temp.run_as(1, format('select (public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null) ->> ''replayed'')', pg_temp.u(101), pg_temp.u(501), pg_temp.u(202), pg_temp.u(421), 'settled')),
  'true', 'asked twice it is one pass');
select is((select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)), 0, 'and no invoice was issued');

select * from finish();
rollback;
