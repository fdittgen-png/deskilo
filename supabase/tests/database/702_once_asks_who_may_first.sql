-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4674 (1100): a repeated request is answered only to someone allowed to make it. For a carnet sold, a package bought,
-- an expense filed and an expense distributed, a request id that holds an answer is sent again by a person who may not
-- make that request (a member without the right, or someone outside the business): it is refused, and the answer is
-- not given. Whoever made the request still gets it again. Rolled back.
begin;
select plan(6);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004675' || lpad(n::text, 4, '0'))::uuid;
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

-- 1 the owner, 2 a member without the right to issue invoices, 3 someone outside the business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'whomay' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
values (pg_temp.u(100), 'Who may', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Pilote', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
        '{"moneyTab": true, "invoicing": true, "carnets": true, "placeBooking": true, "expenseRepartition": true, "expenses": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at, overage_policy)
values (pg_temp.u(201), pg_temp.u(100), pg_temp.u(1), true, true, '2026-01-01', 'package');
insert into public.members (id, workspace_id, user_id, subscription_pct, joined_at, customer_capacity)
values (pg_temp.u(202), pg_temp.u(100), pg_temp.u(2), 1, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(100), 'Standard', 20, true);
insert into public.packages (id, workspace_id, name, days, price_cents) values (pg_temp.u(301), pg_temp.u(100), 'Pack', 5, 5000);
insert into public.credit_products (id, workspace_id, name, half_days, price_cents) values (pg_temp.u(302), pg_temp.u(100), 'Carnet', 10, 9000);
delete from public.validation_policies where workspace_id = pg_temp.u(100);

create function pg_temp.sell(n int) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.sell_credit_once(%L, %L, %L, %L)::text',
    pg_temp.u(100), pg_temp.u(202), pg_temp.u(302), pg_temp.u(901)));
$$;
create function pg_temp.buy(n int) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.buy_package_once(%L, %L, %L)::text', pg_temp.u(100), pg_temp.u(301), pg_temp.u(902)));
$$;
create function pg_temp.submit(n int) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.submit_expense_once(%L, 1250, ''supplies'', %L, ''paper'')::text',
    pg_temp.u(100), pg_temp.u(903)));
$$;
create function pg_temp.distribute(n int) returns text language sql as $$
  select pg_temp.run_as(n, format(
    'select public.distribute_expense_once(%L, ''Share'', 2000, ''custom'', ''2026-11'', jsonb_build_array(jsonb_build_object(''member_id'', %L, ''amount_cents'', 2000)), %L)::text',
    pg_temp.u(100), pg_temp.u(202), pg_temp.u(904)));
$$;

-- each request made once by whoever may
create temp table made as select pg_temp.sell(1) sell, pg_temp.buy(1) buy, pg_temp.submit(1) submit, pg_temp.distribute(1) dist;
select ok((select sell not like 'ERR%' and buy not like 'ERR%' and submit not like 'ERR%' and dist not like 'ERR%' from made),
          'the owner makes the four requests');

select alike(pg_temp.sell(2), 'ERR DKN01', 'a member without the right sends the carnet''s request again: refused, no answer');
select alike(pg_temp.buy(3), 'ERR DKN01', 'someone outside the business sends the package''s request again: refused');
select alike(pg_temp.submit(3), 'ERR DKN01', 'someone outside the business sends the expense''s request again: refused');
select alike(pg_temp.distribute(2), 'ERR %', 'a member without the right sends the distribution''s request again: refused');
select is((pg_temp.sell(1)::jsonb - 'replayed')::text, (select sell from made), 'whoever made the request still gets its answer');

select * from finish();
rollback;
