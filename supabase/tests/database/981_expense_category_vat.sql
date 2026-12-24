-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5440 / 1337: the usual VAT of an expense category, and a draft of a supplier's bill opened again.
-- A the category keeps its rate and share, leaves what is not sent, refuses a percent out of range by its field; B a draft of
-- two lines at two rates is read back as sent, edited and sent for approval, keeping its bank line, order, evidence and what
-- the edit did not send; C the refusals of an edit carry codes of their own.
begin;
select plan(24);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values ('00000000-0000-4000-8000-0000009810a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','owner@catvat.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,vat_regime) values
 ('00000000-0000-4000-8000-0000009810b1','Numa','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000009810a1','dev',
  '{"moneyTab":true,"purchases":true,"supplyExpenses":true,"inputVat":true,"vatManagement":true,"expenseCategories":true}','vat_registered');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000009810c1','00000000-0000-4000-8000-0000009810b1','00000000-0000-4000-8000-0000009810a1',true,true,'active');
insert into public.sites(id,workspace_id,name,legal_id,country_code,is_default) values
 ('00000000-0000-4000-8000-0000009810d1','00000000-0000-4000-8000-0000009810b1','Atelier','111','FR',true);
insert into public.suppliers(id,workspace_id,supplier_number,name,status,country_code) values
 ('00000000-0000-4000-8000-0000009810f1','00000000-0000-4000-8000-0000009810b1','1','Atelier Plume','active','FR');
insert into public.services(id,workspace_id,name,price_cents,active,stock,inventory_unit,tracking,stockable) values
 ('00000000-0000-4000-8000-0000009810e1','00000000-0000-4000-8000-0000009810b1','Beans',900,true,null,'piece','none',true);

create function pg_temp.w() returns uuid language sql as $$ select '00000000-0000-4000-8000-0000009810b1'::uuid $$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_text text; v_detail jsonb;
begin
  execute p_sql;
  return 'none';
exception when others then
  get stacked diagnostics v_text = pg_exception_detail;
  v_detail := case when v_text like '{%' then v_text::jsonb end;
  return sqlstate || ' ' || coalesce(v_detail ->> 'field', v_detail ->> 'revision', v_detail ->> 'state', '') || ' ' || coalesce(v_detail ->> 'reason', '');
end $$;
-- the category as the command answers it
create function pg_temp.cat(p jsonb) returns jsonb language sql as $$ select public.expense_category_save_v1(pg_temp.w(), gen_random_uuid(), p) $$;
-- a draft of a bill saved at a revision
create function pg_temp.save(rev int, p jsonb) returns jsonb language sql as $$ select public.save_purchase_draft_v1(pg_temp.w(), gen_random_uuid(), rev, p) $$;
create function pg_temp.detail() returns jsonb language sql as $$ select public.purchase_detail_v1(pg_temp.w(), current_setting('t.p')::uuid) $$;
-- the bank line and the order the draft names
create function pg_temp.links() returns text language sql as $$
  select source_bank_line_id || ' ' || purchase_order_id from public.purchase_documents where id = current_setting('t.p')::uuid;
$$;
-- one line of the draft as it is read
create function pg_temp.line(n int, keys text[]) returns text language sql as $$
  select string_agg(coalesce(pg_temp.detail() -> 'lines' -> (n - 1) ->> k, '-'), ' ' order by o) from unnest(keys) with ordinality as x(k, o);
$$;
do $$ begin perform set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000009810a1","role":"authenticated"}', true); end $$;

-- ── A the category ──────────────────────────────────────────────────────────
do $$ begin perform set_config('t.c', pg_temp.cat('{"label": "Fuel", "vat_rate_percent": 20, "deductible_percent": 80}')::text, true); end $$;
select is((current_setting('t.c')::jsonb ->> 'vat_rate_percent')::numeric, 20::numeric, 'A: the usual rate is answered');
select is((current_setting('t.c')::jsonb ->> 'deductible_percent')::numeric, 80::numeric, 'A: the usual share is answered');
do $$ begin perform pg_temp.cat(jsonb_build_object('id', current_setting('t.c')::jsonb ->> 'id', 'label', 'Diesel')); end $$;
select results_eq($$ select label, vat_rate_percent, deductible_percent from public.expense_categories where id = (current_setting('t.c')::jsonb ->> 'id')::uuid $$,
  $$ values ('Diesel', 20::numeric, 80::numeric) $$, 'A: a rename that sends neither leaves both');
do $$ begin perform pg_temp.cat(jsonb_build_object('id', current_setting('t.c')::jsonb ->> 'id', 'vat_rate_percent', null, 'deductible_percent', 0)); end $$;
select results_eq($$ select label, vat_rate_percent, deductible_percent from public.expense_categories where id = (current_setting('t.c')::jsonb ->> 'id')::uuid $$,
  $$ values ('Diesel', null::numeric, 0::numeric) $$, 'A: a rate sent as null is taken off, a share of 0 is a share');
select is(pg_temp.err($$ select pg_temp.cat('{"label": "X", "vat_rate_percent": 100.5}') $$), 'DKG11 vat_rate_percent out_of_range', 'A: a rate above 100 is refused, the field named');
select is(pg_temp.err($$ select pg_temp.cat('{"label": "X", "deductible_percent": -1}') $$), 'DKG11 deductible_percent out_of_range', 'A: a share below 0 is refused, the field named');
select is(pg_temp.err($$ select pg_temp.cat('{"label": "X", "deductible_percent": "all"}') $$), 'DKG11 deductible_percent not_a_number', 'A: a word is no share');
select is((select count(*)::int from public.expense_categories where workspace_id = pg_temp.w() and label = 'X'), 0, 'A: nothing refused was kept');

-- ── B the draft ─────────────────────────────────────────────────────────────
create function pg_temp.bill(p_id text, p_lines jsonb) returns jsonb language sql as $$
  select jsonb_strip_nulls(jsonb_build_object('purchase_id', p_id, 'kind', 'bill', 'supplier_id', '00000000-0000-4000-8000-0000009810f1', 'original_reference', 'F-1',
    'original_date', '2026-05-04', 'due_on', '2026-06-03', 'category_id', current_setting('t.c')::jsonb ->> 'id', 'lines', p_lines));
$$;
create function pg_temp.lines(p_first int) returns jsonb language sql as $$
  select jsonb_build_array(
    jsonb_build_object('description', 'Beans', 'service_id', '00000000-0000-4000-8000-0000009810e1', 'quantity', 6, 'unit', 'piece', 'gross_cents', p_first, 'net_cents', p_first - 825,
      'tax_cents', 825, 'tax_rate_percent', 5.5, 'recoverable_tax_cents', 825, 'recognition_kind', 'stock'),
    jsonb_build_object('description', 'Repair', 'quantity', 2, 'unit', 'hour', 'gross_cents', 12000, 'net_cents', 10000, 'tax_cents', 2000,
      'tax_rate_percent', 20, 'recoverable_tax_cents', 1000, 'recognition_kind', 'operating', 'is_service', true, 'cost_site_id', '00000000-0000-4000-8000-0000009810d1'));
$$;
do $$
declare v_st uuid; v_line uuid; v_order uuid;
begin
  perform set_config('t.p', pg_temp.save(0, pg_temp.bill(null, pg_temp.lines(15825))
    || '{"received_on": "2026-05-06", "service_from": "2026-05-01", "service_to": "2026-05-31", "payer_kind": "workspace"}') ->> 'purchase_id', true);
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (pg_temp.w(), 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('e', 64), '2026-05-01', '2026-05-31') returning id into v_st;
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, reference, line_hash, counterparty_name)
  values (v_st, pg_temp.w(), 'FR7630006000011234567890189', 1, '2026-05-07', '2026-05-07', -27825, 'EUR', 'TX1', '', repeat('6', 64), 'Atelier Plume') returning id into v_line;
  insert into public.purchase_orders (workspace_id, year, number, supplier_id, currency, created_by_member_id) values (pg_temp.w(), 2026, 1, '00000000-0000-4000-8000-0000009810f1', 'EUR', '00000000-0000-4000-8000-0000009810c1') returning id into v_order;
  update public.purchase_documents set source_bank_line_id = v_line, purchase_order_id = v_order where id = current_setting('t.p')::uuid;
  insert into public.purchase_sources (workspace_id, purchase_id, source_kind, source_id, original_hash, original_reference)
  values (pg_temp.w(), current_setting('t.p')::uuid, 'manual', gen_random_uuid(), repeat('a', 64), 'scan');
  perform set_config('t.before', pg_temp.detail()::text, true);
  perform set_config('t.links', pg_temp.links(), true);
