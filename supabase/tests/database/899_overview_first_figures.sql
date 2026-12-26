-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- The figures the Overview puts first for a kind of business: what customers owe, the counter's sales of the day, the
-- open quotes, what the business owes, the appointments ahead and the goods to order again. Each is counted by hand
-- here, with one row just inside and one just outside its border, and a row of another business beside them; each
-- stands behind the right of its list and behind its function, alone and through the batch.
begin;
select plan(54);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000898' || lpad(n::text, 5, '0'))::uuid $$;
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'Europe/Paris')::date $$;
create function pg_temp.at_day(p_day int, p_time time) returns timestamptz language sql stable as $$
  select (pg_temp.today() + p_day + p_time) at time zone 'Europe/Paris' $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'first' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(n), 'Shop ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 3 end), 'dev',
       '{"workspaceOverview": true, "workspaceStatus": false, "moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "services": true, "purchases": true, "customerQuotes": true, "billingCustomers": true, "sessions": true,
         "sessionAppointments": true, "stockManagement": true, "stockReorder": true, "counterReceipts": true, "customRoles": true}'
  from unnest(array[101, 102]) n;
-- the owner, one who reads the analytics alone, and the owner of the other business
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '', 0, 'blocked', 'founder'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(299), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '', 0, 'blocked', 'founder');
insert into public.workspace_roles (id, workspace_id, key, permissions) values (pg_temp.u(251), pg_temp.u(101), 'analyst', array['viewAnalytics']);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), pg_temp.u(251), pg_temp.u(202));

-- The documents are written as they stand once finished: no trigger and no reference is asked here.
insert into public.stock_locations (id, workspace_id, kind, code) values (pg_temp.u(901), pg_temp.u(101), 'site', 'A'), (pg_temp.u(902), pg_temp.u(102), 'site', 'B');
set local session_replication_role = replica;
create function pg_temp.co(p_ws int) returns uuid language sql stable as $$ select w.company_id from public.workspaces w where w.id = pg_temp.u(p_ws) $$;
create function pg_temp.owner_of(p_ws int) returns uuid language sql immutable as $$ select pg_temp.u(case p_ws when 101 then 201 else 299 end) $$;
create function pg_temp.bill(p_id int, p_ws int, p_cents int, p_currency text default 'EUR', p_voided boolean default false) returns void language sql as $$
  insert into public.invoices (id, workspace_id, company_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, issued_at, voided_at)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.owner_of(p_ws), pg_temp.owner_of(p_ws), 'F' || p_id, 'F', '[]', p_cents, p_currency, 'M', 'W', 'O', 's', now(), case when p_voided then now() end) $$;
create function pg_temp.quote(p_id int, p_ws int, p_status text, p_valid int) returns void language sql as $$
  insert into public.customer_quotes (id, workspace_id, company_id, subject_member_id, reference, status)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.owner_of(p_ws), 'Q' || p_id, p_status);
  insert into public.customer_quote_revisions (id, quote_id, workspace_id, company_id, revision, status, issued_on, valid_until, lines, frozen, content_digest, sent_at, sent_by_member_id)
  values (pg_temp.u(p_id + 50), pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.co(p_ws), 1, 'sent', pg_temp.today() - 20, pg_temp.today() + p_valid, '[]', '{}', 'x', now(), pg_temp.owner_of(p_ws)) $$;
create function pg_temp.owes(p_id int, p_ws int, p_kind text, p_cents int, p_state text default 'open', p_currency text default 'EUR') returns void language sql as $$
  insert into public.purchase_documents (id, workspace_id, company_id, kind, currency, submitter_member_id, payer_kind)
  values (pg_temp.u(p_id + 50), pg_temp.u(p_ws), pg_temp.co(p_ws), 'bill', p_currency, pg_temp.owner_of(p_ws), 'workspace');
  insert into public.purchase_obligations (id, workspace_id, company_id, purchase_id, creditor_kind, creditor_supplier_id, creditor_member_id, amount_cents, currency, state)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.u(p_id + 50), p_kind, case p_kind when 'supplier' then pg_temp.u(402) end,
          case p_kind when 'member' then pg_temp.owner_of(p_ws) end, p_cents, p_currency, p_state) $$;
create function pg_temp.meets(p_id int, p_ws int, p_at timestamptz, p_origin text default 'appointment', p_state text default 'scheduled') returns void language sql as $$
  insert into public.sessions (id, workspace_id, company_id, service_id, practitioner_id, room_id, starts_at, ends_at, occupied, capacity, origin, state)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.u(301), gen_random_uuid(), gen_random_uuid(), p_at, p_at + interval '30 minutes', tstzrange(p_at, p_at + interval '30 minutes'), 1, p_origin, p_state) $$;
