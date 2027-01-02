-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1530: the same three months in two test businesses, from January to the night in March in which the clocks change. The second one
-- stands on a chosen date. The first one has a server that really is on those days: the clock of three_businesses.sql answers now().
-- In the end every table of the two is compared. What still differs stands in a list with the branch that clears it, and the list
-- only becomes shorter. The year lies far ahead so that the real date never comes between. Rolled back.
begin;
select no_plan();
-- The notices need an address to be handed over to; this one is nobody's, and the test is rolled back.
insert into public.push_config (id, functions_url, anon_key) values (true, 'https://functions.example.test', 'public-test-key')
  on conflict (id) do update set functions_url = excluded.functions_url, anon_key = excluded.anon_key;
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15240000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what a person gets from a call, or the code of its refusal; 0 is the server itself
create function pg_temp.as_(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when p_user > 0 then jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text else '' end, true);
  if p_user > 0 then execute 'set local role authenticated'; end if;
  begin execute p_sql into v;
  exception when others then get stacked diagnostics d = pg_exception_detail; v := 'ERR ' || sqlstate || ' ' || left(sqlerrm, 90) || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' end), ''); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'same-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, billing_rules, feature_flags)
select pg_temp.u(100 + n), 'Same ' || n, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000', 'vat_registered', 'FR123456789', 'REG-FR', now(),
  '{"subscription_advance_days": 0, "usage_auto": false}',
  '{"systemDate": true, "dunning": true, "paymentReminders": true, "accountingConnectors": true, "vatManagement": true, "vatDeclarations": true, "mtdSubmission": true, "accountingBook": true, "accountingPeriods": true, "invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "expenses": true, "scheduledExpenses": true, "services": true, "stockManagement": true, "stockTakeOut": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "goodsDelivery": true, "purchases": true, "purchaseOrders": true,
    "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true, "stockReceiving": true, "workspaceOverview": true, "workspaceStatus": true, "capacityKpi": true, "multiSite": true, "purchaseAnalytics": true}'
  from generate_series(1, 4) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(100 + n) from generate_series(1, 4) n);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(100 + n), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 4) n on conflict do nothing;
delete from public.fee_bands where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) select pg_temp.u(100 + w), 0, 100, 4000, 1000 from generate_series(1, 2) w;
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 2), country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER'
 where id in (select pg_temp.u(n) from generate_series(1, 4) n);
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) select pg_temp.u(500 + w), pg_temp.u(100 + w), 'Synthetic site', 'REG-FR', 'FR', true from generate_series(1, 2) w;
-- 1 the owner, 2 a customer, 3 a co-owner, 4 an administrator; the same people in both
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, subscription_pct, overage_policy, joined_at, customer_capacity)
select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), n = 1, n in (1, 4), case when n = 3 then 'active' else 'none' end, 'active', case when n = 2 then 100 else 0 end, 'blocked', '2020-01-01',
       case when n = 2 then 'business' end
  from generate_series(1, 2) w, generate_series(1, 4) n;
update public.workspaces set name = 'Same', dunning_rules = coalesce(dunning_rules, '{}') || '{"automatic": true, "levels": 3, "between_days": 14}' where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days) select pg_temp.u(100 + w), '2031-01-05', '2031-01-05', 0 from generate_series(1, 2) w
  on conflict (workspace_id) do update set looked_through = excluded.looked_through, started_on = excluded.started_on;
insert into public.expense_schedules (workspace_id, member_id, title, description, amount_cents, unit, every, starts_on, anchor_on, next_due, status)
select pg_temp.u(100 + w), pg_temp.u(201 + 10 * w), 'Synthetic rent', '', 5000, 'month', 1, '2031-02-01', '2031-02-01', '2031-02-01', 'active' from generate_series(1, 2) w;
insert into public.member_term_changes (workspace_id, member_id, kind, from_status, to_status, due_on, state, source)
select pg_temp.u(100 + w), pg_temp.u(202 + 10 * w), 'status', 'active', 'paused', '2031-02-20', 'scheduled', 'scheduled' from generate_series(1, 2) w;

-- ── the server on those days ──
create schema clock;
create table clock.at (t timestamptz not null);
insert into clock.at values ('2031-01-05 10:00+01');
-- the moment it is in the test
create function clock.now() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.clock_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.statement_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.transaction_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
grant usage on schema clock to public;
grant execute on all functions in schema clock to public;
create function clock.move(p_to timestamptz) returns void language plpgsql as $f$
begin
  if p_to < (select t from clock.at) then raise exception 'the clock goes forward only: % is before %', p_to, (select t from clock.at); end if;
  update clock.at set t = p_to;
end $f$;

