-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1550: 31 January at half past four in one test business. Two people work there on that day: a place is booked, an order delivered and
-- invoiced, money taken, a job is due, the books are exported and read again. A linked business and one beside it keep real time. Then
-- the date is given back, and what was written keeps its day. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15470000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what a person gets from a call, or the code of its refusal; 0 is the server itself
create function pg_temp.as_(p_user int, p_sql text, p_more jsonb default '{}') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when p_user > 0 then (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2') || p_more)::text else '' end, true);
  if p_user > 0 then execute 'set local role authenticated'; end if;
  begin execute p_sql into v;
  exception when others then get stacked diagnostics d = pg_exception_detail; v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' end), ''); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'january-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, billing_rules, role_permissions, booking_rules, feature_flags)
select pg_temp.u(100 + n), 'January ' || n, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n), '1 Synthetic Street', 'Capital', '1000', 'vat_registered', 'FR12345678' || n, 'REG-FR', now(),
  '{"subscription_advance_days": 0, "usage_auto": false}', '{"member": ["makeReservations"], "admin": ["makeReservations"]}',
  '{"granularity": "minutes_30", "open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}',
  '{"systemDate": true, "reservations": true, "onlinePayments": true, "dunning": true, "paymentReminders": true, "accountingConnectors": true, "vatManagement": true, "vatDeclarations": true, "mtdSubmission": true, "accountingBook": true, "accountingPeriods": true, "invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "expenses": true, "scheduledExpenses": true, "services": true, "stockManagement": true, "stockTakeOut": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "goodsDelivery": true, "purchases": true, "purchaseOrders": true,
    "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true, "stockReceiving": true, "workspaceOverview": true, "workspaceStatus": true, "capacityKpi": true, "multiSite": true, "purchaseAnalytics": true}'
  from generate_series(1, 3) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(100 + n) from generate_series(1, 3) n);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(100 + n), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 3) n on conflict do nothing;
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 2), country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER'
 where id in (select pg_temp.u(n) from generate_series(1, 5) n);
-- 1 to 3 own a business each; in the first one 2 is a customer as well and 4 a second person at work; 5 is the platform owner
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, overage_policy, joined_at, customer_capacity)
select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), w = n, n in (w, 4), 'active', case when n = 4 then 100 else 0 end, case when n = 4 then 'payg' else 'blocked' end, '2020-01-01', case when n = 2 and w = 1 then 'business' end
  from (values (1, 1), (1, 2), (1, 4), (2, 2), (3, 3)) v(w, n);
insert into public.platform_admins (user_id) values (pg_temp.u(5));
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) select pg_temp.u(500 + w), pg_temp.u(100 + w), 'Synthetic site', 'REG-FR', 'FR', true from generate_series(1, 3) w;
insert into public.levels (id, workspace_id, name, sort_order) select pg_temp.u(700 + w), pg_temp.u(100 + w), 'Ground', 0 from generate_series(1, 3) w;
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) select pg_temp.u(710 + w), pg_temp.u(100 + w), pg_temp.u(700 + w), 'Room', 0, 0, 100, 100 from generate_series(1, 3) w;
insert into public.desks (id, workspace_id, office_id, x, y, w, h) select pg_temp.u(720 + w), pg_temp.u(100 + w), pg_temp.u(710 + w), 0, 0, 50, 50 from generate_series(1, 3) w;
insert into public.seats (id, workspace_id, desk_id, x, y) select pg_temp.u(730 + w), pg_temp.u(100 + w), pg_temp.u(720 + w), 0, 0 from generate_series(1, 3) w;
insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at)
values (pg_temp.u(101), pg_temp.u(212), pg_temp.u(102), 'confirmed', gen_random_uuid(), pg_temp.u(211), now());
insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier) values (pg_temp.u(402), pg_temp.u(102), '1', 'January 1', 'FR123456781', 'FR123456781');
insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at)
values (pg_temp.u(102), 'supplier', pg_temp.u(402), pg_temp.u(101), 'confirmed', gen_random_uuid(), pg_temp.u(222), now());
insert into public.services (workspace_id, name, price_cents, stock) values (pg_temp.u(101), 'Synthetic goods', 500, 10);
insert into public.expense_schedules (workspace_id, member_id, title, description, amount_cents, unit, every, starts_on, anchor_on, next_due, status)
select pg_temp.u(100 + w), pg_temp.u(200 + 11 * w), 'Synthetic rent', '', 5000, 'month', 1, '2026-01-31', '2026-01-31', '2026-01-31', 'active' from generate_series(1, 3) w;
create function pg_temp.rev() returns bigint language sql as $f$ select coalesce((select revision from public.workspace_clocks where workspace_id = pg_temp.u(101)), 0) $f$;
create function pg_temp.day_(p_at timestamptz) returns text language sql stable as $f$ select to_char(p_at at time zone 'Europe/Paris', 'YYYY-MM-DD HH24:MI') $f$;

