-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4173 (G6, leaf 4): a valuation over lots bought in two currencies is never summed across them. A lot's cost is kept in
-- the business's own currency (the price of a foreign order converted at the rate recorded when it was put away), with
-- the currency and rate it was bought in beside it. So a business in euros that holds a lot bought in euros and one bought
-- in dollars values both in euros: the total is in euros and is the sum of its lines, and the dollar lot's line says what
-- it was bought in and at what rate -- no dollar amount is added to a euro one. A currency without its rate is refused at
-- the door. A house of the organisation in Swiss francs values its stock in francs, on its own; one business cannot read
-- the other's value. Rolled back.
begin;
select plan(9);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- a place of business ws by its code, or the supplier's by its kind
create or replace function pg_temp.loc(ws int, p text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(ws) and (code = p or kind = p)
   order by (code = p) desc, created_datetime limit 1
$f$;
-- a receipt of new lots into MAIN of business ws, as user n: each lot {code, qty, cost (minor, the business's currency),
-- and the currency and rate it was bought in, or none}
create or replace function pg_temp.receive(n int, ws int, item int, p_lots jsonb) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(n), format('select public.stock_move_v1(%L, gen_random_uuid(), %L::jsonb, %L)::text', pg_temp.u(ws),
    (select jsonb_agg(jsonb_build_object('item_id', pg_temp.u(item), 'quantity', l ->> 'qty', 'from', pg_temp.loc(ws, 'supplier'),
       'to', pg_temp.loc(ws, 'MAIN'), 'new_lot', jsonb_strip_nulls(jsonb_build_object('code', l ->> 'code', 'total_cost_minor', l -> 'cost',
         'source_currency', l ->> 'currency', 'source_rate', l ->> 'rate'))))
       from jsonb_array_elements(p_lots) l), 'receipt'))
$f$;
create or replace function pg_temp.value(n int, ws int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(n), format('select public.stock_valuation_v1(%L)::text', pg_temp.u(ws)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'valcur' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Valuation EUR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "stockManagement": true, "stockLots": true}', '{}'),
  (pg_temp.u(102), 'Valuation CHF', 'CH', 'CHF', 'Europe/Zurich', pg_temp.u(2), '{"services": true, "stockManagement": true, "stockLots": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Coffee', 900, true, 'piece', 'lot', true),
  (pg_temp.u(302), pg_temp.u(102), 'Coffee', 900, true, 'piece', 'lot', true);

-- the euro business: 2 bags bought in euros for 10.00; 4 bought in dollars, 40.00 at 0.92 = 36.80 euros
select ok(pg_temp.receive(1, 101, 301, '[{"code": "EUR-1", "qty": "2", "cost": 1000},
                                         {"code": "USD-1", "qty": "4", "cost": 3680, "currency": "USD", "rate": "0.92"}]') like '{%',
  'fixture: a lot bought in euros and one bought in dollars, both costed in euros');
select ok(pg_temp.receive(2, 102, 302, '[{"code": "CHF-1", "qty": "1", "cost": 500}]') like '{%',
  'fixture: the Swiss house holds a lot costed in francs');

select set_config('v.a', pg_temp.value(1, 101), false);
select is((current_setting('v.a')::jsonb ->> 'currency') || ' ' || (current_setting('v.a')::jsonb ->> 'known_total_minor'), 'EUR 4680',
  'the euro business values both lots in euros: 46.80');
select is((current_setting('v.a')::jsonb ->> 'known_total_minor')::bigint,
  (select sum((l ->> 'value_minor')::bigint)::bigint from jsonb_array_elements(current_setting('v.a')::jsonb -> 'lines') l),
  'and its total is the sum of its lines, nothing else added');
select is((select string_agg(coalesce(l ->> 'source_currency', '-') || ':' || coalesce(l ->> 'source_rate', '-') || ':' || (l ->> 'value_minor'), ' '
                              order by l ->> 'value_minor')
             from jsonb_array_elements(current_setting('v.a')::jsonb -> 'lines') l),
  '-:-:1000 USD:0.92:3680', 'the dollar lot''s line says what it was bought in and at what rate; its value is in euros');
select is((select string_agg(e.key, ',' order by e.key) from jsonb_each(current_setting('v.a')::jsonb) e where e.key like '%currenc%'),
  'currency', 'the valuation states one currency, the business''s: there is no total by the currency a lot was bought in');

select is(pg_temp.receive(1, 101, 301, '[{"code": "USD-2", "qty": "1", "cost": 900, "currency": "USD"}]') like 'ERR 23514%', true,
  'a lot naming the currency it was bought in without its rate is refused');

select is((pg_temp.value(2, 102)::jsonb ->> 'currency') || ' ' || (pg_temp.value(2, 102)::jsonb ->> 'known_total_minor') || ' / '
          || (pg_temp.value(1, 101)::jsonb ->> 'known_total_minor'), 'CHF 500 / 4680',
  'the Swiss house values its own stock in francs; the euro business''s total is unchanged');
select is(pg_temp.value(1, 102) like 'ERR%', true, 'one business cannot read the other''s value');

select * from finish();
rollback;