-- whether a text calls for the time by a name that a search_path can lead to the clock
create function clock.calls(p_text text) returns boolean language sql immutable as $f$
  select coalesce(regexp_replace(p_text, 'clock\.\w+\(\)', '', 'g') ~* '\m(now|clock_timestamp|statement_timestamp|transaction_timestamp|timeofday)\s*\(\s*\)', false)
$f$;
-- whether a text asks for the time by a word of the language, or by a literal, that nothing can lead elsewhere
create function clock.words(p_text text) returns boolean language sql immutable as $f$
  -- utc-date: the word that is looked for, put to the clock
  select coalesce(p_text ~* '\m(current_date|current_timestamp|current_time|localtimestamp|localtime)\M|''(now|today|tomorrow|yesterday)''\s*::|pg_catalog\s*\.\s*(now|\w+_timestamp)\s*\(', false)
$f$;
-- a text with every question for the time put to the clock
create function clock.told(p_text text) returns text language sql immutable as $f$
  select regexp_replace(regexp_replace(p_text, '\m(now|clock_timestamp|statement_timestamp|transaction_timestamp)\(\)', 'clock.\1()', 'gi'),
    '\mcurrent_date\M', '(clock.now())::date', 'gi')
$f$;

-- the functions of the app: all of them stand in public; a second schema would show in the first assertion below
create view clock.functions as
  select p.oid, p.oid::regprocedure::text as sig, p.prosrc, pg_get_expr(p.proargdefaults, 0) as arguments, pg_get_function_sqlbody(p.oid) as parsed,
    (select substr(c, length('search_path=') + 1) from unnest(p.proconfig) c where c like 'search_path=%') as path
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind in ('f', 'p')
    and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e');

-- what asks for the time and does not get it from the clock: functions and the defaults of columns, one line of text
create function clock.missed() returns text language sql as $f$
  select coalesce(string_agg(x, '; ' order by x collate "C"), '') from (
    select 'function ' || sig from clock.functions
     where clock.words(prosrc) or clock.calls(arguments) or clock.words(arguments) or clock.calls(parsed) or clock.words(parsed)
        or (clock.calls(prosrc) and path is distinct from 'clock' and coalesce(path, '') not like 'clock,%')
    union all
    select 'default ' || d.adrelid::regclass || '.' || a.attname from pg_attrdef d join pg_class c on c.oid = d.adrelid
      join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
     where c.relnamespace = 'public'::regnamespace and (clock.calls(pg_get_expr(d.adbin, d.adrelid)) or clock.words(pg_get_expr(d.adbin, d.adrelid)))) m(x)
$f$;
create function pg_temp.the_server_gets_the_clock() returns void language plpgsql as $f$
declare f record; d record; v_new text;
begin
  for f in select * from clock.functions where clock.words(prosrc) or clock.calls(arguments) or clock.words(arguments) loop
    v_new := regexp_replace(replace(pg_get_functiondef(f.oid), 'DEFAULT now()', 'DEFAULT clock.now()'), '\mcurrent_date\M', '(clock.now())::date', 'gi');
        execute v_new;
  end loop;
  for f in select * from clock.functions where clock.calls(prosrc) loop
    execute format('alter function %s set search_path to clock, pg_catalog%s', f.sig,
      case when f.path is null then ', public' when f.path in ('', '""') then '' else ', ' || f.path end);
  end loop;
  for d in select x.adrelid::regclass as tab, string_agg(format('alter column %I set default %s', a.attname, clock.told(pg_get_expr(x.adbin, x.adrelid))), ', ') as todo
      from pg_attrdef x join pg_class c on c.oid = x.adrelid join pg_attribute a on a.attrelid = x.adrelid and a.attnum = x.adnum
      where c.relnamespace = 'public'::regnamespace and a.attgenerated = ''
        and (clock.calls(pg_get_expr(x.adbin, x.adrelid)) or clock.words(pg_get_expr(x.adbin, x.adrelid))) group by 1 loop
    execute format('alter table %s %s', d.tab, d.todo);
  end loop;
end $f$;

