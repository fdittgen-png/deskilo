-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An item made of others where its sale could go wrong unseen: a sale handed over by a till that was offline, a component
-- whose unit lost its conversion, a variant with a composition of its own, and the margin. Rolled back.
begin;
select plan(47);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, h = pg_exception_hint;
    perform set_config('r.hint', coalesce(h, ''), false);
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '') || ' (' || sqlerrm || ')';
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.place(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and (code = p_code or kind = p_code)
   order by (code = p_code) desc, created_datetime limit 1
$f$;
-- every balance of the business's own places that is not zero, item by item and lot by lot: an item made of others stands
-- here as soon as it is moved itself
create or replace function pg_temp.shelf() returns text language sql as $f$
  select coalesce(string_agg(s.name || coalesce(' ' || x.canonical, '') || coalesce(' ' || l.lot_code, '') || ' ' || trim_scale(b.quantity)::text, ', '
                             order by s.id, x.canonical collate "C" nulls first, l.lot_code collate "C"), 'nothing')
    from public.stock_balances b
    join public.services s on s.id = b.item_id
    join public.stock_locations p on p.id = b.location_id
    join public.stock_location_kinds k on k.key = p.kind and not k.virtual
    left join public.stock_lots l on l.id = b.lot_id
    left join public.item_variants x on x.id = b.variant_id
   where b.workspace_id = pg_temp.u(101) and b.quantity <> 0
$f$;
create or replace function pg_temp.today() returns date language sql stable security definer as $f$
  select public.workspace_today(pg_temp.u(101))
$f$;
-- revision p_rev of what an item, or its variant, is made of, valid from a day: p_parts holds item, quantity, unit and waste
create or replace function pg_temp.made_of(p_id int, p_item int, p_rev int, p_from date, p_parts jsonb, p_variant int default null) returns void language sql as $f$
  insert into public.item_compositions (id, workspace_id, item_id, variant_id, revision, valid_from)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_item), case when p_variant is not null then pg_temp.u(p_variant) end, p_rev, p_from);
  insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, component_variant_id, quantity, unit, waste_percent)
  select pg_temp.u(101), pg_temp.u(p_id), (x.o - 1)::int, pg_temp.u((x.e ->> 0)::int), null, (x.e ->> 1)::numeric, x.e ->> 2, (x.e ->> 3)::numeric
    from jsonb_array_elements(p_parts) with ordinality x (e, o);
$f$;
-- goods received at MAIN, in a lot of a known cost when p_lot names one
create or replace function pg_temp.receive(p_req int, p_item int, p_qty text, p_lot text default null, p_expires date default null, p_cost int default 1000) returns text language sql as $f$
  select left(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(p_req),
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', p_qty, 'from', pg_temp.place('supplier'), 'to', pg_temp.place('MAIN'),
      'new_lot', case when p_lot is not null then jsonb_strip_nulls(jsonb_build_object('code', p_lot, 'total_cost_minor', p_cost, 'expires_on', p_expires)) end))))), 60)
$f$;
-- one sale of the till's offline queue, written as the app writes it: p_after is the time since the midnight on which the
-- compositions of this file change, in the time of the business
create or replace function pg_temp.osale(p_seq int, p_after interval, p_item int, p_qty int) returns jsonb language sql as $f$
  select jsonb_build_object('seq', p_seq, 'request_id', pg_temp.u(7000 + p_seq), 'occurred_at', current_setting('t.midnight')::timestamptz + p_after,
    'cash_given_minor', s.price_cents * p_qty, 'change_minor', 0, 'body', jsonb_build_object('lines', jsonb_build_array(jsonb_build_object(
      'item_id', s.id, 'quantity', p_qty::text, 'unit_price', (s.price_cents / 100.0)::numeric(12, 2)::text))))
    from public.services s where s.id = pg_temp.u(p_item)
$f$;
-- the till hands its queue over: per sale its number, state and reason, and 'again' when it was answered from the first time
create or replace function pg_temp.handover(p_sales jsonb[]) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(pg_temp.u(1), format('select public.counter_offline_sync_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), current_setting('t.session'),
    current_setting('t.midnight')::timestamptz - interval '3 hours', to_jsonb(p_sales)));
  if v not like '{%' then return v; end if;
  return (select string_agg(concat_ws(' ', x ->> 'seq', x ->> 'state', x ->> 'reason', case when (x ->> 'replayed')::boolean then 'again' end), ', ' order by o)
            from jsonb_array_elements(v::jsonb -> 'results') with ordinality r (x, o));
end $f$;
-- what the sale of this number of the queue moved: item, quantity and composition, movement by movement
create or replace function pg_temp.moved(p_seq int) returns text language sql as $f$
  select coalesce(string_agg(s.name || ' ' || trim_scale(m.quantity) || ' ' || coalesce(right(m.composition_id::text, 3), 'itself'), ', ' order by s.id, m.part), 'nothing')
    from public.counter_offline_sales o
    join public.stock_movements m on m.counter_receipt_id = o.receipt_id
    join public.services s on s.id = m.item_id
   where o.request_id = pg_temp.u(7000 + p_seq)
