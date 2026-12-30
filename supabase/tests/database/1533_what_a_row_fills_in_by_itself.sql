-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1533: a row that takes the time by itself gets the time of its business. A moment that is handed in stays, a business in real time
-- keeps the time of the server, and an issued invoice carries one moment, in its signed form and in its row. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15300000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
grant execute on function pg_temp.u(int) to authenticated;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'stamp-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
-- 1 stands on a chosen date, 2 has real time
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, feature_flags)
select pg_temp.u(100 + n), 'Stamp ' || n, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000', 'vat_registered', 'FR123456789', 'REG-FR', now(),
  '{"systemDate": true, "invoicing": true, "moneyTab": true, "subscriptionInvoices": true}' from generate_series(1, 2) n;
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

insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload)
select pg_temp.u(300 + w), pg_temp.u(100 + w), 'expense', 'created', pg_temp.u(201 + 10 * w), pg_temp.u(201 + 10 * w), '{"amount_cents": 1}' from generate_series(1, 2) w;
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, created_at)
select pg_temp.u(303), pg_temp.u(101), 'expense', 'created', pg_temp.u(211), pg_temp.u(211), '{"amount_cents": 1}', '2030-12-24 12:00+00';
select is((select date_trunc('minute', created_at) from public.events where id = pg_temp.u(301)), '2031-01-31 16:30+01'::timestamptz, 'a row that takes the time by itself has the chosen minute');
select is((select created_at from public.events where id = pg_temp.u(302)), now(), 'the row of a business in real time beside it, in the same transaction, has the time of the server');
select is((select created_at from public.events where id = pg_temp.u(303)), '2030-12-24 12:00+00'::timestamptz, 'a moment that is handed in stays');
select ok((select created_datetime between now() and clock_timestamp() from public.events where id = pg_temp.u(301)), 'the evidence beside it is real');

select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
set local role authenticated;
select lives_ok(format('select public.create_invoice(%L, %L, ''2030-12'', null, false, ''subscription'', false)', pg_temp.u(101), pg_temp.u(212)), 'an invoice is issued on the chosen day');
select lives_ok(format('select public.member_credit_balance(%L)', pg_temp.u(212)), 'a question without a moment is answered for the moment of the business');
select ok(public.feature_effective(pg_temp.u(101), 'invoicing') is not null, 'a person reads what is open in the country on that day');
reset role;
select is((select issued_at from public.invoices where workspace_id = pg_temp.u(101)), public.business_now(pg_temp.u(101)), 'the row of an invoice has the very moment its functions used, not one beside it');
select ok((select number like '%2031%' from public.invoices where workspace_id = pg_temp.u(101)), 'and its number is of the chosen year');
-- an order that goes out by e-mail: the day it was sent is one of the business, the end of the attempt is a real moment
insert into public.suppliers (id, workspace_id, supplier_number, name) select pg_temp.u(400 + w), pg_temp.u(100 + w), 'S-1', 'Synthetic supplier' from generate_series(1, 2) w;
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, currency, note, recipient_email, created_by_member_id)
select pg_temp.u(410 + w), pg_temp.u(100 + w), 2031, 1, pg_temp.u(400 + w), 'EUR', '', 'supplier@example.test', pg_temp.u(201 + 10 * w) from generate_series(1, 2) w;
insert into public.purchase_order_sends (id, workspace_id, order_id, recipient, actor_member_id)
select pg_temp.u(420 + w), pg_temp.u(100 + w), pg_temp.u(410 + w), 'supplier@example.test', pg_temp.u(201 + 10 * w) from generate_series(1, 2) w;
select lives_ok(format('select public.finish_purchase_order_send(%L, ''accepted'', ''synthetic'', '''')', pg_temp.u(420 + w)), 'the mail server took the order' || case w when 1 then ' on the chosen day' else ' in real time' end) from generate_series(1, 2) w;
select is((select state || ' ' || date_trunc('minute', sent_at at time zone 'Europe/Paris') from public.purchase_orders where id = pg_temp.u(411)), 'sent 2031-01-31 16:30:00', 'the order is sent on the chosen day');
select ok((select state = 'sent' and sent_at = now() from public.purchase_orders where id = pg_temp.u(412)), 'and at the time of the server where the business has real time');
select ok((select finished_at = now() from public.purchase_order_sends where id = pg_temp.u(421)), 'the attempt ended at a real moment');
select * from finish();
rollback;