-- ── the same steps for both: 1 on the days of the server, 2 on a chosen date ──
-- takes a business to a later moment, with the jobs of each night on the way
create function pg_temp.to_(w int, p_local timestamp) returns void language plpgsql as $f$
declare v jsonb; d date; j record; v_zone text := 'Europe/Paris';
begin
  if w = 1 then
    for d in select x::date from generate_series((clock.now() at time zone v_zone)::date + 1, p_local::date, '1 day') x loop
      for j in select * from public.workspace_day_jobs() o order by o.place loop
        perform clock.move((d + j.at_utc) at time zone 'UTC');
        perform public.workspace_day_job(pg_temp.u(101), j.job);
      end loop;
    end loop;
    perform clock.move(p_local at time zone v_zone);
    return;
  end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  if not public.workspace_was_dated(pg_temp.u(102)) then
    -- where the business begins: written at the table, which asks the same, because the years until then are not part of the test
    insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(102), p_local at time zone v_zone, p_local at time zone v_zone, pg_temp.u(1));
    perform set_config('deskilo.clock', '', true);
  else
    v := public.set_workspace_clock_v1(pg_temp.u(102), p_local, (select revision from public.workspace_clocks where workspace_id = pg_temp.u(102)));
    while (v ->> 'days_left')::int > 0 loop
      v := public.workspace_day_run_v1(pg_temp.u(102));
      if v ->> 'stopped' is not null then raise exception 'the days stopped: %', v; end if;
    end loop;
  end if;
  perform set_config('request.jwt.claims', '', true);
end $f$;
create temp table answers (w int, step int generated always as identity, what text, answer text);
create function pg_temp.does(w int, p_user int, p_what text, p_sql text) returns void language sql as $f$
  insert into answers (w, what, answer) select w, p_what, case when v like 'ERR%' then v else 'done' end from pg_temp.as_(p_user, p_sql) v $f$;
insert into public.setting_values (scope, workspace_id, key, value, valid_from) select 'workspace', pg_temp.u(100 + w), 'counter.fiscal_obligation', '"none"', '2030-12-01' from generate_series(1, 2) w;
insert into public.suppliers (id, workspace_id, supplier_number, name, status) select pg_temp.u(400 + w), pg_temp.u(100 + w), 'S-1', 'Synthetic supplier', 'active' from generate_series(1, 2) w;

-- A day at the till: a sale, money taken out, the sale taken back, its money given back, a copy, the drawer and the day closed.
create function pg_temp.a_day_at_the_till(w int, p_day date) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(100 + w); v_till uuid; v_session uuid; v_sale uuid; v_back uuid;
begin
  perform pg_temp.does(w, 1, 'a till', format('select public.counter_till_save_v1(%L, gen_random_uuid(), null, ''Till'', null, true)::text', b));
  v_till := (select id from public.counter_tills where workspace_id = b);
  perform pg_temp.does(w, 1, 'the drawer is opened', format('select public.counter_session_open_v1(%L, gen_random_uuid(), %L, 5000, null)::text', b, v_till));
  v_session := (select id from public.counter_till_sessions where workspace_id = b);
  perform pg_temp.does(w, 1, 'a receipt is written', format('select public.counter_receipt_draft_v1(%L, gen_random_uuid(), null, null, %L::jsonb)::text', b, jsonb_build_object('source_ref', 'r-1', 'till_id', v_till,
    'lines', '[{"description": "Synthetic cut", "quantity": "1", "unit_price": "12.00", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]'::jsonb)));
  v_sale := (select id from public.counter_receipts where workspace_id = b);
  perform pg_temp.does(w, 1, 'and paid', format('select public.counter_receipt_finalize_v1(%L, gen_random_uuid(), %L, 1, ''[{"kind": "cash", "amount_minor": 1200}]'')::text', b, v_sale));
  perform pg_temp.does(w, 1, 'a copy of it', format('select public.counter_receipt_copy_v1(%L, gen_random_uuid(), %L)::text', b, v_sale));
  perform pg_temp.does(w, 1, 'money goes to the bank', format('select public.counter_cash_entry_v1(%L, gen_random_uuid(), %L, ''paid_out'', 500, %L, null)::text', b, v_session,
    (select r.code from public.counter_cash_reasons r where r.workspace_id = b and not r.archived and 'paid_out' = any (r.processes) order by r.code limit 1)));
  perform pg_temp.does(w, 1, 'the sale is taken back', format('select public.counter_receipt_correct_v1(%L, gen_random_uuid(), %L, %L::jsonb)::text', b, v_sale, jsonb_build_object('reason', 'Synthetic',
    'lines', (select jsonb_agg(jsonb_build_object('corrects_line_id', l.id, 'quantity', '1')) from public.counter_receipt_lines l where l.receipt_id = v_sale))));
  v_back := (select id from public.counter_receipts where workspace_id = b and corrects_receipt_id = v_sale);
  perform pg_temp.does(w, 1, 'its money is given back', format('select public.counter_refund_v1(%L, gen_random_uuid(), %L, %L::jsonb)::text', b, v_back,
    jsonb_build_array(jsonb_build_object('kind', 'cash', 'amount_minor', 1200, 'till_id', v_till))));
  perform pg_temp.does(w, 1, 'the drawer is counted', format('select public.counter_session_close_v1(%L, gen_random_uuid(), %L, 4500, null, null, 0)::text', b, v_session));
  perform pg_temp.does(w, 1, 'the day is closed', format('select public.counter_day_close_v1(%L, gen_random_uuid(), null, %L)::text', b, p_day));
