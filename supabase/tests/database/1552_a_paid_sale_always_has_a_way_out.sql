-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A sale is checked before the card is charged, and a sale whose card was accepted is finished as it was asked or given
-- back: what is refused before the card, each change between card and receipt, the goods to be counted, the two ways out
-- of a hanging receipt, the terminal's answer twice or late. Rolled back.
begin;
select plan(58);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.draft(p_user int, p_ws int, p_req int, p_receipt uuid, p_rev int, p_body text, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_draft_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_receipt, p_rev, p_body), p_delegated)
$f$;
create or replace function pg_temp.fin(p_user int, p_ws int, p_req int, p_receipt uuid, p_rev int, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_receipt, p_rev, p_tenders))
$f$;
create or replace function pg_temp.corr(p_user int, p_ws int, p_req int, p_orig uuid, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_orig, p_body))
$f$;
create or replace function pg_temp.line(p_desc text, p_qty text, p_price text, p_extra text default '') returns text language sql as $f$
  select format('{"description": "%s", "quantity": "%s", "unit_price": "%s", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}%s}', p_desc, p_qty, p_price, p_extra)
$f$;
create or replace function pg_temp.seq() returns text language sql stable as $f$
  select coalesce((select next_value::text from public.number_sequences where workspace_id = pg_temp.u(101) and journal = 'receipt'), 'none')
$f$;
create or replace function pg_temp.treq(p_user int, p_req int, p_receipt uuid, p_amount bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_tender_request_v1(%L, %L, %L, %L, %s)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt, 'card', p_amount))
$f$;
create or replace function pg_temp.tres(p_user int, p_req int, p_tender uuid, p_outcome text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_tender_resolve_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_tender, p_outcome, 'prov-' || p_req))
$f$;
create or replace function pg_temp.trec(p_user int, p_req int, p_tender uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_tender_reconcile_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_tender))
$f$;
create or replace function pg_temp.refund(p_user int, p_req int, p_correction uuid, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_refund_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_correction, p_body))
$f$;
create or replace function pg_temp.newdraft(p_req int, p_ref text) returns text language sql as $f$
  select pg_temp.f(pg_temp.draft(1, 101, p_req, null, null, '{"source_ref": "' || p_ref || '", "lines": [' || pg_temp.line('Haircut', '1', '12.00') || ']}'), 'receipt_id')
$f$;
create or replace function pg_temp.goodsline(p_item int, p_qty text) returns text language sql as $f$
  select format('{"item_id": "%s", "quantity": "%s", "supply": "goods"}', pg_temp.u(p_item), p_qty)