end $$;
select is(pg_temp.line(1, '{description,service_id,quantity,unit,gross_cents,net_cents,tax_cents,recognition_kind,is_service}'),
  'Beans 00000000-0000-4000-8000-0000009810e1 6.000000 piece 15825 15000 825 stock false', 'B: the first line is read back as sent');
select is(pg_temp.line(2, '{description,service_id,quantity,unit,gross_cents,tax_cents,recoverable_tax_cents,recognition_kind,is_service,cost_site_id,place_name}'),
  'Repair - 2.000000 hour 12000 2000 1000 operating true 00000000-0000-4000-8000-0000009810d1 Atelier', 'B: the second too: a service with its unit, its share and its place');
select is((select array_agg((l ->> 'tax_rate_percent')::numeric) from jsonb_array_elements(pg_temp.detail() -> 'lines') l), array[5.5, 20]::numeric[], 'B: each at its own rate');
-- the draft read is sent again as it is
do $$ begin perform pg_temp.save(1, pg_temp.bill(current_setting('t.p'), pg_temp.detail() -> 'lines')); end $$;
select is(pg_temp.detail() - 'revision', current_setting('t.before')::jsonb - 'revision', 'B: a draft read and saved again is the same document, revision aside');
select is(pg_temp.detail() ->> 'revision', '2', 'B: at its next revision');
do $$ begin perform pg_temp.save(2, pg_temp.bill(current_setting('t.p'), pg_temp.lines(15826)) || '{"original_reference": "F-2", "original_date": "2026-05-05"}'); end $$;
select is(pg_temp.detail() ->> 'original_reference' || ' ' || (pg_temp.detail() ->> 'original_date') || ' ' || pg_temp.line(1, '{gross_cents,net_cents}'), 'F-2 2026-05-05 15826 15001', 'B: an edit writes the number, the date and the lines');
select is(pg_temp.links(), current_setting('t.links'), 'B: the bank line and the order survive the edit');
select is(pg_temp.detail() -> 'sources', current_setting('t.before')::jsonb -> 'sources', 'B: and so does the evidence');
select is(jsonb_build_array(pg_temp.detail() -> 'received_on', pg_temp.detail() -> 'service_from', pg_temp.detail() -> 'service_to', pg_temp.detail() -> 'payer_kind'),
  '["2026-05-06", "2026-05-01", "2026-05-31", "workspace"]'::jsonb, 'B: what the edit did not send stays');
