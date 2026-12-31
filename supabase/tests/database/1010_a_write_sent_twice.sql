-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A write sent twice has one effect, for functions that take no request id: each is called twice with the same arguments,
-- as the app sends it, and the rows are counted before, after the first and after the second call. What refuses or absorbs
-- the repeat is named for each in test/lint/twice_has_one_effect.txt. The same with a request id: 688. Rolled back.
begin;
select plan(11);
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00005180' || lpad(n::text, 4, '0'))::uuid; $$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin execute p_sql into v;
  exception when others then get stacked diagnostics d = pg_exception_detail; v := 'ERR ' || sqlstate || ' ' || sqlerrm || ' ' || coalesce(d, ''); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return left(coalesce(v, 'null'), 130);
end $f$;
-- the same call twice as user n; counts before, after one, after two
create function pg_temp.twice(n int, p_call text, p_count text) returns text language plpgsql as $f$
declare a text; b text; c0 text; c1 text; c2 text;
begin
  execute p_count into c0; a := pg_temp.run_as(n, 'select (' || p_call || ')::text'); execute p_count into c1;
  b := pg_temp.run_as(n, 'select (' || p_call || ')::text'); execute p_count into c2;
  return format('%s > %s > %s | %s | %s', c0, c1, c2, a, b);
end $f$;
create function pg_temp.ev(p_type text) returns text language sql as $f$ select format('select count(*) from public.events where workspace_id = %L and type = %L', pg_temp.u(100), p_type) $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ev' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, feature_flags)
values (pg_temp.u(100), 'Sent twice', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Pilote', 'Pézenas', '34120', 'vat_registered', 'FR12345678901',
 '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "carnets": true, "placeBooking": true, "expenseRepartition": true, "expenses": true, "services": true, "quotes": true, "customerQuotes": true, "purchases": true, "suppliers": true, "paymentReminders": true, "deletionRequests": true, "managedProfiles": true, "scheduledExpenses": true, "expenseSchedules": true, "customerOrders": true, "paymentTermProfiles": true, "billingCustomers": true, "personalData": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, joined_at, overage_policy) values
 (pg_temp.u(201), pg_temp.u(100), pg_temp.u(1), true, true, '2026-01-01', 'package'), (pg_temp.u(203), pg_temp.u(100), pg_temp.u(3), true, true, '2026-01-01', 'package');
insert into public.members (id, workspace_id, user_id, subscription_pct, joined_at, customer_capacity) values
 (pg_temp.u(202), pg_temp.u(100), pg_temp.u(2), 50, '2026-01-01', 'consumer'), (pg_temp.u(204), pg_temp.u(100), pg_temp.u(4), 50, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(100), 'Standard', 20, true);
insert into public.services (id, workspace_id, name, price_cents, active) values (pg_temp.u(310), pg_temp.u(100), 'Locker', 500, true);
insert into public.packages (id, workspace_id, name, days, price_cents) values (pg_temp.u(301), pg_temp.u(100), 'Pack', 5, 5000);
insert into public.credit_products (id, workspace_id, name, half_days, price_cents) values (pg_temp.u(302), pg_temp.u(100), 'Carnet', 10, 9000);
insert into public.suppliers (id, workspace_id, name, supplier_number) values (pg_temp.u(320), pg_temp.u(100), 'Bakery', 'S1');
delete from public.validation_policies where workspace_id = pg_temp.u(100);
create function pg_temp.inv(p_n int, p_cents int, p_credits int default null) returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, period, kind, source, service_date, due_on, issued_at, credit_of_invoice_id)
  select pg_temp.u(p_n), w.id, pg_temp.u(202), pg_temp.u(201), 'N-' || p_n, 'Course', '[]'::jsonb, p_cents, 'EUR', 'Payer', 'Sent twice', 'Owner', 'sig', null, 'full', 'standalone',
   public.workspace_today(w.id) - 60, public.workspace_today(w.id) - 40, now() - interval '60 days', case when p_credits is not null then pg_temp.u(p_credits) end from public.workspaces w where w.id = pg_temp.u(100)
$f$;
do $d$ begin perform pg_temp.inv(401, 10000); perform pg_temp.inv(402, 20000); perform pg_temp.inv(404, 7000); perform pg_temp.inv(405, 30000); perform pg_temp.inv(407, 12000); end $d$;
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
 select pg_temp.u(500), w.id, pg_temp.u(202), 'credit', 'payment', 9000, 'Transfer', to_char(public.workspace_today(w.id), 'YYYY-MM'), public.workspace_today(w.id) from public.workspaces w where w.id = pg_temp.u(100);
do $d$ declare n int; v text; begin
 foreach n in array array[402, 405] loop
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
   select pg_temp.u(n + 100), w.id, pg_temp.u(202), 'credit', 'payment', (select total_cents from public.invoices where id = pg_temp.u(n)), 'Transfer', to_char(public.workspace_today(w.id), 'YYYY-MM'), public.workspace_today(w.id) from public.workspaces w where w.id = pg_temp.u(100);
  v := pg_temp.run_as(1, format('select public.match_invoice(%L, %L, ''exact'')::text', pg_temp.u(n), pg_temp.u(n + 100)));
  
 end loop; perform pg_temp.inv(403, -10000, 402); perform pg_temp.inv(406, -9000, 405); end $d$;