$f$;
create or replace function pg_temp.onhand() returns numeric language sql stable as $f$
  select coalesce(sum(quantity), 0) from public.stock_balances where item_id = pg_temp.u(301) and location_id = (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN')
$f$;
create or replace function pg_temp.ret(p_user int, p_req int, p_correction uuid, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_goods_return_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_correction, p_body))
$f$;
-- a draft of one line, asked for the whole amount by card and accepted: the receipt's id, or the refusal
create or replace function pg_temp.asked(p_n int, p_lines text, p_extra text default '') returns text language plpgsql as $f$
declare d text; q text;
begin
  d := pg_temp.draft(1, 101, 5000 + p_n * 10, null, null, format('{"source_ref": "p-%s", "lines": [%s]%s}', p_n, p_lines, p_extra));
  if d not like '{%' then return 'DRAFT ' || d; end if;
  q := pg_temp.treq(1, 5001 + p_n * 10, (d::jsonb ->> 'receipt_id')::uuid, (d::jsonb #>> '{totals,gross_minor}')::bigint);
  if q not like '{%' then return q; end if;
  perform set_config('t.tender', q::jsonb ->> 'tender_id', false);
  return d::jsonb ->> 'receipt_id';
end
$f$;
create or replace function pg_temp.paid(p_n int, p_lines text, p_extra text default '') returns uuid language plpgsql as $f$
declare r text := pg_temp.asked(p_n, p_lines, p_extra);
begin
  perform pg_temp.tres(1, 5002 + p_n * 10, current_setting('t.tender')::uuid, 'accepted');
  return r::uuid;
end
$f$;
-- finishes a paid receipt without another tender: its state, total and VAT, or the refusal
create or replace function pg_temp.done(p_n int, p_receipt uuid) returns text language plpgsql as $f$
declare v text := pg_temp.fin(1, 101, 5003 + p_n * 10, p_receipt, (select revision from public.counter_receipts where id = p_receipt), '[]');
begin
  if v not like '{%' then return left(v, 9); end if;
  return (select r.state || ' ' || r.total_minor || ' ' || r.tax_minor from public.counter_receipts r where r.id = p_receipt);
end
$f$;
-- a superuser's look at something that may not exist yet
create or replace function pg_temp.look(p_sql text) returns text language plpgsql as $f$
declare v text;
begin execute p_sql into v; return coalesce(v, 'none'); exception when others then return 'ERR ' || sqlstate; end
$f$;
create or replace function pg_temp.short(p_receipt uuid) returns text language sql as $f$
  select pg_temp.look(format($q$select string_agg(i.name || ' ' || trim_scale(g.quantity) || ' ' || g.reason || coalesce(' ' || l.lot_code, '') || coalesce(' ' || g.piece, ''), ', ' order by i.name collate "C", g.piece collate "C")
    from public.counter_goods_short g join public.services i on i.id = g.item_id left join public.stock_lots l on l.id = g.lot_id where g.receipt_id = %L$q$, p_receipt))
$f$;
create or replace function pg_temp.held(p_item int) returns text language sql as $f$
  select trim_scale(coalesce(sum(quantity), 0))::text from public.stock_balances where item_id = pg_temp.u(p_item) and location_id = (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN')
$f$;
create or replace function pg_temp.receive(p_req int, p_lines text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format($q$select public.stock_move_v1(%L, %L, (select jsonb_agg(x || jsonb_build_object('from', (select id from public.stock_locations where workspace_id = %L and kind = 'supplier'), 'to', (select id from public.stock_locations where workspace_id = %L and code = 'MAIN'))) from jsonb_array_elements(%L::jsonb) x), 'receipt')::text$q$,
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(101), pg_temp.u(101), p_lines))
$f$;
create or replace function pg_temp.cash(p_n int, p_lines text) returns text language plpgsql as $f$
declare d text := pg_temp.draft(1, 101, 7000 + p_n * 2, null, null, format('{"lines": [%s]}', p_lines));
begin
  d := pg_temp.fin(1, 101, 7001 + p_n * 2, (d::jsonb ->> 'receipt_id')::uuid, 1, format('[{"kind": "cash", "amount_minor": %s}]', d::jsonb #>> '{totals,gross_minor}'));
  return case when d like '{%' then 'sold' else d end;
end
$f$;
create or replace function pg_temp.end_it(p_user int, p_req int, p_receipt uuid, p_ref text, p_approval text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_end_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_ref, p_approval))
$f$;
-- one hanging receipt as the page reads it: paid, finish and give back with the reason of a closed way
create or replace function pg_temp.hang(p_user int, p_receipt uuid) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_hanging_receipts_v1(%L)::text', pg_temp.u(101)));
begin
  if v not like '{%' then return v; end if;
  return coalesce((select (x ->> 'state') || ' ' || (x ->> 'paid_minor') || ' finish ' || coalesce(x #>> '{finish,refusal,code}', 'open') || ' back ' || coalesce(x #>> '{give_back,refusal,code}', 'open')
                     from jsonb_array_elements(v::jsonb -> 'receipts') x where x ->> 'receipt_id' = p_receipt::text), 'not listed');
end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'paidsale-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, live_since, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Paid sale', 'FR', 'EUR', 'Pacific/Pago_Pago', pg_temp.u(1), 'prod', now(), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "stockManagement": true, "stockTags": true}', '{"member": ["issueInvoices"], "admin": ["issueInvoices", "viewFinances", "recordOutgoingPayments"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Mug', 500, true, 'piece', 'none', true),
  (pg_temp.u(302), pg_temp.u(101), 'Plate', 500, true, 'piece', 'none', true),
  (pg_temp.u(303), pg_temp.u(101), 'Bowl', 500, true, 'piece', 'none', true),
  (pg_temp.u(304), pg_temp.u(101), 'Spoon', 500, true, 'piece', 'none', true),
  (pg_temp.u(305), pg_temp.u(101), 'Wine', 500, true, 'piece', 'none', true),
  (pg_temp.u(306), pg_temp.u(101), 'Fork', 500, true, 'piece', 'none', true),
  (pg_temp.u(307), pg_temp.u(101), 'Pan', 500, true, 'piece', 'none', true),
  (pg_temp.u(308), pg_temp.u(101), 'Box', 500, true, 'piece', 'none', true),
  (pg_temp.u(309), pg_temp.u(101), 'Egg', 500, true, 'piece', 'none', true),
  (pg_temp.u(310), pg_temp.u(101), 'Cheese', 500, true, 'piece', 'lot', true);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode) values
  (pg_temp.u(311), pg_temp.u(101), 'Phone', 500, true, 'piece', 'serial', true, 'per_unit');
insert into public.services (id, workspace_id, name, price_cents, active) values (pg_temp.u(312), pg_temp.u(101), 'Class pass', 500, true);
insert into public.item_compositions (id, workspace_id, item_id, variant_id, revision, valid_from) values (pg_temp.u(901), pg_temp.u(101), pg_temp.u(308), null, 1, public.workspace_today(pg_temp.u(101)) - 30);
insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, component_variant_id, quantity, unit, waste_percent)
values (pg_temp.u(101), pg_temp.u(901), 0, pg_temp.u(309), null, 6, 'piece', 0);
do $d$ begin
  perform pg_temp.receive(4001, (select jsonb_agg(jsonb_build_object('item_id', pg_temp.u(n), 'quantity', 3))::text from generate_series(301, 307) n));
  perform pg_temp.receive(4002, jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(309), 'quantity', 10))::text);
  perform pg_temp.receive(4003, format('[{"item_id": "%s", "quantity": 2, "new_lot": {"code": "A", "total_cost_minor": 100}}, {"item_id": "%s", "quantity": 5, "new_lot": {"code": "B", "total_cost_minor": 100}}]', pg_temp.u(310), pg_temp.u(310)));
  perform pg_temp.receive(4004, format('[{"item_id": "%s", "quantity": 2, "units": [{"tag": "E28068940000401561D6CC01"}, {"tag": "E28068940000401561D6CC02"}], "new_lot": {"code": "P", "total_cost_minor": 100}}]', pg_temp.u(311)));
end $d$;
select is(pg_temp.held(301) || ' ' || pg_temp.held(309) || ' ' || pg_temp.held(310) || ' ' || pg_temp.held(311), '3 10 7 2', 'the goods of the fixture are on hand');

-- ── asked first ──────────────────────────────────────────────────────────────────────────────────────────────────
select is(left(pg_temp.asked(1, pg_temp.goodsline(301, '4')), 9), 'ERR DKG03', 'not enough on hand: refused before the card, with the code of the sale');
select is((select count(*) from public.counter_tenders)::text || ' ' || pg_temp.seq() || ' ' || pg_temp.held(301), '0 none 3', 'and nothing stays: no tender, no number, no movement');
create temp view locks_held as select l.classid::bigint c, l.objid::bigint o from pg_locks l where l.pid = pg_backend_pid() and l.locktype = 'advisory' and l.granted;
create temp table locks_before as select * from locks_held;
select set_config('t.a', pg_temp.asked(2, pg_temp.goodsline(301, '1')), false);
select is((select state from public.counter_tenders where receipt_id = current_setting('t.a')::uuid) || ' ' || pg_temp.seq() || ' ' || pg_temp.held(301) || ' '
  || (select count(*) from public.stock_movements where counter_receipt_id = current_setting('t.a')::uuid), 'requested none 3 0', 'a sale that can be issued is asked for, and the check left no number and no movement');
-- each request keeps the lock on its own number until its transaction ends: the basket's 5020 and the card's 5021
select is((select count(*)::int from (select c, o from locks_held except select c, o from locks_before
    except select (k >> 32) & 4294967295, k & 4294967295
             from (select hashtextextended('purchase_request:' || pg_temp.u(101)::text || pg_temp.u(n)::text, 0) k from unnest(array[5020, 5021]) n) q) x),
  0, 'nor a lock beyond those of the two requests');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.customerless_sales', '"refused"');
select is(left(pg_temp.asked(3, pg_temp.goodsline(301, '1')), 9), 'ERR DKL05', 'a business that names a customer on every sale is asked before the card');
select set_config('t.c', pg_temp.paid(4, pg_temp.goodsline(301, '1'), format(', "financial_subject_id": "%s"', pg_temp.u(202)))::text, false);
delete from public.setting_values where workspace_id = pg_temp.u(101) and key = 'counter.customerless_sales';

-- ── accepted is accepted ─────────────────────────────────────────────────────────────────────────────────────────
select set_config('t.p', pg_temp.paid(5, pg_temp.goodsline(302, '3'))::text, false);
select is(pg_temp.cash(1, pg_temp.goodsline(302, '2')), 'sold', 'another till sells two of the three in between');
select is(pg_temp.done(5, current_setting('t.p')::uuid), 'finalized 1500 250', 'stock sold elsewhere: the receipt comes with the amount paid');
select is(pg_temp.held(302) || ' ' || pg_temp.short(current_setting('t.p')::uuid), '0 Plate 2 not_enough', 'what was on hand left, the rest stands to be counted with receipt, article and quantity');
select is(pg_temp.look(format($q$select x ->> 'item_name' || ' ' || (x ->> 'quantity') || ' ' || (x ->> 'location_name' is not null) || ' ' || (x ->> 'number' is not null) from jsonb_array_elements(pg_temp.run_as(pg_temp.u(1), 'select public.counter_goods_short_v1(''%s'')::text')::jsonb -> 'goods') x$q$, pg_temp.u(101))),
  'Plate 2 true true', 'whoever looks after the stock reads it with its place and its receipt');

select set_config('t.p', pg_temp.paid(6, pg_temp.goodsline(303, '1'))::text, false);
update public.services set stockable = false where id = pg_temp.u(303);
select is(pg_temp.done(6, current_setting('t.p')::uuid) || ' ' || pg_temp.short(current_setting('t.p')::uuid), 'finalized 500 83 Bowl 1 not_kept', 'article no longer kept in stock: the receipt comes');
select set_config('t.p', pg_temp.paid(7, pg_temp.goodsline(304, '1'))::text, false);
update public.services set price_cents = 900 where id = pg_temp.u(304);
select is(pg_temp.done(7, current_setting('t.p')::uuid) || ' ' || pg_temp.short(current_setting('t.p')::uuid), 'finalized 500 83 none', 'price changed: the receipt has the price paid');
select set_config('t.p', pg_temp.paid(8, pg_temp.goodsline(304, '1'))::text, false);
update public.vat_rates set percent = 10 where id = pg_temp.u(801);
select is(pg_temp.done(8, current_setting('t.p')::uuid), 'finalized 900 150', 'VAT rate changed: the receipt has the VAT that was asked');
update public.vat_rates set percent = 20 where id = pg_temp.u(801);
select set_config('t.p', pg_temp.paid(9, pg_temp.goodsline(306, '1'))::text, false);
update public.services set active = false where id = pg_temp.u(306);
select is(pg_temp.done(9, current_setting('t.p')::uuid) || ' ' || pg_temp.held(306), 'finalized 500 83 2', 'article withdrawn: the receipt comes and the goods leave');
select set_config('t.p', pg_temp.paid(10, pg_temp.goodsline(305, '1'))::text, false);
update public.services set min_age = 18 where id = pg_temp.u(305);
select is(pg_temp.done(10, current_setting('t.p')::uuid) || ' ' || pg_temp.held(305), 'finalized 500 83 2', 'minimum age raised: the receipt comes');
select set_config('t.p', pg_temp.paid(11, pg_temp.goodsline(307, '1'))::text, false);
select set_config('t.day', public.workspace_today(pg_temp.u(101))::text, false);
update public.workspaces set timezone = 'Pacific/Kiritimati' where id = pg_temp.u(101);
select set_config('t.v', pg_temp.done(11, current_setting('t.p')::uuid), false);
select is(current_setting('t.v') || ' ' || (select (public.workspace_today(pg_temp.u(101)) > current_setting('t.day')::date) || ' ' || (r.frozen ->> 'tax_point' = current_setting('t.day'))
  from public.counter_receipts r where r.id = current_setting('t.p')::uuid), 'finalized 500 83 true true', 'midnight passed: the receipt comes, taxed on the day it was asked');

-- a lot and a piece that the line named and that are gone
select set_config('t.lot', (select id::text from public.stock_lots where item_id = pg_temp.u(310) and lot_code = 'A'), false);
select set_config('t.p', pg_temp.paid(12, format('{"item_id": "%s", "quantity": "2", "lot_id": "%s"}', pg_temp.u(310), current_setting('t.lot')))::text, false);
select is(pg_temp.cash(2, format('{"item_id": "%s", "quantity": "1", "lot_id": "%s"}', pg_temp.u(310), current_setting('t.lot'))), 'sold', 'one of the two of lot A is sold elsewhere');
select is(pg_temp.done(12, current_setting('t.p')::uuid) || ' ' || pg_temp.held(310) || ' ' || pg_temp.short(current_setting('t.p')::uuid), 'finalized 1000 167 5 Cheese 1 lot A', 'a lot that is gone is named, and no other lot is taken for it');
select set_config('t.p', pg_temp.paid(13, format('{"item_id": "%s", "quantity": "2", "units": [{"tag": "E28068940000401561D6CC01"}, {"tag": "E28068940000401561D6CC02"}]}', pg_temp.u(311)))::text, false);
select is(pg_temp.cash(3, format('{"item_id": "%s", "quantity": "1", "units": [{"tag": "E28068940000401561D6CC01"}]}', pg_temp.u(311))), 'sold', 'one of the two pieces is sold elsewhere');
select is(pg_temp.done(13, current_setting('t.p')::uuid) || ' ' || pg_temp.held(311) || ' ' || pg_temp.short(current_setting('t.p')::uuid), 'finalized 1000 167 0 Phone 1 piece E28068940000401561D6CC01', 'the piece still here leaves, the one that is gone is named');
-- an article made of others: its parts are what is missing
select set_config('t.p', pg_temp.paid(14, format('{"item_id": "%s", "quantity": "1"}', pg_temp.u(308)))::text, false);
select is(pg_temp.cash(4, pg_temp.goodsline(309, '8')), 'sold', 'most of the parts are sold elsewhere');
select is(pg_temp.done(14, current_setting('t.p')::uuid) || ' ' || pg_temp.held(309) || ' ' || pg_temp.short(current_setting('t.p')::uuid), 'finalized 500 83 0 Egg 4 not_enough', 'of an article made of others, the missing part is written down');
-- the stock ledger switched off
select set_config('t.p', pg_temp.paid(15, pg_temp.goodsline(307, '1'))::text, false);
update public.workspaces set feature_flags = feature_flags || '{"stockManagement": false}' where id = pg_temp.u(101);
select is(pg_temp.done(15, current_setting('t.p')::uuid) || ' ' || pg_temp.short(current_setting('t.p')::uuid), 'finalized 500 83 Pan 1 ledger_off', 'the goods ledger switched off: the receipt comes');
update public.workspaces set feature_flags = feature_flags || '{"stockManagement": true}' where id = pg_temp.u(101);
-- a customer asked for only after the card
select set_config('t.p', pg_temp.paid(16, pg_temp.line('Haircut', '1', '12.00'))::text, false);
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.customerless_sales', '"refused"');
select is(pg_temp.done(16, current_setting('t.p')::uuid), 'finalized 1200 200', 'a customer required since: the paid sale is finished without one');
delete from public.setting_values where workspace_id = pg_temp.u(101) and key = 'counter.customerless_sales';

-- ── twice and late ───────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.done(17, current_setting('t.p')::uuid) , 'ERR DKL04', 'finished once more under another request: one receipt');
select is(pg_temp.f(pg_temp.fin(1, 101, 5163, current_setting('t.p')::uuid, 1, '[]'), 'replayed'), 'true', 'and the same request answers the same receipt');
select set_config('t.p', pg_temp.paid(18, pg_temp.line('Haircut', '1', '12.00'))::text, false);
select is(left(pg_temp.tres(1, 6001, current_setting('t.tender')::uuid, 'accepted'), 9) || ' ' || pg_temp.done(18, current_setting('t.p')::uuid) || ' '
  || (select count(*) from public.counter_tenders where receipt_id = current_setting('t.p')::uuid), 'ERR DKL11 finalized 1200 200 1', 'the terminal''s answer twice: one card payment, one receipt');

-- ── the two ways out ─────────────────────────────────────────────────────────────────────────────────────────────
select set_config('t.h', pg_temp.paid(20, pg_temp.goodsline(307, '1'))::text, false);
select is(pg_temp.hang(1, current_setting('t.h')::uuid) || ' / ' || pg_temp.hang(2, current_setting('t.h')::uuid), 'draft 500 finish open back open / draft 500 finish open back DKN01', 'a hanging receipt shows both ways, and to a cashier who may not give money back why one is closed');
select is(pg_temp.held(307) || ' ' || (select state from public.counter_receipts where id = current_setting('t.h')::uuid), '2 draft', 'reading it changes nothing');
select is(left(pg_temp.end_it(2, 6010, current_setting('t.h')::uuid, 'slip 1'), 9) || ' ' || left(pg_temp.end_it(1, 6011, current_setting('t.h')::uuid, ' '), 9), 'ERR DKN01 ERR DKL02', 'giving back is for who may give money back, and names a reference');
select is((select string_agg(pg_temp.look(format('update public.counter_tenders set %s where receipt_id = %L returning id', x.what, current_setting('t.h'))), ' ' order by x.n)
             from (values (1, 'given_back_at = now()'), (2, format('given_back_by_member_id = %L', pg_temp.u(201))), (3, 'given_back_ref = ''y''')) x(n, what)),
  'ERR DKL03 ERR DKL03 ERR DKL03', 'when, by whom and the reference are recorded together or not at all');
select set_config('t.e', pg_temp.end_it(1, 6012, current_setting('t.h')::uuid, 'slip 77'), false);
select is(pg_temp.f(current_setting('t.e'), 'state') || ' ' || pg_temp.f(current_setting('t.e'), 'given_back_minor') || ' ' || pg_temp.f(current_setting('t.e'), 'recorded_only'), 'ended 500 true', 'the draft is ended, and the answer says it only recorded it');
select is(pg_temp.look(format('select given_back_ref || '' '' || (given_back_by_member_id = %L) || '' '' || (given_back_at is not null) from public.counter_tenders where receipt_id = %L', pg_temp.u(201), current_setting('t.h'))), 'slip 77 true true', 'by whom, when and with which reference');
select is(pg_temp.hang(1, current_setting('t.h')::uuid) || ' ' || pg_temp.done(20, current_setting('t.h')::uuid) || ' ' || pg_temp.f(pg_temp.end_it(1, 6012, current_setting('t.h')::uuid, 'slip 77'), 'replayed'), 'not listed ERR DKL04 true', 'it hangs no more, is no sale any more, and a retry answers the same');
select is(left(pg_temp.end_it(1, 6013, current_setting('t.h')::uuid, 'slip 78'), 9) || ' ' || pg_temp.held(307) || ' ' || (select (number is null)::text from public.counter_receipts where id = current_setting('t.h')::uuid), 'ERR DKL11 2 true', 'nothing is given back twice, no goods moved, no number taken');
select is(pg_temp.look(format('update public.counter_receipts set note = ''x'' where id = %L returning note', current_setting('t.h'))) || ' ' || pg_temp.look(format('update public.counter_tenders set given_back_ref = ''y'' where receipt_id = %L returning given_back_ref', current_setting('t.h'))), 'ERR DKL03 ERR DKL03', 'an ended draft and its record stay as they are');

-- the source was receipted another way: the money is given back
select set_config('t.s', pg_temp.paid(21, pg_temp.line('Haircut', '1', '12.00'))::text, false);
select set_config('t.o', pg_temp.newdraft(6020, 'p-21'), false);
select is(left(pg_temp.fin(1, 101, 6021, current_setting('t.o')::uuid, 1, '[{"kind": "cash", "amount_minor": 1200}]'), 1), '{', 'the same source gets its receipt in cash');
select is(pg_temp.hang(1, current_setting('t.s')::uuid) || ' ' || left(pg_temp.done(21, current_setting('t.s')::uuid), 9), 'draft 1200 finish DKL04 back open ERR DKL04', 'a source already receipted is not sold twice, and its money can be given back');

-- an answer that arrives after the receipt was ended
select set_config('t.l', pg_temp.f(pg_temp.draft(1, 101, 6030, null, null, '{"lines": [' || pg_temp.line('Haircut', '1', '12.00') || ']}'), 'receipt_id'), false);
select set_config('t.t1', pg_temp.f(pg_temp.treq(1, 6031, current_setting('t.l')::uuid, 500), 'tender_id'), false);
select is(pg_temp.look(format('update public.counter_tenders set state = ''accepted'', given_back_at = now(), given_back_by_member_id = %L, given_back_ref = ''y'' where id = %L returning id', pg_temp.u(201), current_setting('t.t1'))),
  'ERR DKL03', 'a card is not accepted and given back in one write');
select is(left(pg_temp.tres(1, 6032, current_setting('t.t1')::uuid, 'accepted'), 1), '{', 'the first card of two is accepted');
select set_config('t.t2', pg_temp.f(pg_temp.treq(1, 6033, current_setting('t.l')::uuid, 700), 'tender_id'), false);
select is(pg_temp.hang(1, current_setting('t.l')::uuid), 'draft 500 finish DKL06 back open', 'while the second card is asked the sale waits for it');
select is(pg_temp.f(pg_temp.end_it(1, 6034, current_setting('t.l')::uuid, 'slip 5'), 'given_back_minor'), '500', 'the first is given back and the draft ended');
select is(pg_temp.f(pg_temp.tres(1, 6035, current_setting('t.t2')::uuid, 'accepted'), 'reconciliation') || ' ' || pg_temp.hang(1, current_setting('t.l')::uuid), 'needed ended 700 finish DKL04 back open', 'the late answer is not lost: its money stands to be given back');
select is(pg_temp.f(pg_temp.end_it(1, 6036, current_setting('t.l')::uuid, 'slip 6'), 'given_back_minor') || ' ' || pg_temp.hang(1, current_setting('t.l')::uuid), '700 not listed', 'and is given back like the first');

-- a draft changed after its card was accepted is no longer the sale the card paid
select set_config('t.g', pg_temp.paid(24, pg_temp.goodsline(301, '1'))::text, false);
select set_config('t.gt', current_setting('t.tender'), false);
select is(pg_temp.f(pg_temp.draft(1, 101, 6060, current_setting('t.g')::uuid, 1, '{"lines": [' || pg_temp.goodsline(301, '9') || ']}'), 'revision'), '2', 'the basket can grow after the card');
do $d$ begin perform pg_temp.trec(1, 6061, current_setting('t.gt')::uuid); end $d$;
select is(left(pg_temp.fin(1, 101, 6062, current_setting('t.g')::uuid, 2, '[{"kind": "cash", "amount_minor": 4000}]'), 9), 'ERR DKG03', 'a changed draft gets the checks of an unpaid sale');
do $d$ begin perform pg_temp.draft(1, 101, 6063, current_setting('t.g')::uuid, 2, '{"lines": [' || pg_temp.goodsline(301, '2') || ']}'); end $d$;
select is((select reconciliation from public.counter_tenders where id = current_setting('t.gt')::uuid), 'needed', 'and its card is marked for reconciling at every change');

-- a pass withdrawn after the card was asked is handed out, one withdrawn before is not
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency, catalogue_item_id) values (pg_temp.u(951), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, 500, 'EUR', pg_temp.u(312));
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": true, "sessions": true, "invoiceCreditNotes": true}' where id = pg_temp.u(101);
select is(left(pg_temp.asked(25, format('{"item_id": "%s", "quantity": "1"}', pg_temp.u(312))), 9), 'ERR DKO07', 'a pass without its holder is refused before the card');
select set_config('t.p', pg_temp.paid(26, format('{"item_id": "%s", "quantity": "1"}', pg_temp.u(312)), format(', "financial_subject_id": "%s"', pg_temp.u(202)))::text, false);
update public.session_entitlement_products set active = false where id = pg_temp.u(951);
select set_config('t.v', pg_temp.done(26, current_setting('t.p')::uuid), false);
select is(current_setting('t.v') || ' ' || (select count(*) from public.session_entitlements where product_id = pg_temp.u(951)), 'finalized 500 83 1', 'a pass withdrawn after the card was asked is handed out');
select set_config('t.p', pg_temp.paid(27, format('{"item_id": "%s", "quantity": "1", "session_product": "%s"}', pg_temp.u(312), pg_temp.u(951)), format(', "financial_subject_id": "%s"', pg_temp.u(202)))::text, false);
select set_config('t.v', pg_temp.done(27, current_setting('t.p')::uuid), false);
select is(current_setting('t.v') || ' ' || (select count(*) from public.session_entitlements where product_id = pg_temp.u(951)), 'finalized 500 83 1', 'a pass withdrawn before the card was asked is not, whatever the till sends');

