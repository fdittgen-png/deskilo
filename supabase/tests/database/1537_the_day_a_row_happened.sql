-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1537: a row that a page shows with the day it was written says when it happened by the date of its business. In real time that column
-- stays empty and the evidence answers as before. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15360000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
grant execute on function pg_temp.u(int) to authenticated;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'happened-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
-- 1 stands on a chosen date, 2 has real time
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, feature_flags)
select pg_temp.u(100 + n), 'Happened ' || n, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000', 'vat_registered', 'FR123456789', 'REG-FR', now(),
  '{"systemDate": true, "assetRegister": true, "purchases": true, "invoicing": true, "moneyTab": true, "subscriptionInvoices": true}' from generate_series(1, 2) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(100 + n), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 2) n on conflict do nothing;
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) select pg_temp.u(100 + n), 0, 100, 4000, 1000 from generate_series(1, 2) n on conflict do nothing;
update public.profiles set first_name = 'Synthetic', last_name = 'Person', country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER' where id in (pg_temp.u(1), pg_temp.u(2));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, overage_policy, joined_at, customer_capacity)
select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), n = 1, n = 1, 'active', case when n = 2 then 100 else 0 end, 'blocked', '2020-01-01', case when n = 2 then 'business' end
  from generate_series(1, 2) w, generate_series(1, 2) n;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(101), '2031-01-31 16:30+01', '2031-01-31 16:30+01', pg_temp.u(1));
select set_config('deskilo.clock', '', true);
select set_config('request.jwt.claims', '', true);


select is((select count(*)::int from pg_attribute a join pg_class c on c.oid = a.attrelid where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attname = 'happened_at' and not a.attisdropped
   and exists (select 1 from pg_trigger t where t.tgrelid = c.oid and t.tgname = 'a0_business_time_row')), 32, 'each of the tables fills it in by its trigger');
with mine as materialized (select a.attrelid from pg_attribute a join pg_class c on c.oid = a.attrelid where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attname = 'happened_at')
select is((select string_agg(attrelid::regclass::text, ' ') from mine where has_column_privilege('authenticated', attrelid, 'happened_at', 'insert') or has_column_privilege('authenticated', attrelid, 'happened_at', 'update')
   or has_column_privilege('anon', attrelid, 'happened_at', 'insert') or has_column_privilege('anon', attrelid, 'happened_at', 'update')), null, 'and no person can write it');
insert into public.suppliers (id, workspace_id, supplier_number, name) select pg_temp.u(400 + w), pg_temp.u(100 + w), 'S-1', 'Synthetic supplier' from generate_series(1, 2) w;
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, currency, note, recipient_email, created_by_member_id)
select pg_temp.u(410 + w), pg_temp.u(100 + w), 2031, 1, pg_temp.u(400 + w), 'EUR', '', '', pg_temp.u(201 + 10 * w) from generate_series(1, 2) w;
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, currency, note, recipient_email, created_by_member_id, happened_at)
select pg_temp.u(413), pg_temp.u(101), 2031, 2, pg_temp.u(401), 'EUR', '', '', pg_temp.u(211), '2030-12-24 12:00+00';
select is((select date_trunc('minute', happened_at) from public.purchase_orders where id = pg_temp.u(411)), '2031-01-31 16:30+01'::timestamptz, 'a row on a chosen date happened in the chosen minute');
select ok((select created_datetime = now() from public.purchase_orders where id = pg_temp.u(411)), 'the evidence beside it is real');
select ok((select happened_at is null and created_datetime = now() from public.purchase_orders where id = pg_temp.u(412)), 'the row of a business in real time has only the evidence');
select is((select happened_at from public.purchase_orders where id = pg_temp.u(413)), '2030-12-24 12:00+00'::timestamptz, 'a moment that comes along stays');
select is((public.purchase_order_json(pg_temp.u(411)) ->> 'created_at')::timestamptz, public.business_now(pg_temp.u(101)), 'the page shows the chosen day');
select is((public.purchase_order_json(pg_temp.u(412)) ->> 'created_at')::timestamptz, now(), 'and the real one where the business has real time');

-- a credit that is moved, a history and the setup levels run on both sides
create function pg_temp.runs(p_what text, p_sql text) returns setof text language plpgsql as $f$
declare w int;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  for w in 1 .. 2 loop
    return next lives_ok(replace(replace(p_sql, '$1', quote_literal(pg_temp.u(100 + w))), '$2', quote_literal(pg_temp.u(202 + 10 * w))), p_what || case w when 1 then ' on the chosen date' else ' in real time' end);
  end loop;
end $f$;
select pg_temp.runs('the statement of a customer is read', 'select public.customer_statement_period_v1($1, $2, ''2026-01-01'', public.workspace_today($1))');
select pg_temp.runs('the open items of a customer are read', 'select * from public.customer_statement_items_of($1, array[$2::uuid], public.business_now($1))');
select pg_temp.runs('the check of a period is read', 'select * from public.period_check_moves($1, ''2020-01-01'', public.business_now($1))');
select pg_temp.runs('what left for the books is read', 'select public.period_check_exports($1, null, ''2020-01-01'', public.workspace_today($1), ''Europe/Paris'', ''{}'')');
select pg_temp.runs('what may become an asset is read', 'select public.asset_candidate_lines_v1($1)');
select pg_temp.runs('the setup levels are planned', 'select public.setup_levels_plan($1, ''{}'')');
-- utc-date: the old helper asks for the day of the server, so the new one is handed that same day
select is((select public.setup_current_levels_on(w.feature_flags, w.country_code, current_date) from public.workspaces w where w.id = pg_temp.u(102)),
  (select public.setup_current_levels(w.feature_flags, w.country_code) from public.workspaces w where w.id = pg_temp.u(102)), 'and on the day of the server they are what they were');
select * from finish();
rollback;