create function pg_temp.sold(p_id int, p_ws int, p_at timestamptz, p_minor int, p_kind text default 'sale', p_currency text default 'EUR') returns void language sql as $$
  insert into public.counter_receipts (id, workspace_id, company_id, state, kind, currency, corrects_receipt_id, number, frozen, total_minor, tax_minor, operation_id, finalized_at)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.co(p_ws), 'finalized', p_kind, p_currency, case p_kind when 'correction' then pg_temp.u(801) end, 'R' || p_id, '{}', p_minor, 0, pg_temp.u(899), p_at) $$;
create function pg_temp.goods(p_id int, p_ws int, p_held int, p_point int, p_active boolean default true) returns void language sql as $$
  insert into public.services (id, workspace_id, company_id, name, price_cents) values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.co(p_ws), 'Goods ' || p_id, 100);
  insert into public.stock_balances (workspace_id, company_id, item_id, location_id, quantity) values (pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.u(p_id), pg_temp.u(p_ws + 800), p_held);
  insert into public.stock_reorder_points (workspace_id, company_id, item_id, site_id, reorder_point, active) values (pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.u(p_id), pg_temp.u(p_ws + 800), p_point, p_active) $$;
do $$ begin
  perform pg_temp.bill(501, 101, 12000); perform pg_temp.bill(502, 101, 500);
  perform pg_temp.bill(503, 101, 700, 'EUR', true); perform pg_temp.bill(504, 102, 9900);
  perform pg_temp.quote(601, 101, 'sent', 0); perform pg_temp.quote(602, 101, 'sent', -1);
  perform pg_temp.quote(603, 101, 'accepted', 10); perform pg_temp.quote(604, 102, 'sent', 10);
  perform pg_temp.owes(701, 101, 'supplier', 8000); perform pg_temp.owes(702, 101, 'member', 1500);
  perform pg_temp.owes(703, 101, 'supplier', 4000, 'cancelled'); perform pg_temp.owes(704, 102, 'supplier', 3300);
  perform pg_temp.sold(801, 101, pg_temp.at_day(0, '00:00'), 1000); perform pg_temp.sold(802, 101, pg_temp.at_day(1, '00:00') - interval '1 second', 250);
  perform pg_temp.sold(803, 101, pg_temp.at_day(0, '00:00') - interval '1 second', 4000); perform pg_temp.sold(804, 101, pg_temp.at_day(1, '00:00'), 6000);
  perform pg_temp.sold(805, 101, pg_temp.at_day(0, '00:00'), 90, 'correction'); perform pg_temp.sold(806, 102, pg_temp.at_day(0, '00:00'), 7700);
  perform pg_temp.meets(1001, 101, pg_temp.at_day(0, '00:00')); perform pg_temp.meets(1002, 101, pg_temp.at_day(6, '23:59'));
  perform pg_temp.meets(1003, 101, pg_temp.at_day(-1, '23:59')); perform pg_temp.meets(1004, 101, pg_temp.at_day(7, '00:00'));
  perform pg_temp.meets(1005, 101, pg_temp.at_day(1, '10:00'), 'appointment', 'cancelled'); perform pg_temp.meets(1006, 101, pg_temp.at_day(1, '11:00'), 'single');
  perform pg_temp.meets(1007, 102, pg_temp.at_day(1, '10:00'));
  perform pg_temp.goods(1101, 101, 5, 5); perform pg_temp.goods(1102, 101, 6, 5); perform pg_temp.goods(1103, 101, 0, 5, false); perform pg_temp.goods(1104, 102, 0, 5);
end $$;
set local session_replication_role = origin;

create function pg_temp.as_user(n int, p_extra jsonb default '{}') returns void language sql as $$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || p_extra)::text, true) $$;
-- One figure as the person n, asked alone: its answer, or the code it was refused with.
create function pg_temp.fig(n int, p_fn text, p_ws int default 101) returns jsonb language plpgsql as $$
declare v jsonb; v_m text := to_char(pg_temp.today(), 'YYYY-MM');
begin
  perform pg_temp.as_user(n);
  execute format('select public.%I($1, $2, $2)', p_fn) into v using pg_temp.u(p_ws), v_m;
  return v;