do $$ begin perform pg_temp.save(3, pg_temp.bill(current_setting('t.p'), pg_temp.lines(15826)) || '{"received_on": null, "payer_kind": "unpaid"}'); end $$;
select is(jsonb_build_array(pg_temp.detail() -> 'received_on', pg_temp.detail() -> 'payer_kind'), '[null, "unpaid"]'::jsonb, 'B: what it sends is written, empty too');

-- ── C the refusals ──────────────────────────────────────────────────────────
select is(pg_temp.err($$ select pg_temp.save(3, pg_temp.bill(current_setting('t.p'), pg_temp.lines(1000))) $$), 'DK409 4 ', 'C: a draft saved since it was read is a conflict, its revision named');
select is(pg_temp.err($$ select pg_temp.save(1, pg_temp.bill(null, pg_temp.lines(15825))) $$), 'DK409 0 ', 'C: a new draft has no revision');
select is(pg_temp.err($$ select pg_temp.save(1, pg_temp.bill(gen_random_uuid()::text, pg_temp.lines(15825))) $$), 'DKG11 purchase unknown', 'C: an unknown draft is refused by its field');
select is(pg_temp.line(1, '{gross_cents}'), '15826', 'C: a refused edit changes nothing');
do $$ begin perform set_config('t.s', public.submit_purchase_v1(pg_temp.w(), current_setting('t.p')::uuid, 4, gen_random_uuid()) ->> 'state', true); end $$;
select is(current_setting('t.s'), 'pending', 'B: the edited draft is sent for approval');
select is(pg_temp.err($$ select pg_temp.save(4, pg_temp.bill(current_setting('t.p'), pg_temp.lines(15825))) $$), 'DKD01 pending ', 'C: a bill already sent is no draft');

select * from finish();
rollback;