-- ── the day is chosen, and its job runs ──
select is(pg_temp.as_(1, format('select ''ok'' from public.set_workspace_clock_v1(%L, ''2026-01-30T16:30'', 0) x', pg_temp.u(101))), 'ok', 'the owner chooses the day before');
select is(pg_temp.as_(1, format('select ''ok'' from public.set_workspace_clock_v1(%L, ''2026-01-31T16:30'', %s) x', pg_temp.u(101), pg_temp.rev())), 'ok', 'and goes on to the last of January');
select is(pg_temp.as_(1, format('select x ->> ''days_left'' from public.workspace_day_run_v1(%L) x', pg_temp.u(101))), '0', 'its jobs run');
select is(pg_temp.day_(public.business_now(pg_temp.u(101))), '2026-01-31 16:30', 'it is half past four');
select is((select string_agg(right(e.workspace_id::text, 1) || ' ' || e.due_on, ', ') from public.expense_occurrences e where e.workspace_id in (select pg_temp.u(100 + w) from generate_series(1, 3) w)), '1 2026-01-31', 'the rent that is due is written once, in this business only');

-- ── two people at work ──
create temp table did (what text, said text);
grant all on did to authenticated;
create function pg_temp.does(p_user int, p_what text, p_sql text) returns void language sql as $f$ insert into did values (p_what, pg_temp.as_(p_user, p_sql)) $f$;
select pg_temp.does(4, 'a place is booked', format('select public.create_reservation(%L, %L, null, ''2026-01-31 17:00+01'', ''2026-01-31 18:00+01'')::text', pg_temp.u(101), pg_temp.u(731)));
select pg_temp.does(1, 'an order is taken', format('select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '''', ''Synthetic'', %L::jsonb)::text', pg_temp.u(101), pg_temp.u(212),
  jsonb_build_array(jsonb_build_object('description', 'Synthetic goods', 'quantity', '2', 'unit_price', '10', 'basis', 'net', 'supply', 'goods', 'base_quantity', '1',
    'item_id', (select id from public.services where workspace_id = pg_temp.u(101) and name = 'Synthetic goods'), 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'::jsonb))));
select pg_temp.does(1, 'and confirmed', format('select public.confirm_customer_order_v1(%L, %L, 1, %s)::text', pg_temp.u(101), o.id, r.draft_version)) from public.customer_orders o join public.customer_order_revisions r on r.order_id = o.id where o.workspace_id = pg_temp.u(101);
select pg_temp.does(1, 'and delivered', format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, gen_random_uuid())::text', pg_temp.u(101), r.order_id,
  (select jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id', 'quantity', '2')) from jsonb_array_elements(r.lines) l))) from public.customer_order_revisions r where r.workspace_id = pg_temp.u(101);
select pg_temp.does(1, 'its invoice is prepared', format('select public.prepare_order_invoice_v1(%L, %L, ''2026-01-31'', ''2026-02-28'')::text', pg_temp.u(101), id)) from public.customer_orders where workspace_id = pg_temp.u(101);
select pg_temp.does(1, 'and issued', format('select public.invoice_customer_order_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), id)) from public.customer_orders where workspace_id = pg_temp.u(101);
select pg_temp.does(4, 'money comes in', format('select public.record_payment(%L, %L, 1000, '''', ''cash'', ''2026-01-31'')', pg_temp.u(101), pg_temp.u(212)));
select is((select coalesce(string_agg(what || ': ' || said, ', '), '') from did where said like 'ERR%'), '', 'nothing of it was refused');

-- ── the day in every document, and the real moment beside it ──
create function pg_temp.days() returns text language sql stable as $f$
  select concat_ws(' | ',
    (select 'booked for ' || string_agg(pg_temp.day_(starts_at), ',') from public.reservations where workspace_id = pg_temp.u(101)),
    (select 'ordered ' || string_agg(pg_temp.day_(happened_at), ',') from public.customer_orders where workspace_id = pg_temp.u(101)),
    (select 'delivered ' || string_agg(pg_temp.day_(delivered_at), ',') from public.goods_deliveries where workspace_id = pg_temp.u(101)),
    (select 'invoiced ' || string_agg(pg_temp.day_(issued_at), ',') from public.invoices where workspace_id = pg_temp.u(101)),
    (select 'paid ' || string_agg(payload ->> 'paid_on', ',') from public.events where workspace_id = pg_temp.u(101) and type = 'payment')) $f$;