$f$;
-- a sale at the till now, paid in cash: the receipt's id, or what refused it with the name in the hint
create or replace function pg_temp.sale(p_req int, p_item int, p_qty text) returns text language plpgsql as $f$
declare v_draft text; v_out text;
begin
  v_draft := pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    jsonb_build_object('source_ref', 'k-' || p_req, 'till_id', (select till_id from public.counter_till_sessions where id = current_setting('t.session')::uuid),
      'lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', p_qty, 'supply', 'goods')))));
  if v_draft not like '{%' then return 'draft ' || v_draft; end if;
  v_out := pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req + 1),
    v_draft::jsonb ->> 'receipt_id', (v_draft::jsonb ->> 'revision')::int, format('[{"kind": "cash", "amount_minor": %s}]', v_draft::jsonb #>> '{totals,gross_minor}')));
  if v_out not like '{%' then return split_part(v_out, ' (', 1) || ' ' || current_setting('r.hint'); end if;
  return v_draft::jsonb ->> 'receipt_id';
end
$f$;
-- a quantity charged to a member and agreed to by them: ok, or the refusal's code and the component it names
create or replace function pg_temp.charge(p_item int, p_qty int) returns text language plpgsql as $f$
declare v text; v_id text;
begin
  v := pg_temp.run_as(pg_temp.u(1), format('select public.record_service_charge(%L, %L, %L, %s, %L)::text', pg_temp.u(101), pg_temp.u(203), pg_temp.u(p_item), p_qty, to_char(pg_temp.today(), 'YYYY-MM')));
  if v like 'ERR%' then return 'charge ' || v; end if;
  v_id := v;
  v := pg_temp.run_as(pg_temp.u(3), format('select public.respond_to_event(%L, true)::text', v));
  if v like 'ERR%' then return trim(split_part(v, ' ', 2) || ' ' || current_setting('r.hint')); end if;
  return (select case status when 'confirmed' then 'ok' else status end from public.events where id = v_id::uuid);
end
$f$;
-- one goods line of a document at 10 a piece, net; with p_variant that variant of the item
create or replace function pg_temp.goods(p_item int, p_qty text, p_variant int default null) returns jsonb language sql as $f$
  select jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('description', 'Goods', 'quantity', p_qty, 'unit_price', '10', 'basis', 'net', 'supply', 'goods',
    'item_id', pg_temp.u(p_item), 'variant_id', case when p_variant is not null then pg_temp.u(p_variant) end, 'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))))
$f$;
-- an invoice of one goods line, issued: its id, or what refused it with the hint
create or replace function pg_temp.invoice(p_req int, p_item int, p_qty text, p_variant int default null) returns text language plpgsql as $f$
declare v_draft text; v_out text;
begin
  v_draft := pg_temp.run_as(pg_temp.u(1), format($q$select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '', '', %L)::text$q$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.today() + 30, pg_temp.goods(p_item, p_qty, p_variant)));
  if v_draft not like '{%' then return 'draft ' || v_draft; end if;
  v_out := pg_temp.run_as(pg_temp.u(1), format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text', pg_temp.u(101), v_draft::jsonb ->> 'draft_id', pg_temp.u(p_req)));
  if v_out not like '{%' then return split_part(v_out, ' (', 1) || ' ' || current_setting('r.hint'); end if;
  return v_out::jsonb ->> 'invoice_id';
end $f$;
create or replace function pg_temp.id(p_key text) returns uuid language sql stable as $f$
  select case when current_setting(p_key, true) ~ '^[0-9a-f-]{36}$' then current_setting(p_key, true)::uuid end
$f$;
-- a quote of one goods line, sent and accepted: its id
create or replace function pg_temp.accepted(p_item int, p_qty text, p_variant int default null) returns text language plpgsql as $f$
declare v_q uuid; v text;
begin
  v := pg_temp.run_as(pg_temp.u(1), format($s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', 'Goods', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.goods(p_item, p_qty, p_variant)));
  if v not like '{%' then return v; end if;
  v_q := (v::jsonb ->> 'quote_id')::uuid;
  perform pg_temp.run_as(pg_temp.u(1), format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), v_q,
    (select draft_version from public.customer_quote_revisions where quote_id = v_q and revision = 1)));
  perform pg_temp.run_as(pg_temp.u(1), format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q, pg_temp.today()));
  return v_q;
end $f$;
-- a delivery of a quantity of the document's first line: ok and what is left of it, or the refusal and its hint
create or replace function pg_temp.deliver(p_kind text, p_source uuid, p_qty text, p_req int, p_picks jsonb default null) returns text language plpgsql as $f$
declare v text; v_line text;
begin
  v_line := case p_kind when 'invoice' then (select lines -> 0 #>> '{commercial,line_id}' from public.invoices where id = p_source)
    else (select lines -> 0 ->> 'line_id' from public.customer_quote_revisions where quote_id = p_source limit 1) end;
  v := pg_temp.run_as(pg_temp.u(1), format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), p_kind, p_source,
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('line_id', v_line, 'quantity', p_qty, 'picks', p_picks))), pg_temp.u(p_req)));
  if v not like '{%' then return replace(split_part(v, ' (', 1), coalesce(v_line, '-'), 'LINE') || ' ' || current_setting('r.hint'); end if;
  return 'ok ' || (v::jsonb #>> '{lines,0,left}');
end $f$;
-- what a quote earns: net, cost, contribution and whether that is all of it
create or replace function pg_temp.earns(p_quote uuid) returns text language sql as $f$
  select concat_ws(' ', 'net ' || (x ->> 'net_cents'), 'cost ' || (x ->> 'cost_cents'), 'earns ' || coalesce(x ->> 'contribution_cents', 'unknown'),
                   case when (x ->> 'complete')::boolean then 'complete' else 'open' end)
    from (select pg_temp.run_as(pg_temp.u(1), format('select public.sales_contribution_v1(%L, ''quote'', %L)::text', pg_temp.u(101), p_quote))::jsonb as x) r
$f$;
-- an accepted quote turned into its invoice, whose goods leave with it when deliveries are off: ok, or what refused it
create or replace function pg_temp.convert(p_quote uuid, p_req int) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(pg_temp.u(1), format('select public.prepare_quote_conversion_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_quote, pg_temp.today(), pg_temp.today() + 30));
  if v not like '{%' then return v; end if;
  v := pg_temp.run_as(pg_temp.u(1), format('select public.convert_customer_quote_v1(%L, %L, %s, %L)::text', pg_temp.u(101), p_quote, v::jsonb ->> 'draft_revision', pg_temp.u(p_req)));
  return case when v like '{%' then 'ok' else v end;
end $f$;
-- a bill of one item, approved: the quantity in the unit it was bought in, for a price without tax
create or replace function pg_temp.bought(p_req int, p_item int, p_qty numeric, p_unit text, p_cents int, p_on date default pg_temp.today()) returns text language plpgsql as $f$
declare v text; v_id uuid;
begin
  v := pg_temp.run_as(pg_temp.u(1), format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.u(401), 'original_reference', 'B-' || p_req, 'original_date', p_on, 'received_on', p_on,
      'payer_kind', 'unpaid', 'lines', jsonb_build_array(jsonb_build_object('description', 'Goods', 'gross_cents', p_cents, 'net_cents', p_cents, 'tax_cents', 0,
        'service_id', pg_temp.u(p_item), 'quantity', p_qty, 'unit', p_unit)))));
  if v not like '{%' then return v; end if;
  v_id := (v::jsonb ->> 'purchase_id')::uuid;
  v := pg_temp.run_as(pg_temp.u(1), format('select public.submit_purchase_v1(%L, %L, 1, %L)::text', pg_temp.u(101), v_id, pg_temp.u(p_req + 100)));
  if v not like '{%' then return v; end if;
  if (select state from public.purchase_documents where id = v_id) <> 'approved' then
    v := pg_temp.run_as(pg_temp.u(2), format('select public.decide_purchase_v1(%L, %L, %s, true, '''', %L)::text', pg_temp.u(101), v_id,
      (select revision from public.purchase_documents where id = v_id), pg_temp.u(p_req + 200)));
  end if;
  return (select state from public.purchase_documents where id = v_id) || case when v like '{%' then '' else ' ' || v end;
end $f$;
-- what the item figures of this month say of an item: units, revenue, cost and margin
create or replace function pg_temp.figures(p_item int) returns text language sql as $f$
  select coalesce((select concat_ws(' ', 'units ' || trim_scale((x ->> 'units')::numeric), 'net ' || (x ->> 'revenue_minor'), 'cost ' || coalesce(x ->> 'cost_minor', 'unknown'),
                                    'margin ' || coalesce(x ->> 'margin_minor', 'unknown'))
                     from jsonb_array_elements(case when k like '{%' then k::jsonb #> '{products,rows}' else '[]' end) x where x ->> 'item_id' = pg_temp.u(p_item)::text), left(k, 200))
    from (select pg_temp.run_as(pg_temp.u(1), format('select public.kpi_item_margins(%L, %L, %L)::text', pg_temp.u(101), to_char(pg_temp.today(), 'YYYY-MM'), to_char(pg_temp.today(), 'YYYY-MM'))) as k) r
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'composed-919-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Composed proofs', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "billingCustomers": true, "services": true, "stockManagement": true, "stockLots": true, "stockReturns": true, "stockRecipes": true, "stockTags": true, "stockTakeOut": true, "stockCounts": true, "stockReceiving": true, "purchaseAnalytics": true, "moneyTab": true, "invoiceCreditNotes": true, "salesOrders": true, "purchases": true, "purchaseOrders": true, "counterReceipts": true, "counterTillSessions": true, "counterOfflineCash": true, "unitsOfMeasure": true}',
   '{"admin": ["manageStock", "approveExpenses"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'), (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR',
       legal_id = '12345678900012' where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, group_key) values
  (pg_temp.u(801), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01', 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb), ('workspace', pg_temp.u(101), 'counter.offline_max_minutes', '2880'::jsonb);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Dish', 900, true, 'piece', 'none', true),
  (pg_temp.u(302), pg_temp.u(101), 'Milk', 100, true, 'kg', 'none', true),
  (pg_temp.u(303), pg_temp.u(101), 'Bean', 100, true, 'piece', 'lot', true),
  (pg_temp.u(304), pg_temp.u(101), 'Cup', 400, true, 'piece', 'none', true),
  (pg_temp.u(305), pg_temp.u(101), 'Mug', 500, true, 'piece', 'none', true),
  (pg_temp.u(306), pg_temp.u(101), 'Napkin', 50, true, 'piece', 'none', true),
  (pg_temp.u(307), pg_temp.u(101), 'Lunch', 1500, true, 'piece', 'none', true),
  (pg_temp.u(308), pg_temp.u(101), 'Bowl', 700, true, 'piece', 'none', true);
-- the compositions change at the midnight two days ago; the till was opened the day before and lost its connection three
-- hours before that midnight
do $d$
declare v_till text; v_session text;
begin
  perform set_config('t.midnight', ((pg_temp.today() - 2)::timestamp at time zone 'Europe/Paris')::text, false);
  v_till := pg_temp.run_as(pg_temp.u(1), format('select (public.counter_till_save_v1(%L, %L, null, ''Till 1'', null, true)::jsonb ->> ''till_id'')', pg_temp.u(101), pg_temp.u(6001)));
  v_session := pg_temp.run_as(pg_temp.u(1), format('select (public.counter_session_open_v1(%L, %L, %L, 10000, null)::jsonb ->> ''session_id'')', pg_temp.u(101), pg_temp.u(6002), v_till));
  perform set_config('t.session', v_session, false);
  update public.counter_till_sessions set opened_at = current_setting('t.midnight')::timestamptz - interval '1 day' where workspace_id = pg_temp.u(101);
end $d$;
select is(concat_ws(' ', left(pg_temp.receive(901, 302, '10'), 1), left(pg_temp.receive(902, 303, '10', 'F2', pg_temp.today() + 60), 1),
    left(pg_temp.receive(903, 303, '3', 'F1', pg_temp.today() + 30), 1), left(pg_temp.receive(904, 304, '10'), 1), left(pg_temp.receive(905, 305, '5'), 1),
    left(pg_temp.receive(906, 306, '1'), 1)) || '|' || pg_temp.shelf(),
  '{ { { { { {|Milk 10, Bean F1 3, Bean F2 10, Cup 10, Mug 5, Napkin 1', 'fixture: milk, two lots of beans, cups, mugs and a napkin are received');
select pg_temp.made_of(701, 301, 1, pg_temp.today() - 20, '[[302, 0.2, "kg", 10], [303, 2, "piece", 0]]');
select pg_temp.made_of(702, 301, 2, pg_temp.today() - 2, '[[304, 1, "piece", 0]]');
select pg_temp.made_of(703, 305, 1, pg_temp.today() - 2, '[[304, 1, "piece", 0]]');
select pg_temp.made_of(704, 307, 1, pg_temp.today() - 20, '[[302, 0.5, "kg", 0], [303, 3, "piece", 0], [306, 2, "piece", 0]]');

-- ── 1. a sale made offline and handed over later ──
-- Two dishes sold an hour before the midnight on which the dish changed, one sold half an hour after it, in one handover.
-- The second is still the day before in UTC: only the day of the business tells them apart.
select is(pg_temp.handover(array[pg_temp.osale(1, '-1 hour', 301, 2), pg_temp.osale(2, '30 minutes', 301, 1)]), '1 accepted, 2 accepted', 'the till hands over a dish sold before its composition changed and one sold after');
select is(pg_temp.shelf(), 'Milk 9.56, Bean F2 9, Cup 9, Mug 5, Napkin 1',
  'the first two take the milk and beans they were made of that day, the third the cup of the new day; the dish itself never moves');
select is(pg_temp.moved(1) || '|' || pg_temp.moved(2), 'Milk 0.44 701, Bean 3 701, Bean 1 701|Cup 1 702', 'each movement names the composition of the day of its sale');
-- The same handover once more, as after a lost answer: the same receipts, and no gram less on the shelf.
select is(pg_temp.handover(array[pg_temp.osale(1, '-1 hour', 301, 2), pg_temp.osale(2, '30 minutes', 301, 1)]) || '|' || pg_temp.shelf(),
  '1 accepted again, 2 accepted again|Milk 9.56, Bean F2 9, Cup 9, Mug 5, Napkin 1', 'the same handover sent twice moves the stock once');

-- A mug was sold as a mug an hour before it was first made of others: the mugs leave, no cup does.
select is(pg_temp.handover(array[pg_temp.osale(3, '-1 hour', 305, 2)]) || '|' || pg_temp.shelf(), '3 accepted|Milk 9.56, Bean F2 9, Cup 9, Mug 3, Napkin 1',
  'an item composed only after its offline sale leaves itself, as it was sold');
select is(pg_temp.moved(3), 'Mug 2 itself', 'and its movement names no composition');
select is(pg_temp.handover(array[pg_temp.osale(4, '30 minutes', 305, 1)]) || '|' || pg_temp.shelf(), '4 accepted|Milk 9.56, Bean F2 9, Cup 8, Mug 3, Napkin 1',
  'one sold half an hour after that midnight takes a cup, though mugs are still there');

-- Two napkins sold with one there, and a lunch that needs two: the plain item shows what the handover does with a shortage.
-- The lunch has all its milk and beans, which come before the napkins: they would be gone if it left halfway.
select is(pg_temp.handover(array[pg_temp.osale(5, '-1 hour', 306, 2), pg_temp.osale(6, '-1 hour', 307, 1), pg_temp.osale(7, '-1 hour', 301, 1)]),
  '5 refused refused:DKG03, 6 refused refused:DKG03, 7 accepted', 'a short component refuses its sale as a short plain item does; the next sale goes on');
select is(pg_temp.shelf(), 'Milk 9.34, Bean F2 7, Cup 8, Mug 3, Napkin 1', 'only the dish after them took its milk and beans: of the refused lunch nothing left halfway');
select is(pg_temp.moved(5) || '|' || pg_temp.moved(6), 'nothing|nothing', 'and neither refused sale wrote a movement');
-- The missing napkins arrive and the queue is sent again: a refusal stays the answer, for the plain item and for the lunch.
select is(left(pg_temp.receive(907, 306, '9'), 1) || '|' || pg_temp.handover(array[pg_temp.osale(5, '-1 hour', 306, 2), pg_temp.osale(6, '-1 hour', 307, 1), pg_temp.osale(7, '-1 hour', 301, 1)])
    || '|' || pg_temp.shelf(),
  '{|5 refused refused:DKG03 again, 6 refused refused:DKG03 again, 7 accepted again|Milk 9.34, Bean F2 7, Cup 8, Mug 3, Napkin 10',
  'sent again after the napkins came, both stay refused and nothing moves');
-- A business that sells below zero does so for a component too, and never for a lot.
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'stock.allow_negative', 'true'::jsonb);
select is(pg_temp.handover(array[pg_temp.osale(8, '-1 hour', 306, 11), pg_temp.osale(9, '-1 hour', 307, 1), pg_temp.osale(10, '-1 hour', 307, 2)]) || '|' || pg_temp.shelf(),
  '8 accepted, 9 accepted, 10 refused refused:DKG03|Milk 8.84, Bean F2 4, Cup 8, Mug 3, Napkin -3',
  'where stock may go below zero the napkins of a lunch do as napkins sold alone do, but beans in lots never');
-- The bowl is composed through the command, which wants none on hand; the bowls sold offline before that are still sent.
do $d$ begin
  perform set_config('r.bowl', pg_temp.run_as(pg_temp.u(1), format('select public.save_item_composition_v1(%L, %L, null, 0, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(308), pg_temp.u(981),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(304), 'quantity', '1', 'unit', 'piece', 'waste_percent', '0')))), false);
end $d$;
select is(left(current_setting('r.bowl'), 1) || ' ' || pg_temp.handover(array[pg_temp.osale(11, '-1 hour', 308, 2)]) || '|' || pg_temp.shelf(), '{ 11 accepted|Milk 8.84, Bean F2 4, Cup 8, Mug 3, Napkin -3, Bowl -2',
  'bowls sold offline before the composition was saved leave as bowls, below zero as any item here: ' || current_setting('r.bowl'));
update public.setting_values set value = 'false'::jsonb where workspace_id = pg_temp.u(101) and key = 'stock.allow_negative';
select is(pg_temp.handover(array[pg_temp.osale(15, '-1 hour', 308, 1)]) || '|' || pg_temp.shelf(), '15 refused refused:DKG03|Milk 8.84, Bean F2 4, Cup 8, Mug 3, Napkin -3, Bowl -2',
  'where stock may not go below zero such a bowl is refused as any item that is not there, and no cup is taken for it');

-- ── 2. a component whose unit lost its conversion ──
-- A soup takes 200 g of milk, which is kept in kilograms, and a menu takes a soup. While a gram is a thousandth of a
-- kilogram both sell; then the business deletes that conversion through the command of the units.
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(309), pg_temp.u(101), 'Soup', 600, true, 'piece', 'none', true),
  (pg_temp.u(310), pg_temp.u(101), 'Menu', 1200, true, 'piece', 'none', true);
select pg_temp.made_of(705, 309, 1, pg_temp.today() - 20, '[[304, 1, "piece", 0], [302, 200, "g", 0]]');
select pg_temp.made_of(706, 310, 1, pg_temp.today() - 20, '[[309, 1, "piece", 0]]');
do $d$ begin
  perform set_config('r.soup', pg_temp.sale(1001, 309, '1'), false);
  perform set_config('r.inv', pg_temp.invoice(1003, 309, '1'), false);
end $d$;
select is(pg_temp.shelf(), 'Milk 8.44, Bean F2 4, Cup 6, Mug 3, Napkin -3, Bowl -2', 'two soups, one at the till and one invoiced, take 200 g of milk and a cup each: '
  || current_setting('r.soup') || ' ' || current_setting('r.inv'));
-- An invoice whose goods leave with their delivery is issued while the conversion still stands.
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
do $d$ begin
  perform set_config('r.later', pg_temp.invoice(1005, 309, '1'), false);
  perform set_config('r.menu', pg_temp.accepted(310, '1'), false);
  perform set_config('r.gone', pg_temp.run_as(pg_temp.u(1), format('select public.unit_conversion_delete_v1(%L, %L, ''g'', ''kg'')::text', pg_temp.u(101), pg_temp.u(1007))), false);
end $d$;
select matches(current_setting('r.gone'), '^\{', 'the business deletes the conversion of grams and kilograms');
select is(pg_temp.deliver('invoice', pg_temp.id('r.later'), '1', 1008) || '|' || pg_temp.deliver('quote', pg_temp.id('r.menu'), '1', 1009), 'ERR DKG02 Milk|ERR DKG02 Milk',
  'neither the soup of the invoice nor the menu of the quote is delivered: the milk is named, over both levels');
update public.workspaces set feature_flags = feature_flags - 'goodsDelivery' where id = pg_temp.u(101);
select is(pg_temp.sale(1011, 309, '1') || '|' || pg_temp.sale(1013, 310, '1'), 'ERR DKG02 Milk|ERR DKG02 Milk', 'the till refuses both, and names the milk');
select is(pg_temp.invoice(1015, 309, '1') || '|' || pg_temp.invoice(1016, 310, '1'), 'ERR DKI01 line_1_unit Milk|ERR DKI01 line_1_unit Milk',
  'an invoice is refused at the unit of its line, and names the milk');
select is(pg_temp.charge(309, 1), 'DKG02 Milk', 'so is a charge');
update public.events set status = 'rejected' where workspace_id = pg_temp.u(101) and type = 'service_charge' and status <> 'confirmed';
select is(pg_temp.handover(array[pg_temp.osale(12, '-1 hour', 309, 1)]), '12 refused refused:DKG02', 'and a soup sold offline before that');
select is(pg_temp.shelf(), 'Milk 8.44, Bean F2 4, Cup 6, Mug 3, Napkin -3, Bowl -2', 'nothing moved, not even the cup, which has its unit');
select is((select count(*) from public.counter_receipts where workspace_id = pg_temp.u(101) and source_ref in ('k-1011', 'k-1013') and (state <> 'draft' or number is not null))
    + (select count(*) from public.invoices i where i.workspace_id = pg_temp.u(101) and i.id not in (pg_temp.id('r.inv'), pg_temp.id('r.later')))
    + (select count(*) from public.goods_deliveries where workspace_id = pg_temp.u(101)), 0::bigint, 'and nothing was sold: no receipt, no invoice, no delivery');

-- ── 3. a variant with a composition of its own ──
-- A juice is a cup; its large variant is 0.1 kg of milk and a straw instead, its small one has no composition of its own.
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(311), pg_temp.u(101), 'Juice', 600, true, 'piece', 'none', true), (pg_temp.u(312), pg_temp.u(101), 'Tea', 600, true, 'piece', 'none', true),
  (pg_temp.u(327), pg_temp.u(101), 'Straw', 10, true, 'piece', 'none', true);
do $d$ begin perform pg_temp.receive(908, 327, '3'); end $d$;
insert into public.item_variants (id, workspace_id, item_id, canonical) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(311), 'size:l'), (pg_temp.u(602), pg_temp.u(101), pg_temp.u(311), 'size:s'), (pg_temp.u(603), pg_temp.u(101), pg_temp.u(312), 'size:l');
select pg_temp.made_of(711, 311, 1, pg_temp.today() - 20, '[[304, 1, "piece", 0]]');
select pg_temp.made_of(712, 311, 1, pg_temp.today() - 20, '[[302, 0.1, "kg", 0], [327, 1, "piece", 0]]', 601);
select is((select string_agg(distinct right(x ->> 'item_id', 3), ',') from jsonb_array_elements(pg_temp.run_as(pg_temp.u(1), format('select public.stock_never_moved_v1(%L)::text', pg_temp.u(101)))::jsonb) x
            where right(x ->> 'item_id', 3) in ('311', '312')), '312', 'the opening stock asks for the tea that never moved, not for the juice, which has no stock of its own');
do $d$ begin perform set_config('r.v', pg_temp.invoice(1101, 311, '1', 601), false); end $d$;
select is(pg_temp.shelf(), 'Milk 8.34, Bean F2 4, Cup 6, Mug 3, Napkin -3, Bowl -2, Straw 2', 'an invoice of the large juice takes its milk and straw, not the cup of the juice: ' || current_setting('r.v'));
do $d$ begin perform set_config('r.v', pg_temp.invoice(1102, 311, '1', 602), false); end $d$;
select is(pg_temp.shelf(), 'Milk 8.34, Bean F2 4, Cup 5, Mug 3, Napkin -3, Bowl -2, Straw 2', 'the small one, without a composition of its own, takes the cup: ' || current_setting('r.v'));
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
do $d$ begin
  perform set_config('r.v', pg_temp.invoice(1103, 311, '1', 601), false);
  perform set_config('r.w', pg_temp.accepted(311, '1', 601), false);
end $d$;
select is(pg_temp.deliver('invoice', pg_temp.id('r.v'), '1', 1104) || '|' || pg_temp.shelf(), 'ok 0|Milk 8.24, Bean F2 4, Cup 5, Mug 3, Napkin -3, Bowl -2, Straw 1',
  'the delivery of an invoiced large juice takes its milk and straw: ' || current_setting('r.v'));
select is(pg_temp.deliver('quote', pg_temp.id('r.w'), '1', 1105) || '|' || pg_temp.shelf(), 'ok 0|Milk 8.14, Bean F2 4, Cup 5, Mug 3, Napkin -3, Bowl -2',
  'and so does the delivery of a quoted one: ' || current_setting('r.w'));
update public.workspaces set feature_flags = feature_flags - 'goodsDelivery' where id = pg_temp.u(101);
select is((select string_agg(distinct right(composition_id::text, 3), ',') from public.stock_movements where workspace_id = pg_temp.u(101) and item_id = pg_temp.u(327) and composition_id is not null and reason = 'sale'), '712', 'each of these straws left under the composition of the variant');
-- A charge has no field for a variant: an item sold in variants is refused, as a plain one is, and nothing moves.
select is(pg_temp.charge(311, 1) || '|' || pg_temp.shelf(), 'DKG12|Milk 8.14, Bean F2 4, Cup 5, Mug 3, Napkin -3, Bowl -2', 'a charge cannot say which juice: it is refused and nothing moves');
update public.events set status = 'rejected' where workspace_id = pg_temp.u(101) and type = 'service_charge' and status <> 'confirmed';
-- The queue of a till that was offline names none either: a plain item in variants and a composed one are both refused.
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values (pg_temp.u(328), pg_temp.u(101), 'Shirt', 600, true, 'piece', 'none', true);
insert into public.item_variants (id, workspace_id, item_id, canonical) values (pg_temp.u(604), pg_temp.u(101), pg_temp.u(328), 'size:l');
select is(pg_temp.handover(array[pg_temp.osale(13, '-1 hour', 328, 1), pg_temp.osale(14, '-1 hour', 311, 1)]) || '|' || pg_temp.shelf(),
  '13 refused refused:DKG12, 14 refused refused:DKG12|Milk 8.14, Bean F2 4, Cup 5, Mug 3, Napkin -3, Bowl -2', 'a shirt and a juice sold offline without their size are refused, and no component is guessed');
-- Once its variant is no longer sold the item is charged as itself, by its own composition and never the variant's.
select pg_temp.made_of(713, 312, 1, pg_temp.today() - 20, '[[304, 1, "piece", 0]]');
select pg_temp.made_of(714, 312, 1, pg_temp.today() - 20, '[[302, 0.1, "kg", 0]]', 603);
update public.item_variants set active = false where id = pg_temp.u(603);
select is(pg_temp.charge(312, 1) || '|' || pg_temp.shelf(), 'ok|Milk 8.14, Bean F2 4, Cup 4, Mug 3, Napkin -3, Bowl -2', 'a charge of a tea whose variant is retired takes the cup of the tea');

-- ── 4. the margin when the cost of the components is known ──
-- A cake is half a kilo of flour and three eggs. Its flour cost 50 a kilo, two of its eggs 50 each and the others 30. A pie
-- is an egg and a sugar, and only the first sugar came with its cost.
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(313), pg_temp.u(101), 'Cake', 1200, true, 'piece', 'none', true), (pg_temp.u(314), pg_temp.u(101), 'Pie', 1200, true, 'piece', 'none', true),
  (pg_temp.u(321), pg_temp.u(101), 'Flour', 100, true, 'kg', 'lot', true), (pg_temp.u(322), pg_temp.u(101), 'Egg', 60, true, 'piece', 'lot', true),
  (pg_temp.u(323), pg_temp.u(101), 'Sugar', 60, true, 'piece', 'lot', true);
select pg_temp.made_of(721, 313, 1, pg_temp.today() - 20, '[[321, 0.5, "kg", 0], [322, 3, "piece", 0]]');
select pg_temp.made_of(722, 314, 1, pg_temp.today() - 20, '[[322, 1, "piece", 0], [323, 1, "piece", 0]]');
do $d$ begin
  perform pg_temp.receive(911, 321, '10', 'FL', pg_temp.today() + 60, 500);
  perform pg_temp.receive(912, 322, '2', 'E1', pg_temp.today() + 10, 100);
  perform pg_temp.receive(913, 322, '20', 'E2', pg_temp.today() + 20, 600);
  perform pg_temp.receive(914, 323, '1', 'S1', pg_temp.today() + 10, 40);
  -- goods that were already on the shelf: what they cost nobody knows any more
  perform pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''opening'')::text', pg_temp.u(101), pg_temp.u(915),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(323), 'quantity', '5', 'from', pg_temp.place('opening'), 'to', pg_temp.place('MAIN'),
      'new_lot', jsonb_build_object('code', 'S2', 'cost_state', 'unknown', 'expires_on', pg_temp.today() + 20)))));
end $d$;
select is((select string_agg(lot_code || ' ' || cost_state, ', ' order by lot_code collate "C") from public.stock_lots where item_id in (pg_temp.u(321), pg_temp.u(322), pg_temp.u(323))),
  'E1 known, E2 known, FL known, S1 known, S2 unknown', 'fixture: every lot but the second sugar has its cost');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
do $d$ begin
  perform set_config('r.cake', pg_temp.accepted(313, '2'), false);
  perform set_config('r.pie', pg_temp.accepted(314, '2'), false);
  perform set_config('r.egg', pg_temp.accepted(322, '1'), false);
end $d$;
-- The first cake: 25 of flour, two eggs at 50 and one at 30. The second still has no cost, so the quote says none.
select is(pg_temp.deliver('quote', pg_temp.id('r.cake'), '1', 1201) || '|' || pg_temp.earns(pg_temp.id('r.cake')), 'ok 1|net 2000 cost 155 earns unknown open',
  'one of two cakes is gone: its cost is that of its flour and eggs, and the quote earns nothing certain yet');
select is(pg_temp.deliver('quote', pg_temp.id('r.cake'), '1', 1202) || '|' || pg_temp.earns(pg_temp.id('r.cake')), 'ok 0|net 2000 cost 270 earns 1730 complete',
  'both are gone: the margin is the price less the sum of the costs of what left, lot by lot');
select is(pg_temp.deliver('quote', pg_temp.id('r.pie'), '1', 1203) || '|' || pg_temp.earns(pg_temp.id('r.pie')), 'ok 1|net 2000 cost 70 earns unknown open', 'the first pie took the egg and the sugar that have a cost');
select is(pg_temp.deliver('quote', pg_temp.id('r.pie'), '1', 1204) || '|' || pg_temp.earns(pg_temp.id('r.pie')), 'ok 0|net 2000 cost 70 earns unknown open',
  'the second took a sugar without one: its known egg alone is not told as its cost, and the margin stays unknown');
select is(pg_temp.deliver('quote', pg_temp.id('r.egg'), '1', 1205) || '|' || pg_temp.earns(pg_temp.id('r.egg')), 'ok 0|net 1000 cost 30 earns 970 complete', 'an egg sold as itself is read by the same rule');
-- The same cake on an invoice made from its quote, whose goods leave with the invoice.
update public.workspaces set feature_flags = feature_flags - 'goodsDelivery' where id = pg_temp.u(101);
do $d$ begin perform set_config('r.cake', pg_temp.accepted(313, '2'), false); end $d$;
select is(pg_temp.convert(pg_temp.id('r.cake'), 1206) || '|' || pg_temp.earns(pg_temp.id('r.cake')), 'ok|net 2000 cost 230 earns 1770 complete', 'on an invoice the cost is that of what left with it: a kilo of flour and six eggs at 30');

-- The item figures cost a charged item by what was paid for it on the bills. A tart was once bought ready made at 10 and
-- sold as itself; since today it is baked here, from butter bought by the gram and plums. A crumble was bought at 10 too,
-- but the oats it is made of now never were.
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values (pg_temp.u(401), pg_temp.u(101), 'S-1', 'Kitchen Co', 'active');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(315), pg_temp.u(101), 'Tart', 1200, true, 'piece', 'none', true), (pg_temp.u(324), pg_temp.u(101), 'Butter', 60, true, 'kg', 'none', true),
  (pg_temp.u(325), pg_temp.u(101), 'Plum', 60, true, 'piece', 'none', true), (pg_temp.u(316), pg_temp.u(101), 'Crumble', 1200, true, 'piece', 'none', true),
  (pg_temp.u(326), pg_temp.u(101), 'Oat', 60, true, 'piece', 'none', true);
do $d$ begin
  perform pg_temp.run_as(pg_temp.u(1), format('select public.unit_conversion_save_v1(%L, %L, ''{"from_unit": "kg", "to_unit": "g", "factor_num": "1000", "factor_den": "1"}''::jsonb)::text', pg_temp.u(101), pg_temp.u(1207)));
  perform set_config('r.bills', concat_ws(' ', pg_temp.bought(2001, 315, 10, 'piece', 100), pg_temp.bought(2002, 324, 2000, 'g', 1600), pg_temp.bought(2003, 325, 10, 'piece', 300),
    pg_temp.bought(2004, 316, 10, 'piece', 100)), false);
  perform pg_temp.receive(921, 315, '1');
  perform pg_temp.receive(922, 324, '10');
  perform pg_temp.receive(923, 325, '20');
  perform pg_temp.receive(924, 326, '20');
end $d$;
select is(current_setting('r.bills'), 'approved approved approved approved', 'fixture: the bills of tarts, butter, plums and crumbles are approved');
select is(pg_temp.charge(315, 1) || '|' || pg_temp.figures(315), 'ok|units 1 net 1000 cost 10 margin 990', 'a tart bought ready made and charged costs what was paid for it');
do $d$ begin
  perform set_config('r.tart', pg_temp.run_as(pg_temp.u(1), format('select public.save_item_composition_v1(%L, %L, null, 0, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(315), pg_temp.u(982), jsonb_build_array(
    jsonb_build_object('item_id', pg_temp.u(324), 'quantity', '0.25', 'unit', 'kg', 'waste_percent', '0'), jsonb_build_object('item_id', pg_temp.u(325), 'quantity', '3', 'unit', 'piece', 'waste_percent', '0')))), false);
end $d$;
select pg_temp.made_of(724, 316, 1, pg_temp.today(), '[[325, 1, "piece", 0], [326, 1, "piece", 0]]');
select is(left(current_setting('r.tart'), 1) || ' ' || pg_temp.charge(315, 2) || '|' || pg_temp.figures(315), '{ ok|units 3 net 3000 cost 590 margin 2410',
  'two baked here cost their butter, 200 each, and their plums, 90 each, beside the one bought');
select is(pg_temp.charge(316, 1) || '|' || pg_temp.figures(316), 'ok|units 1 net 1000 cost unknown margin unknown', 'a crumble whose oats were never bought has no known margin, though crumbles once were');
-- Dearer butter was bought the day before: the average counts both bills, the last price only today's.
do $d$ begin perform set_config('r.bills', pg_temp.bought(2005, 324, 2000, 'g', 4000, pg_temp.today() - 1), false); end $d$;
select is(current_setting('r.bills') || '|' || pg_temp.figures(315), 'approved|units 3 net 3000 cost 890 margin 2110', 'by the average a tart takes butter at 1400 a kilo');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'purchase.item_cost_method', '"last"'::jsonb);
select is(pg_temp.figures(315), 'units 3 net 3000 cost 590 margin 2410', 'by the last price at 800');
update public.setting_values set value = '"average"'::jsonb where workspace_id = pg_temp.u(101) and key = 'purchase.item_cost_method';
-- Plums bought by the litre: nothing says how many plums a litre is, so nobody knows what one costs.
do $d$ begin perform set_config('r.bills', pg_temp.bought(2006, 325, 1, 'l', 50), false); end $d$;
select is(current_setting('r.bills') || '|' || pg_temp.figures(315), 'approved|units 3 net 3000 cost unknown margin unknown', 'a component bought in a unit that does not convert has no cost, and the tart no margin');

select * from finish();
rollback;