-- the second person, where the business asks for one
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(3), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'paidsale-3@deskilo.test', '', now(), now(), now());
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active');
insert into public.account_badge_pins (user_id, pin_hash) values (pg_temp.u(3), extensions.crypt('1234', extensions.gen_salt('bf')));
create or replace function pg_temp.approve(p_req int, p_receipt text, p_amount int) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_second_person_approve_v1(%L, %L, ''refund'', %L, %s, %L, ''1234'')::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_amount, pg_temp.u(203))), 'approval_id')
$f$;
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.refund_second_person', '"always"');
select is(left(pg_temp.end_it(1, 6041, current_setting('t.s')::uuid, 'slip 7'), 4), 'ERR ', 'money given back without the second person is refused');
select is(pg_temp.f(pg_temp.end_it(1, 6040, current_setting('t.s')::uuid, 'slip 7', pg_temp.approve(6040, current_setting('t.s'), 1200)), 'state'), 'ended', 'and recorded once the second person approved it');
select set_config('t.m', pg_temp.f(pg_temp.draft(1, 101, 6070, null, null, '{"lines": [' || pg_temp.line('Haircut', '1', '12.00') || ']}'), 'receipt_id'), false);
update public.setting_values set value = '"above"' where workspace_id = pg_temp.u(101) and key = 'counter.refund_second_person';
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.refund_second_person_limit_minor', '1000');
select set_config('t.m1', pg_temp.f(pg_temp.treq(1, 6071, current_setting('t.m')::uuid, 600), 'tender_id'), false);
do $d$ begin perform pg_temp.tres(1, 6072, current_setting('t.m1')::uuid, 'accepted'); end $d$;
select set_config('t.m2', pg_temp.f(pg_temp.treq(1, 6073, current_setting('t.m')::uuid, 600), 'tender_id'), false);
select is(pg_temp.f(pg_temp.end_it(1, 6074, current_setting('t.m')::uuid, 'slip 8'), 'state'), 'ended', 'below the limit one person gives back');
do $d$ begin
  perform pg_temp.tres(1, 6075, current_setting('t.m2')::uuid, 'accepted');