-- money: a payment matched, a credit note paid back whole, an invoice cancelled, a month invoiced
select is(split_part(pg_temp.twice(1, format('public.apply_payment_to_invoices(%L, %L, ''[{"invoice_id": "%s", "amount_cents": 3000}]'', ''part'')', pg_temp.u(100), pg_temp.u(500), pg_temp.u(404)), format('select coalesce(sum(amount_cents), 0) from public.invoice_match_payments where invoice_id = %L', pg_temp.u(404))), ' | ', 1), '0 > 3000 > 3000', 'a payment matched again to the same invoice is refused');
select is(split_part(pg_temp.twice(1, format('public.request_refund(%L)', pg_temp.u(403)), format('select coalesce(sum(amount_cents), 0) from public.credit_note_refunds where invoice_id = %L', pg_temp.u(403))), ' | ', 1), '0 > 10000 > 10000', 'a credit note paid back whole is paid back once');
select is(split_part(pg_temp.twice(1, format('public.void_invoice(%L)', pg_temp.u(401)), format('select count(*) from public.invoices where workspace_id = %L and voided_at is not null', pg_temp.u(100))), ' | ', 1), '0 > 1 > 1', 'an invoice is cancelled once');
select is(split_part(pg_temp.twice(1, format('public.create_invoice(%L, %L, ''2026-11'', null, false, ''full'', true)', pg_temp.u(100), pg_temp.u(204)), format('select count(*) from public.invoices where workspace_id = %L and period = ''2026-11''', pg_temp.u(100))), ' | ', 1), '0 > 1 > 1', 'a month is invoiced once for a member');
insert into public.expense_schedules (id, workspace_id, member_id, title, amount_cents, starts_on, unit, every, status, next_due)
values (pg_temp.u(600), pg_temp.u(100), pg_temp.u(202), 'Rent', 5000, '2026-12-01', 'month', 1, 'active', '2027-01-01');
insert into public.expense_occurrences (id, workspace_id, schedule_id, member_id, due_on, amount_cents, status)
values (pg_temp.u(601), pg_temp.u(100), pg_temp.u(600), pg_temp.u(202), '2026-12-01', 5000, 'awaiting_member');
select is(split_part(pg_temp.twice(2, format('public.confirm_expense_occurrence(%L, 5000)', pg_temp.u(601)), format('select count(*) from public.ledger_entries where workspace_id = %L and category = ''expense''', pg_temp.u(100))), ' | ', 1), '0 > 1 > 1', 'an expense that came due is confirmed once');
-- a link of a supplier to a person, and its end: the repeat changes nothing
select is(split_part(pg_temp.twice(1, format('public.supplier_party_link_v1(%L, %L)', pg_temp.u(320), pg_temp.u(202)), format('select count(*) from public.events where workspace_id = %L and type like ''supplier_party%%''', pg_temp.u(100))), ' | ', 1), '0 > 1 > 1', 'a supplier is linked once');
select is(split_part(pg_temp.twice(1, format('public.supplier_party_unlink_v1(%L, (select person_id from public.members where id = %L))', pg_temp.u(320), pg_temp.u(202)), format('select count(*) from public.events where workspace_id = %L and type like ''supplier_party%%''', pg_temp.u(100))), ' | ', 1), '1 > 2 > 2', 'and unlinked once');
-- without a rule that asks for a decision, a record of use is deleted at once: the repeat finds none
insert into public.usage_records (id, workspace_id, member_id, counted_minutes, reserved_minutes, period, reserved_from, reserved_to)
values (pg_temp.u(611), pg_temp.u(100), pg_temp.u(202), 60, 60, '2026-12', '2026-12-10 09:00+01', '2026-12-10 10:00+01');
select is(split_part(pg_temp.twice(1, format('public.request_usage_record_delete(%L)', pg_temp.u(611)), pg_temp.ev('usage_record_delete')), ' | ', 1), '0 > 1 > 1', 'a record of use is deleted once');
-- requests that wait for a decision: the second takes the place of the first
insert into public.validation_policies (workspace_id, event_type) select pg_temp.u(100), t from unnest(array['invoice_void','invoice_issue','subscription_change','quota','payment_terms_change','expense_schedule','role_change','usage_record_delete','reservation_delete']) t;
insert into public.levels (id, workspace_id, name) values (pg_temp.u(701), pg_temp.u(100), 'L');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values (pg_temp.u(702), pg_temp.u(100), pg_temp.u(701), 'O', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values (pg_temp.u(703), pg_temp.u(100), pg_temp.u(702), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values (pg_temp.u(704), pg_temp.u(100), pg_temp.u(703), 1, 1);
insert into public.reservations (id, workspace_id, member_id, seat_id, starts_at, ends_at, status)
values (pg_temp.u(705), pg_temp.u(100), pg_temp.u(202), pg_temp.u(704), '2026-12-10 09:00+01', '2026-12-10 12:00+01', 'completed');
select is(split_part(pg_temp.twice(1, format('public.request_payment_terms_change(%L, ''{"days": 45}'')', pg_temp.u(202)), pg_temp.ev('payment_terms_change') || ' and status = ''pending'''), ' | ', 1), '0 > 1 > 1', 'one change of payment terms waits');
insert into public.payment_term_profiles (id, workspace_id, code, label, due_days) values (pg_temp.u(710), pg_temp.u(100), 'net_45', 'Net 45', 45);
select is(split_part(pg_temp.twice(1, format('public.request_payment_term_profile_change(%L, %L)', pg_temp.u(202), pg_temp.u(710)), pg_temp.ev('payment_terms_change') || ' and status = ''pending'' and payload ->> ''part'' = ''profile'''), ' | ', 1), '0 > 1 > 1', 'one change of the payment profile waits');
select is(split_part(pg_temp.twice(2, format('public.request_reservation_deletion(%L)', pg_temp.u(705)), pg_temp.ev('reservation_delete') || ' and status = ''pending'''), ' | ', 1), '0 > 1 > 1', 'one request to delete a booking waits');
select * from finish();
rollback;