exception when others then return jsonb_build_object('refused', sqlstate);
end $$;
-- The six through the batch in one question, as "metric value" each, or the code the batch was refused with.
create function pg_temp.batch(n int) returns text language plpgsql as $$
declare v_m text := to_char(pg_temp.today(), 'YYYY-MM'); v jsonb;
begin
  perform pg_temp.as_user(n);
  v := public.bi_query_batch_v1(pg_temp.u(101), (select jsonb_agg(jsonb_build_object('request_key', f.id, 'metric_id', f.id, 'function', f.fn,
    'metric_version', 1, 'from_month', v_m, 'to_month', v_m) order by f.id) from pg_temp.figures f));
  return (select string_agg((r ->> 'metric_id') || ' ' || coalesce(r #>> '{result,value}', r ->> 'code'), '; ' order by r ->> 'metric_id') from jsonb_array_elements(v -> 'results') r);
exception when others then return sqlstate;
end $$;
create temp table figures (id text, fn text, off text);
insert into figures values ('purchases.open_payables', 'kpi_open_payables', 'purchases'), ('sales.counter_today', 'kpi_counter_today', 'counterReceipts'),
  ('sales.open_quotes', 'kpi_open_quotes', 'customerQuotes'), ('sales.open_receivables', 'kpi_open_receivables', 'invoicing'),
  ('sessions.appointments_ahead', 'kpi_appointments_ahead', 'sessionAppointments'), ('stock.below_minimum', 'kpi_stock_below_minimum', 'stockReorder');

select is(pg_temp.fig(1, 'kpi_open_receivables') ->> 'value', '12500', 'what customers owe is every open invoice; a voided one is none');
select is((pg_temp.fig(1, 'kpi_open_receivables') ->> 'value')::bigint,
  (select (r ->> 'receivable_cents')::bigint from jsonb_array_elements(public.business_receivables_summary_v1(pg_temp.u(101)) -> 'rows') r), 'the page of the customers says the same amount');
select is(pg_temp.fig(1, 'kpi_counter_today') ->> 'value', '1250', 'the first and the last second of the day are of the day; the second before and the one after are not');
select is(pg_temp.fig(1, 'kpi_counter_today') ->> 'count', '2', 'a correction is no sale');
select is(pg_temp.fig(1, 'kpi_open_quotes') ->> 'value', '1', 'a quote is open on its last valid day and no longer the day after; an accepted one is not');
select is(pg_temp.fig(1, 'kpi_open_payables') ->> 'value', '9500', 'suppliers and the own people are owed; what is cancelled is not');
select is((pg_temp.fig(1, 'kpi_open_payables') ->> 'value')::bigint,
  (select sum((r #>> '{obligation,remaining_cents}')::bigint)::bigint from jsonb_array_elements(public.business_payables_page_v1(pg_temp.u(101), 'EUR') -> 'rows') r), 'the page of the purchases says the same amount');
select is(pg_temp.fig(1, 'kpi_appointments_ahead') ->> 'value', '2', 'the appointments from midnight today to the end of the seventh day; a cancelled one and a class are none');
select is(pg_temp.fig(1, 'kpi_appointments_ahead') ->> 'days', '7', 'the answer says how many days it counts');
select is(pg_temp.fig(1, 'kpi_stock_below_minimum') ->> 'value', '1', 'at the level is to be ordered, one above is not, and a point that is off is none');
select is((pg_temp.fig(1, 'kpi_stock_below_minimum') ->> 'value')::int, jsonb_array_length(public.stock_low_v1(pg_temp.u(101)) -> 'rows'), 'the page of what is low has as many rows');
select is(pg_temp.batch(1), 'purchases.open_payables 9500; sales.counter_today 1250; sales.open_quotes 1; sales.open_receivables 12500; sessions.appointments_ahead 2; stock.below_minimum 1',
  'the batch gives the same six numbers');
select is(pg_temp.batch(2), '42501', 'who reads the analytics alone is refused the batch');
select is(pg_temp.fig(2, fn) ->> 'refused', '42501', fn || ': the analytics alone do not open it') from figures order by id;
select is(pg_temp.fig(3, fn) ->> 'refused', '42501', fn || ': another business does not open it') from figures order by id;
-- One figure as the assistant of the person 1, who may read it: the code it was refused with.
create function pg_temp.assistant(p_fn text) returns text language plpgsql as $$
declare v jsonb; v_m text := to_char(pg_temp.today(), 'YYYY-MM');
begin
  perform pg_temp.as_user(1, '{"client_id": "assistant"}');
  execute format('select public.%I($1, $2, $2)', p_fn) into v using pg_temp.u(101), v_m;
  return 'answered';
exception when others then return sqlstate;
end $$;
select is(pg_temp.assistant(fn), '42501', id || ': an assistant is refused') from figures order by id;
select is(pg_temp.assistant(fn), '42501', fn || ': as it is refused the figures beside them') from unnest(array['kpi_overdue_receivables', 'kpi_class_places']) fn;
create function pg_temp.assistant_batch() returns text language plpgsql as $$
declare v_m text := to_char(pg_temp.today(), 'YYYY-MM');
begin
  perform pg_temp.as_user(1, '{"client_id": "assistant"}');
  perform public.bi_query_batch_v1(pg_temp.u(101), jsonb_build_array(jsonb_build_object('request_key', 'a', 'metric_id', 'sales.open_quotes',
    'function', 'kpi_open_quotes', 'metric_version', 1, 'from_month', v_m, 'to_month', v_m)));
  return 'answered';
exception when others then return sqlstate;
end $$;
select is(pg_temp.assistant_batch(), '42501', 'the batch refuses an assistant too');
-- The receipts of today as the page of the receipts reads them: the table itself, under the rights of the person.
create function pg_temp.receipts_page() returns text language plpgsql as $$
declare v text; v_ws uuid := pg_temp.u(101); v_from timestamptz := pg_temp.at_day(0, '00:00'); v_to timestamptz := pg_temp.at_day(1, '00:00');
begin
  perform pg_temp.as_user(1);
  set local role authenticated;
  select sum(r.total_minor)::text into v from public.counter_receipts r
   where r.workspace_id = v_ws and r.state = 'finalized' and r.kind = 'sale' and r.finalized_at >= v_from and r.finalized_at < v_to;
  reset role;
  return v;
end $$;
select is(pg_temp.fig(1, 'kpi_counter_today') ->> 'value', pg_temp.receipts_page(), 'the page of the receipts adds up to the same sales');
select is((pg_temp.fig(1, 'kpi_open_quotes') ->> 'value')::bigint,
  (select count(*) from jsonb_array_elements(public.customer_quotes_v1(pg_temp.u(101))) q where q ->> 'status' = 'sent' and not (q ->> 'expired')::boolean),
  'the page of the quotes shows as many that are sent and not expired');
select is(public.kpi_registry() #> array[id, 'permissions'], case id when 'sessions.appointments_ahead' then '["viewAnalytics", "viewRoster"]'
  when 'stock.below_minimum' then '["viewAnalytics", "viewStock"]' else '["viewAnalytics", "viewFinances"]' end::jsonb, id || ': the right that opens its list') from figures order by id;
select isnt(pg_temp.fig(1, 'kpi_finance_summary') -> 'refused', '"42501"'::jsonb, 'the month''s invoices are answered with the status page off while the business invoices');
set local session_replication_role = replica;
do $$ begin perform pg_temp.bill(505, 101, 300, 'CHF'); end $$;
set local session_replication_role = origin;
set local session_replication_role = replica;
insert into public.invoice_matches (workspace_id, company_id, invoice_id, event_id, status, resolution, paid_cents, matched_at)
values (pg_temp.u(101), pg_temp.co(101), pg_temp.u(501), pg_temp.u(599), 'pending', 'refunded', 2000, now());
set local session_replication_role = origin;
select is((select string_agg((a ->> 'currency') || ' ' || (a ->> 'amount_minor'), ', ') from jsonb_array_elements(pg_temp.fig(1, 'kpi_open_receivables') -> 'amounts') a),
  (select string_agg((r ->> 'currency') || ' ' || (r ->> 'receivable_cents'), ', ' order by r ->> 'currency') from jsonb_array_elements(public.business_receivables_summary_v1(pg_temp.u(101)) -> 'rows') r),
  'a payment that waits for its confirmation is open here as on the page of the customers');
select is(pg_temp.fig(1, 'kpi_open_receivables') -> 'value', 'null'::jsonb, 'two currencies are no sum');
select is((select string_agg((a ->> 'currency') || ' ' || (a ->> 'amount_minor'), ', ') from jsonb_array_elements(pg_temp.fig(1, 'kpi_open_receivables') -> 'amounts') a),
  'CHF 300, EUR 12500', 'each currency has its own amount');
update public.workspaces set feature_flags = feature_flags || (select jsonb_object_agg(off, false) from figures) where id = pg_temp.u(101);
select is(pg_temp.fig(1, fn) ->> 'refused', 'DKN01', fn || ': its function is off') from figures order by id;
select is(pg_temp.fig(1, 'kpi_finance_summary') ->> 'refused', '42501', 'without invoices and without the status page there is no month of invoices');
select ok(not has_function_privilege('anon', 'public.kpi_open_receivables(uuid, text, text)', 'execute')
  and not has_function_privilege('authenticated', 'public.overview_money_figure(text, text, text, jsonb, jsonb)', 'execute')
  and not has_function_privilege('authenticated', 'public.require_overview_functions(uuid, text[])', 'execute'), 'nobody calls the parts that ask no right');

select * from finish();
rollback;