end $d$;
select is(left(pg_temp.end_it(1, 6077, current_setting('t.m')::uuid, 'slip 9'), 4), 'ERR ', 'what was given back before counts towards the limit: the second small amount needs the second person');
select is(pg_temp.f(pg_temp.end_it(1, 6076, current_setting('t.m')::uuid, 'slip 9', pg_temp.approve(6076, current_setting('t.m'), 600)), 'state'), 'ended', 'and the approval is measured the same way');
delete from public.setting_values where workspace_id = pg_temp.u(101) and key like 'counter.refund_second_person%';

-- ── the session closed ───────────────────────────────────────────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"counterTillSessions": true}' where id = pg_temp.u(101);
select set_config('t.till', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text', pg_temp.u(101), pg_temp.u(6050), 'Till 1')), 'till_id'), false);
create or replace function pg_temp.open_till(p_req int) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 0, null::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), current_setting('t.till'))), 'session_id')
$f$;
select set_config('t.s1', pg_temp.open_till(6051), false);
select set_config('t.p', pg_temp.paid(22, pg_temp.line('Haircut', '1', '12.00'), format(', "till_id": "%s"', current_setting('t.till')))::text, false);
update public.counter_till_sessions set state = 'closed', closed_at = now(), closed_by_member_id = pg_temp.u(201), counted_minor = 0, expected_minor = 0, difference_minor = 0 where id = current_setting('t.s1')::uuid;
select is(left(pg_temp.done(22, current_setting('t.p')::uuid), 9) || ' ' || pg_temp.hang(1, current_setting('t.p')::uuid), 'ERR DKL12 draft 1200 finish DKL12 back open', 'the till closed: the paid sale waits for the next opening, or is given back');
select set_config('t.s2', pg_temp.open_till(6052), false);
select set_config('t.v', pg_temp.done(23, current_setting('t.p')::uuid), false);
select is(current_setting('t.v') || ' ' || (select (till_session_id = current_setting('t.s2')::uuid)::text from public.counter_receipts where id = current_setting('t.p')::uuid), 'finalized 1200 200 true', 'and is finished in the session its till has open now');

-- the day and the books: an ended draft is no takings, and neither is what was given back
select is((select sum(gross_cents)::text from public.till_vat_receipts(pg_temp.u(101), public.workspace_today(pg_temp.u(101)) - 30, public.workspace_today(pg_temp.u(101)) + 30)) || ' ' || (select (sum(c.amount_minor) > 0)::text from public.counter_tenders c where c.given_back_at is not null),
  (select sum(r.total_minor)::text from public.counter_receipts r where r.state = 'finalized') || ' true',
  'the returns count the issued receipts alone, nothing of a draft that ended');

select * from finish();
rollback;