select is(pg_temp.days(), 'booked for 2026-01-31 17:00 | ordered 2026-01-31 16:30 | delivered 2026-01-31 16:30 | invoiced 2026-01-31 16:30 | paid 2026-01-31', 'every document stands on the chosen day');
select ok((select bool_and(at between now() and clock_timestamp()) from (
  select created_datetime from public.reservations where workspace_id = pg_temp.u(101) union all select created_datetime from public.customer_orders where workspace_id = pg_temp.u(101)
  union all select created_datetime from public.invoices where workspace_id = pg_temp.u(101) union all select created_datetime from public.events where workspace_id = pg_temp.u(101) and type = 'payment') t(at)), 'and each keeps the real moment, which its page shows');
select is(pg_temp.as_(1, format('select (count(created_datetime) > 0)::text from public.%I where workspace_id = %L', t, pg_temp.u(101))), 'true', 'who works there reads the real moment of ' || t) from unnest(array['reservations', 'customer_orders', 'invoices', 'events']) t;

-- ── the books are exported and read again ──
create function pg_temp.exports(w int) returns timestamptz language plpgsql as $f$
declare v timestamptz;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(w), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  v := (public.record_book_export_v1(pg_temp.u(100 + w), 'csv', '2026-01-01', '2026-01-31', repeat('a', 64), 1, 1, 1) ->> 'exported_at')::timestamptz;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
select is(pg_temp.day_(pg_temp.exports(1)), '2026-01-31 16:30', 'the export carries the chosen moment');
select is(pg_temp.day_((public.period_check_exports(pg_temp.u(101), null, '2026-01-01', '2026-01-31', 'Europe/Paris', '{}') ->> 'last_export_at')::timestamptz), '2026-01-31 16:30', 'and read again it says the same');

-- ── the linked business and the one beside it ──
select is(public.business_now(pg_temp.u(100 + w)), now(), 'real time in business ' || w) from generate_series(2, 3) w;
select is(pg_temp.as_(w, format('select ((x ->> ''now'')::timestamptz = now())::text || (x ->> ''revision'') from public.workspace_clock_v1(%L) x', pg_temp.u(100 + w))), 'true0', 'and so its own people read it, business ' || w) from generate_series(2, 3) w;
select ok(pg_temp.as_(w, format('select public.create_reservation(%L, %L, null, date_trunc(''hour'', now()) + interval ''3 days'', date_trunc(''hour'', now()) + interval ''3 days 1 hour'')::text', pg_temp.u(100 + w), pg_temp.u(730 + w))) not like 'ERR%', 'a place is booked there too, business ' || w) from generate_series(2, 3) w;
select is(pg_temp.exports(w), now(), 'an export there says the real moment, business ' || w) from generate_series(2, 3) w;
select is(pg_temp.as_(1, format('select x ->> ''state'' from public.deliver_linked_invoice_v1(%L, gen_random_uuid()) x', (select id from public.invoices where workspace_id = pg_temp.u(101)))), 'delivered', 'the linked business gets the invoice');
select is((select issue_date::text || ' ' || (created_datetime >= now()) from public.einvoice_inbox where workspace_id = pg_temp.u(102)), '2026-01-31 true', 'with the date its seller wrote, received in real time');

-- ── whose day is stuck, for the platform owner ──
select is(pg_temp.as_(5, 'select public.stuck_business_days_v1()::text'), '[]', 'no day is stuck');
create function pg_temp.breaks() returns trigger language plpgsql as $f$ begin raise exception 'synthetic' using errcode = 'DKX99'; end $f$;
create trigger zz_breaks before insert or update on public.billing_runs for each row execute function pg_temp.breaks();
select pg_temp.as_(1, format('select ''set'' from public.set_workspace_clock_v1(%L, ''2026-02-01T16:30'', %s) x', pg_temp.u(101), pg_temp.rev()));
select is(pg_temp.as_(1, format('select x -> ''stopped'' ->> ''day'' from public.workspace_day_run_v1(%L) x', pg_temp.u(101))), '2026-02-01', 'the next day stops');
select is(pg_temp.as_(5, 'select (x - ''workspace_id'' - ''reason'')::text from jsonb_array_elements(public.stuck_business_days_v1()) x'),
  '{"day": "2026-02-01", "job": "deskilo-billing-invoices", "code": "DKX99", "name": "January 1"}', 'the platform owner reads which business stands still, on which day, for which job, and nothing it holds');