end $f$;
-- What is ordered in February: by a customer, from a supplier, and the bill of the supplier.
create function pg_temp.orders_go_out(w int) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(100 + w); v uuid;
begin
  perform pg_temp.does(w, 1, 'a customer orders', format('select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '''', ''Synthetic'', %L::jsonb)::text', b, pg_temp.u(202 + 10 * w),
    jsonb_build_array(jsonb_build_object('description', 'Synthetic goods', 'quantity', '2', 'unit_price', '10', 'basis', 'net', 'supply', 'goods', 'base_quantity', '1',
      'item_id', (select s.id from public.services s where s.workspace_id = b and s.name = 'Synthetic goods'), 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'::jsonb))));
  v := (select id from public.customer_orders where workspace_id = b);
  perform pg_temp.does(w, 1, 'the order is confirmed', format('select public.confirm_customer_order_v1(%L, %L, 1, %s)::text', b, v, (select draft_version from public.customer_order_revisions where order_id = v)));
  perform pg_temp.does(w, 1, 'goods are ordered', format('select public.save_purchase_order_v1(%L, gen_random_uuid(), 0, %L::jsonb)::text', b, jsonb_build_object('supplier_id', pg_temp.u(400 + w),
    'lines', jsonb_build_array(jsonb_build_object('description', 'Synthetic goods', 'quantity', 5, 'unit_price_cents', 250,
      'service_id', (select s.id from public.services s where s.workspace_id = b and s.name = 'Synthetic goods'))))));
  perform pg_temp.does(w, 1, 'the order goes to the supplier', format('select public.mark_purchase_order_sent_v1(%L, %L, 1, gen_random_uuid())::text', b, (select id from public.purchase_orders where workspace_id = b)));
  perform pg_temp.does(w, 1, 'a bill comes', format('select public.save_purchase_draft_v1(%L, gen_random_uuid(), 0, %L::jsonb)::text', b, jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.u(400 + w),
    'original_reference', 'B-1', 'original_date', '2031-02-09', 'due_on', '2031-03-09', 'payer_kind', 'unpaid', 'lines',
    '[{"description": "Synthetic paper", "gross_cents": 1200, "net_cents": 1000, "tax_cents": 200, "tax_rate_percent": 20, "recoverable_tax_cents": 200, "nonrecoverable_tax_cents": 0}]'::jsonb)));
  v := (select id from public.purchase_documents where workspace_id = b and kind = 'bill');
  perform pg_temp.does(w, 1, 'it is handed in', format('select public.submit_purchase_v1(%L, %L, 1, gen_random_uuid())::text', b, v));
  perform pg_temp.does(w, 4, 'and approved', format('select public.decide_purchase_v1(%L, %L, %s, true, '''', gen_random_uuid())::text', b, v, (select revision from public.purchase_documents where id = v)));
end $f$;
-- What follows in March: goods leave and arrive, the customer gets the invoice, the supplier the money.
create function pg_temp.orders_come_in(w int) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(100 + w); v_order uuid := (select id from public.customer_orders where workspace_id = pg_temp.u(100 + w)); v_bill record;
begin
  perform pg_temp.does(w, 1, 'goods are delivered', format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, gen_random_uuid())::text', b, v_order,
    (select jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id', 'quantity', '2')) from public.customer_order_revisions r, jsonb_array_elements(r.lines) l where r.order_id = v_order)));
  perform pg_temp.does(w, 1, 'their invoice is prepared', format('select public.prepare_order_invoice_v1(%L, %L, ''2031-03-02'', ''2031-04-01'')::text', b, v_order));
  perform pg_temp.does(w, 1, 'and issued', format('select public.invoice_customer_order_v1(%L, %L, 1, gen_random_uuid())::text', b, v_order));
  perform pg_temp.does(w, 1, 'ordered goods arrive', format('select public.record_receipt_and_put_away_v1(%L, %L, 2, ''2031-03-01'', ''[{"line_no": 1, "quantity": 3}]'', '''', gen_random_uuid(), %L::jsonb)::text', b, (select id from public.purchase_orders where workspace_id = b),
    jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', '3', 'location_id', public.stock_place(b, 'warehouse')))));
  select o.id, o.revision into v_bill from public.purchase_obligations o join public.purchase_documents d on d.id = o.purchase_id where o.workspace_id = b and d.kind = 'bill';
  perform pg_temp.does(w, 1, 'the bill is paid', format('select public.record_supplier_payment_v1(%L, %L, 1200, %s, gen_random_uuid(), ''2031-03-01'', ''bank_transfer'', ''Synthetic'')::text', b, v_bill.id, coalesce(v_bill.revision, 0)));
end $f$;
-- What a person reads at the end: a page that shows or counts the real moment of a row differs here even where the rows are the same.
create temp table pages (w int, page text, answer jsonb);
create function pg_temp.reads(w int, p_page text, p_sql text) returns void language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin execute replace(p_sql, '$1', quote_literal(pg_temp.u(100 + w))) into v;
  exception when others then v := to_jsonb('ERR ' || sqlstate || ' ' || sqlerrm); end;
  perform set_config('request.jwt.claims', '', true);
  insert into pages values (w, p_page, v);
end $f$;
create function pg_temp.all_pages(w int) returns void language plpgsql as $f$
begin
  perform pg_temp.reads(w, 'books', 'select public.compute_postings($1, (select s.id from public.sites s where s.workspace_id = $1 and s.is_default), ''2031-01-01'', ''2031-03-30'')');
  perform pg_temp.reads(w, 'statement', format('select public.customer_statement_period_v1($1, %L, ''2031-01-01'', ''2031-03-30'')', pg_temp.u(202 + 10 * w)));
  perform pg_temp.reads(w, 'history of the order', 'select jsonb_agg(to_jsonb(e) order by e.at, e.rank) from public.customer_orders o, public.customer_order_events(o) e where o.workspace_id = $1');
  perform pg_temp.reads(w, 'order', 'select jsonb_agg(public.customer_order_json(o)) from public.customer_orders o where o.workspace_id = $1');
  perform pg_temp.reads(w, 'order to the supplier', 'select jsonb_agg(public.purchase_order_json(o.id)) from public.purchase_orders o where o.workspace_id = $1');
  perform pg_temp.reads(w, 'what is owed', 'select jsonb_agg(public.purchase_obligation_json(o) order by o.id) from public.purchase_obligations o join public.purchase_documents d on d.id = o.purchase_id where o.workspace_id = $1 and d.kind = ''bill''');
  perform pg_temp.reads(w, 'what was settled', 'select jsonb_agg(to_jsonb(s)) from public.purchase_settlements($1) s');
  perform pg_temp.reads(w, 'months of the till', 'select public.till_report_months_v1($1)');
  perform pg_temp.reads(w, 'returns at the till', 'select public.till_in_returns_v1($1, ''2031-01-01'', ''2031-03-30'')');
  perform pg_temp.reads(w, 'movements of the drawer', 'select jsonb_agg(to_jsonb(s) order by s.n, s.role, s.amount) from public.till_session_moves($1, null, ''Europe/Paris'', true) s');
  perform pg_temp.reads(w, 'receipts in the books', 'select jsonb_agg(to_jsonb(s) order by s.number) from public.till_book_receipts($1, ''Europe/Paris'', ''2031-01-01'', ''2031-03-30'') s');
  perform pg_temp.reads(w, 'tax of the lots', 'select jsonb_agg(public.stock_lot_vat(l.id) order by l.id) from public.stock_lots l where l.workspace_id = $1');
end $f$;
-- Every figure of the business, those of a later migration too: by the months, by the days, and the lines of the overviews.
create function pg_temp.all_figures(w int, p_from date, p_until date) returns void language plpgsql as $f$
declare p record; v_when text := ' until ' || p_until;
begin
  for p in select f.proname as name, pg_get_function_identity_arguments(f.oid) as args from pg_proc f where f.pronamespace = 'public'::regnamespace
             and f.prorettype = 'jsonb'::regtype and f.pronargs - f.pronargdefaults = 3 and (f.proname like 'kpi\_%' or f.proname = 'site_figures_v1') order by 1 loop
    if p.args = 'p_workspace_id uuid, p_from text, p_to text' then
      perform pg_temp.reads(w, p.name || v_when, format('select public.%I($1, %L, %L)', p.name, to_char(p_from, 'YYYY-MM'), to_char(p_until, 'YYYY-MM')));
      perform pg_temp.reads(w, p.name || ' of the month' || v_when, format('select public.%I($1, %2$L, %2$L)', p.name, to_char(p_until, 'YYYY-MM')));
    elsif p.args like 'p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_%' then
      perform pg_temp.reads(w, p.name || v_when, format('select public.%I($1, %L, %L)', p.name, p_from::timestamp at time zone 'Europe/Paris', (p_until + 1)::timestamp at time zone 'Europe/Paris'));
    end if;
  end loop;
  perform pg_temp.reads(w, 'line of the overview' || v_when, 'select x from jsonb_path_query(public.my_businesses_summary_v1(), ''$.** ? (@.workspace_id == $w)'', jsonb_build_object(''w'', $1)) x limit 1');
  perform pg_temp.reads(w, 'what waits' || v_when, 'select public.workspace_waiting_v1($1)');
  perform pg_temp.reads(w, 'first run' || v_when, 'select to_jsonb(public.business_first_run($1))');
  perform pg_temp.reads(w, 'turnover' || v_when, format('select jsonb_agg(to_jsonb(t)) from public.small_business_turnover_of($1, %s) t', extract(year from p_until)));
  perform pg_temp.reads(w, 'calendar' || v_when, format('select to_jsonb(public.calendar_items($1, %L, %L))', p_from, p_until + 30));
end $f$;
create function pg_temp.three_months(w int) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(100 + w); m uuid := pg_temp.u(202 + 10 * w); v_lines jsonb;
begin
  perform pg_temp.to_(w, '2031-01-05T10:00');
  perform pg_temp.does(w, 1, 'an invoice of December', format('select public.create_invoice(%L, %L, ''2030-12'', null, false, ''subscription'', false)', b, m));
  update public.invoice_maturities set basis = 'document_term', due_on = '2031-01-10', terms_days = 0, evidence = 'synthetic' where workspace_id = b;
  perform pg_temp.does(w, 2, 'an expense in January', format('select public.submit_expense(%L, 1234, ''other'', ''Synthetic'')', b));
  perform pg_temp.does(w, 0, 'goods come in', format('insert into public.services (workspace_id, name, price_cents, stock) values (%L, ''Synthetic goods'', 500, 10) returning id', b));
  perform pg_temp.to_(w, '2031-02-10T10:00');
  v_lines := jsonb_build_array(jsonb_build_object('item_id', (select s.id from public.services s where s.workspace_id = b and s.name = 'Synthetic goods'),
    'from', public.stock_place(b, 'warehouse'), 'location_id', public.stock_place(b, 'warehouse'), 'quantity', '3'));
  perform pg_temp.does(w, 1, 'goods are used', format('select public.stock_consume_v1(%L, gen_random_uuid(), %L::jsonb)::text', b, v_lines));
  perform pg_temp.does(w, 1, 'goods of tomorrow', format('select public.stock_consume_v1(%L, gen_random_uuid(), %L::jsonb, ''2031-02-11 10:00+01'')::text', b, v_lines));
  perform pg_temp.does(w, 1, 'goods of the hour before', format('select public.stock_consume_v1(%L, gen_random_uuid(), %L::jsonb, ''2031-02-10 09:00+01'')::text', b, v_lines));
  perform pg_temp.does(w, 1, 'January is closed', format('select public.close_book_period_v1(%L, ''2031-01-01'', ''2031-01-31'')', b));
  perform pg_temp.does(w, 1, 'February is not over', format('select public.close_book_period_v1(%L, ''2031-02-01'', ''2031-02-28'')', b));
  perform pg_temp.does(w, 1, 'a payment into closed January', format('select public.record_payment(%L, %L, 1000, '''', ''cash'', ''2031-01-15'')', b, m));
  perform pg_temp.does(w, 1, 'a payment of tomorrow', format('select public.record_payment(%L, %L, 1000, '''', ''cash'', ''2031-02-11'')', b, m));
  perform pg_temp.does(w, 1, 'a payment today', format('select public.record_payment(%L, %L, 1000, '''', ''cash'', ''2031-02-10'')', b, m));
  perform pg_temp.a_day_at_the_till(w, '2031-02-10');
  perform pg_temp.orders_go_out(w);
  perform pg_temp.all_figures(w, '2031-01-01', '2031-02-10');
  perform pg_temp.to_(w, '2031-03-02T10:00');
  perform pg_temp.orders_come_in(w);
  perform pg_temp.to_(w, '2031-03-29T23:30');
  perform pg_temp.does(w, 1, 'a payment in the evening', format('select public.record_payment(%L, %L, 700, '''', ''cash'')', b, m));
  perform pg_temp.to_(w, '2031-03-30T12:00');
  perform pg_temp.does(w, 4, 'an expense after the night of the clocks', format('select public.submit_expense(%L, 999, ''other'', ''Synthetic'')', b));
  perform pg_temp.all_pages(w);
  perform pg_temp.all_figures(w, '2031-01-01', '2031-03-30');
end $f$;

select pg_temp.three_months(2);
-- the clock is a change of the tables, which waits for everything that runs at the end of a transaction
select set_config('deskilo.clock', '', true);
set constraints all immediate;
select pg_temp.the_server_gets_the_clock();
set constraints all deferred;
select is(clock.missed(), '', 'every function and column of the app now asks the clock of those days');
select pg_temp.three_months(1);

-- ── every table of the two, without the evidence columns ──
-- (when a row happened stands beside the evidence only on a chosen date; in real time the evidence itself says it)
create temp table raw (w int, tab text, n int generated always as identity, j jsonb);
do $do$
declare t record;
begin
  for t in select c.relname as name from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname not like 'workspace\_clock%' order by 1 loop
    execute format('insert into raw (w, tab, j) select case x.workspace_id when %L then 1 else 2 end, %L, to_jsonb(x) - public.system_column_names() || case when to_jsonb(x) ? ''happened_at'' then jsonb_build_object(''happened_at'', coalesce(to_jsonb(x) ->> ''happened_at'', to_jsonb(x) ->> ''created_datetime'')) else ''{}'' end from public.%I x where x.workspace_id in (%L, %L)',
      pg_temp.u(101), t.name, t.name, pg_temp.u(101), pg_temp.u(102));
  end loop;
end $do$;
insert into raw (w, tab, j) select w, 'page', jsonb_build_object(page, answer) from pages;
-- The number of a payment slip comes from one counter for all businesses.
update raw set j = j #- '{legal_snapshot,qrr}' where tab = 'invoices';
-- ── what still differs, and the branch that clears it ──
-- 0: evidence of the real moment and counters of the whole server, which stay
create temp table known (branch int, columns text);
insert into known values
(0, 'billing_runs.ran_at invoice_issue_notices.net_request_id invoice_issue_notices.queued_at invoice_maturities.created_at member_term_changes.seq provenance_envelopes.produced_at
     realtime_deletions.id reminder_attempts.at reminder_attempts.created_at reminder_attempts.net_request_id reminder_intents.created_at reminder_intents.prepared_at services.created_at');
create temp view listed as select branch, c as col from known, regexp_split_to_table(columns, '\s+') c;

-- ── the rows of the two in one form ──
-- An id is replaced by the table it leads to and the place of its row there; a moment is cut to its minute, a hash is only one.
create temp table ids (id text primary key, name text);
insert into ids select pg_temp.u(n)::text, 'person ' || n from generate_series(1, 4) n;
insert into ids select pg_temp.u(100 + w)::text, 'business' from generate_series(1, 2) w;
insert into ids select pg_temp.u(500 + w)::text, 'site' from generate_series(1, 2) w;
insert into ids select pg_temp.u(200 + 10 * w + n)::text, 'member ' || n from generate_series(1, 2) w, generate_series(1, 4) n;
insert into ids select distinct on (j ->> 'id') j ->> 'id', tab from raw where j ->> 'id' ~ '^[0-9a-f]{8}-' order by j ->> 'id' on conflict do nothing;
create function pg_temp.plain(p text, p_moments boolean) returns text language plpgsql as $f$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(p, '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', 'g') x loop
    p := replace(p, m, coalesce((select i.name from ids i where i.id = m), 'an id'));
  end loop;
  p := regexp_replace(p, '[0-9a-f]{32,}', 'a hash', 'g');
  return regexp_replace(p, '(\d{4}-\d\d-\d\d[T ]\d\d:\d\d):\d\d(\.\d+)?([+-]\d\d(:\d\d)?|Z)?', case when p_moments then '\1' else 'a moment' end, 'g');
end $f$;
-- The place comes from what must be the same: a counter of the whole server would sort 10 before 9 and change the places of two rows.
with placed as (select j ->> 'id' as id, tab, dense_rank() over (partition by w, tab order by pg_temp.plain((j - array(select split_part(l.col, '.', 2) from listed l where split_part(l.col, '.', 1) = tab))::text, false)) as place from raw where j ? 'id')
update ids i set name = p.tab || ' ' || p.place from placed p where p.id = i.id and i.name = p.tab;
create temp table cells as
  select r.w, r.tab, r.n, r.tab || '.' || e.key as col, pg_temp.plain(e.value::text, true) as val from raw r, jsonb_each(r.j) e;
create temp table differs as
  select coalesce(a.col, b.col) as col, left(a.v, 60) as server, left(b.v, 60) as chosen
    from (select col, string_agg(val, ' ' order by val collate "C") as v from cells where w = 1 group by 1) a
    full join (select col, string_agg(val, ' ' order by val collate "C") as v from cells where w = 2 group by 1) b on b.col = a.col
   where a.v is distinct from b.v;

-- ── the two beside each other ──
select is((select string_agg(distinct split_part(page, ' ', 1) || ': ' || (answer #>> '{}'), ', ') from pages where answer #>> '{}' like 'ERR%' and answer #>> '{}' !~ '^ERR (0A000|DKN01|42501) .*(\moff\M|not enabled)'), null, 'every figure is answered but those whose function is off');
select is((select coalesce(string_agg(col, ' ' order by col collate "C"), '') from differs where col not in (select l.col from listed l)), '',
  'a chosen date gives what the real one gives: a new difference is repaired with public.business_now(<business>), not listed');
select is((select coalesce(string_agg(col, ' ' order by col collate "C"), '') from listed l where col not in (select d.col from differs d)
    -- a mark for open apps goes after ten minutes: without a row there is nothing its counter could differ in
    and exists (select 1 from raw r where r.tab = split_part(l.col, '.', 1))), '',
  'and what no longer differs has left the list');
create temp view whole as select w, tab, jsonb_object_agg(col, val)::text as body from cells where col not in (select l.col from listed l) group by w, tab, n;
select is((select count(*)::int from ((select tab, body, count(*) from whole where w = 1 group by 1, 2 except select tab, body, count(*) from whole where w = 2 group by 1, 2)) x), 0,
  'each row as a whole is the same but for those columns');
create temp view apart as select a.what from answers a join answers b on b.what = a.what and b.w = 2 where a.w = 1 and a.answer <> b.answer;
select is((select string_agg(what, ', ' order by what) from apart), null, 'each step has the same answer, the refusals too');
select is((select string_agg(what || ': ' || answer, ', ' order by step) from answers where w = 1 and answer like 'ERR%'), 'goods of tomorrow: ERR DKG07 a command is not in the future, February is not over: ERR DKB09 a period that has not ended cannot be closed not_over, a payment into closed January: ERR DKB08 this payment is dated inside a closed period of the books: it is booked in the open period, a payment of tomorrow: ERR P0001 payment date is in the future',
  'on both sides a month that goes on is not closed, and nothing is booked into a closed one or on a day to come');
-- what the months were for: the invoices, the expenses, the reminders and the end of a term are there
select is((select concat_ws(' | ',
    (select string_agg(i.period, ', ' order by i.period) from public.invoices i where i.workspace_id = pg_temp.u(100 + w) and i.member_id = pg_temp.u(202 + 10 * w)),
    (select string_agg(o.due_on::text, ', ' order by o.due_on) from public.expense_occurrences o where o.workspace_id = pg_temp.u(100 + w)),
    (select string_agg(r.level || ' ' || (r.sent_at at time zone 'Europe/Paris')::date, ', ' order by r.sent_at) from public.invoice_reminders r where r.workspace_id = pg_temp.u(100 + w)),
    (select string_agg(state || ' ' || applied_on, ', ' order by due_on) from public.member_term_changes c where c.workspace_id = pg_temp.u(100 + w) and c.source = 'scheduled'))),
  '2030-12, 2031-02 | 2031-02-01, 2031-03-01 | 1 2031-01-11, 2 2031-01-25, 3 2031-02-08 | applied 2031-02-20',
  'an invoice of a month, the rent of two, three reminders and the end of a term' || case w when 1 then ' on the days of the server' else ' on the chosen ones' end)
  from generate_series(1, 2) w;
select is((select string_agg((occurred_at at time zone 'Europe/Paris')::date::text, ', ' order by occurred_at) from public.stock_movements where workspace_id = pg_temp.u(100 + w)),
  '2031-01-05, 2031-02-10, 2031-02-10, 2031-03-02, 2031-03-02', 'goods come in, are used, delivered and put away' || case w when 1 then ' on the days of the server' else ' on the chosen ones' end) from generate_series(1, 2) w;
-- two empty tables are equal as well: each step at the till and with goods has written its rows
create temp table written (tab text, n int);
insert into written values ('counter_till_sessions', 1), ('counter_receipts', 2), ('counter_receipt_copies', 1), ('counter_cash_entries', 1), ('counter_refunds', 1), ('counter_day_closes', 1),
  ('customer_orders', 1), ('goods_deliveries', 1), ('customer_order_invoicings', 1), ('purchase_orders', 1), ('purchase_order_receipts', 1), ('stock_receipt_allocations', 1),
  ('outgoing_payments', 1), ('purchase_settlement_allocations', 1);
select is((select count(*)::int from raw r where r.w = x.w and r.tab = t.tab), t.n, t.tab || case x.w when 1 then ': written on the days of the server' else ': written on the chosen ones' end)
  from written t, generate_series(1, 2) x(w) order by t.tab, x.w;
select * from finish();
rollback;