select is(pg_temp.as_(1, 'select public.stuck_business_days_v1()::text'), 'ERR DKN01', 'its own owner does not read that list');
select is(pg_temp.as_(5, 'select public.stuck_business_days_v1()::text', '{"client_id": "synthetic"}'), 'ERR DKN01', 'nor does an assistant of the platform owner');
drop trigger zz_breaks on public.billing_runs;
select is(pg_temp.as_(5, format('select x ->> ''days_left'' from public.workspace_day_run_v1(%L) x', pg_temp.u(101))), '0', 'the platform owner lets the day run again');
select is(pg_temp.as_(5, 'select public.stuck_business_days_v1()::text'), '[]', 'and it leaves the list');

-- ── payment providers: a live access rests, the one for tests goes on ──
insert into public.payment_credentials (workspace_id, provider, config) select pg_temp.u(100 + w), 'mollie', '{"api_key": "synthetic"}' from generate_series(1, 2) w;
insert into public.payment_credentials (workspace_id, provider, config) values (pg_temp.u(101), 'paypal', '{"env": "sandbox"}'), (pg_temp.u(101), 'stripe', '{"secret_key": "synthetic"}');
select is(pg_temp.as_(0, format('select public.refuse_payment_provider_v1(%L, %L)::text', pg_temp.u(100 + w), p)), said, 'business ' || w || ' over ' || p)
  from (values (1, 'mollie', 'ERR DKT05 payment_provider'), (1, 'stripe', 'ERR DKT05 payment_provider'), (1, 'wero', 'ERR DKT05 payment_provider'), (1, 'paypal', ''), (2, 'mollie', '')) v(w, p, said);
select is((select string_agg(right(c.workspace_id::text, 1), '') from (select (public.settlement_poll_claim_v1('mollie', 60, now() + interval '1 minute')).workspace_id from generate_series(1, 3)) c where c.workspace_id in (pg_temp.u(101), pg_temp.u(102))), '2', 'the run that asks for payouts leaves the business with the chosen date out');
insert into public.payment_intents (workspace_id, member_id, provider, order_id, reference, amount_cents, currency, status, period, created_at)
select pg_temp.u(101), pg_temp.u(212), p, 'synthetic-' || p, 'P-' || p, 100, 'EUR', 'created', '2026-01', now() - interval '2 hours' from unnest(array['stripe', 'paypal']) p;
select is((select string_agg(i.provider, ' ') from public.payment_reconciliation_due(pg_temp.u(101), false) d join public.payment_intents i on i.id = d.intent_id), 'paypal', 'and the run that asks for payments asks the test access only');
select ok(not has_function_privilege('authenticated', 'public.refuse_payment_provider_v1(uuid, text)', 'execute') and not has_function_privilege('anon', 'public.stuck_business_days_v1()', 'execute')
  and has_function_privilege('service_role', 'public.refuse_payment_provider_v1(uuid, text)', 'execute'), 'only the server asks for a provider, nobody without a sign-in for the list');

-- ── real time again: what was written keeps its day ──
create temp table before_reset as select pg_temp.days() as said, (select jsonb_agg(to_jsonb(c) order by c.revision) from public.workspace_clock_changes c where c.workspace_id = pg_temp.u(101)) as record;
select is(pg_temp.as_(1, format('select x ->> ''chosen_at'' from public.reset_workspace_clock_v1(%L, %s) x', pg_temp.u(101), pg_temp.rev())), 'null', 'the owner goes back to real time');
select is(public.business_now(pg_temp.u(101)), now(), 'which is there at once');
select is(pg_temp.days(), said, 'the booking, the order, the invoice and the payment keep their day') from before_reset;
select is((select jsonb_agg(to_jsonb(c) order by c.revision) from public.workspace_clock_changes c where c.workspace_id = pg_temp.u(101) and c.revision < pg_temp.rev()), record, 'and the record of changes its lines') from before_reset;
select is((select string_agg(coalesce(x ->> 'changed_by_name', '-'), ', ' order by (x ->> 'revision')::int) from (select pg_temp.as_(1, format('select public.workspace_clock_days_v1(%L)', pg_temp.u(101)))::jsonb j) t, jsonb_array_elements(j -> 'changes') x),
  'Synthetic PERSON 01, Synthetic PERSON 01, Synthetic PERSON 01, Synthetic PERSON 01', 'which names who changed it');
update public.workspace_clock_changes set changed_by = null where workspace_id = pg_temp.u(101) and revision = 1;
select is((select x ->> 'changed_by_name' from (select pg_temp.as_(5, format('select public.workspace_clock_days_v1(%L)', pg_temp.u(101)))::jsonb j) t, jsonb_array_elements(j -> 'changes') x where (x ->> 'revision')::int = 1), null, 'and nobody for a person who was erased');
select * from finish();
rollback;
