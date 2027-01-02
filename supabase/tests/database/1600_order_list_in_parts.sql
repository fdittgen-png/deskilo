-- SPDX-License-Identifier: AGPL-3.0-or-later
-- utc-date-file: every row is dated by the database's own clock; a day is only compared with workspace_today()
--
-- The lists of the orders and of the quotes, read a page at a time (1600). A row says of each order of a mixed shop what the whole
-- document says: its state, its amount, what is delivered and left, whether that is late, and its payment. The pages put together are
-- the whole list, by every column and both ways, also when a document is added between two of them. Filters, counts and totals are over
-- every document; an amount nobody knows is in no sum. A member without the right, another business and a wrong word get nothing. Rolled back.
begin;
select plan(31);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00160000' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$ select public.workspace_today(pg_temp.u(101)) $$;
-- one command as user n: its answer, or ERR with the state and the detail
create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when n is null then '{}' else json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text end, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  execute 'reset role';
  return btrim('ERR ' || sqlstate || ' ' || coalesce(d, '') || case when sqlstate like 'DK%' then '' else ' ' || sqlerrm end);
end $f$;
-- a step of the fixture that was refused stops the file with its reason
create function pg_temp.must(p_sql text, n int default 1) returns text language plpgsql as $f$
declare v text := pg_temp.as_user(n, p_sql);
begin
  if v like 'ERR%' then raise exception 'the fixture was refused: % by %', v, left(p_sql, 300); end if;
  return v;
end $f$;
create function pg_temp.loc(p_word text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and (code = p_word or kind = p_word) order by (code = p_word) desc, created_datetime limit 1
$f$;

-- ── a shop ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'inparts' || n || '@example.test', '', now(), now(), now() from generate_series(1, 5) n;
-- 1 the owner of business 101, 2 a coworker there without any right, 3 a member who buys, 5 an admin who issues; 4 the owner of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(100 + n), 'In parts ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 1 then 1 else 4 end),
       '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true, "goodsDelivery": true, "billingCustomers": true,
         "salesOrders": true, "invoiceCreditNotes": true, "stockReturns": true, "moneyTab": true, "invoiceSettlement": true, "quoteDeposits": true}',
       '{"admin": ["issueInvoices"], "member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'
  from generate_series(1, 2) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'), (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
update public.profiles set display_name = 'Zoé Martin', first_name = 'Zoé', last_name = 'Martin', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR' where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'A quarter', 25, 'S', true, true, '2000-01-01'), (pg_temp.u(302), pg_temp.u(102), 'A quarter', 25, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mug', 1000, true, 'piece', 'none', true), (pg_temp.u(402), pg_temp.u(101), 'Coffee', 2000, true, 'kg', 'none', true);
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

-- the documents of the fixture by a short name
create temp table doc (k text primary key, id uuid not null);
-- volatile, so that one step sees what the step beside it in the same statement made
create function pg_temp.d(p_k text) returns uuid language plpgsql volatile as $f$
declare v uuid := (select id from doc where k = p_k);
begin
  if v is null then raise exception 'the fixture has no %', p_k; end if;
  return v;
end $f$;
create function pg_temp.customer(p_k text, p_party jsonb, n int default 1, p_ws int default 101) returns void language sql as $f$
  insert into doc select p_k, pg_temp.must(format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(p_ws),
    p_party || '{"street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb), n)::uuid
$f$;
-- one line: pieces of mugs, kilograms of coffee, or work
create function pg_temp.line(p_what text, p_quantity text, p_more jsonb default '{}') returns jsonb language sql as $f$
  select jsonb_build_object('description', p_what, 'quantity', p_quantity, 'unit_price', '80', 'basis', 'net', 'base_quantity', '1')
         || case p_what when 'mug' then jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(401), 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'::jsonb)
                        when 'coffee' then jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(402), 'unit', '{"code": "kg", "label": "kg", "un_ece_code": "KGM"}'::jsonb)
                        else jsonb_build_object('supply', 'general', 'unit', '{"code": "hour", "label": "h", "un_ece_code": "HUR"}'::jsonb) end || p_more
$f$;
create function pg_temp.version(p_order uuid) returns int language sql as $f$
  select draft_version from public.customer_order_revisions where order_id = p_order order by revision desc limit 1
$f$;
-- an order of [p_buyer], wanted [p_wanted] days from today, left a draft or confirmed
create function pg_temp.sale(p_k text, p_buyer text, p_wanted int, p_lines jsonb, p_confirm boolean default true, p_header jsonb default null, n int default 1, p_ws int default 101)
returns void language plpgsql as $f$
declare v uuid;
begin
  v := pg_temp.must(format('select public.save_customer_order_draft_v1(%L, null, null, %L, %L, %L, '''', '''', %L::jsonb, %L::jsonb)::text', pg_temp.u(p_ws),
    case p_buyer when 'member' then pg_temp.u(203) else pg_temp.d(p_buyer) end, pg_temp.today() - 40, pg_temp.today() + p_wanted, p_lines, p_header), n)::jsonb ->> 'order_id';
  insert into doc values (p_k, v);
  if p_confirm then perform pg_temp.must(format('select public.confirm_customer_order_v1(%L, %L, 1, %s)::text', pg_temp.u(p_ws), v, pg_temp.version(v)), n); end if;
end $f$;
-- a part of line p_line of an order or a quote leaves
create function pg_temp.sends(p_k text, p_line int, p_quantity text, p_kind text default 'order') returns void language plpgsql as $f$
declare v_line text;
begin
  v_line := case p_kind when 'order' then (select lines -> p_line ->> 'line_id' from public.customer_order_revisions where order_id = pg_temp.d(p_k) and status = 'confirmed' and superseded_at is null)
                        else (select lines -> p_line ->> 'line_id' from public.customer_quote_revisions where quote_id = pg_temp.d(p_k) limit 1) end;
  perform pg_temp.must(format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, gen_random_uuid())::text', pg_temp.u(101), p_kind, pg_temp.d(p_k),
    jsonb_build_array(jsonb_build_object('line_id', v_line, 'quantity', p_quantity))));
end $f$;
-- pieces of an order that were delivered come back, to go again or for good
create function pg_temp.comes_back(p_k text, p_quantity text, p_again boolean) returns void language sql as $f$
  select pg_temp.must(format('select public.stock_return_v1(%L, gen_random_uuid(), gen_random_uuid(), ''customer'', %L)::text', pg_temp.u(101),
      jsonb_build_array(jsonb_build_object('return_line_id', gen_random_uuid(), 'source_movement_id', gm.movement_id, 'location', pg_temp.loc('MAIN'), 'quantity', p_quantity, 'again', p_again))))
    from public.goods_deliveries g join public.goods_delivery_lines l on l.delivery_id = g.id join public.goods_delivery_movements gm on gm.delivery_line_id = l.id
   where g.source_id = pg_temp.d(p_k) limit 1
$f$;
create function pg_temp.invoice(p_k text) returns void language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.must(format('select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 10)::text', pg_temp.u(101), pg_temp.d(p_k)));
  v := pg_temp.must(format('select public.invoice_customer_order_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(101), pg_temp.d(p_k), v ->> 'draft_revision'));
  insert into doc select 'invoice of ' || p_k, invoice_id from public.customer_order_invoicings where order_id = pg_temp.d(p_k);
end $f$;
create function pg_temp.pay(p_invoice text, p_cents int, p_resolution text default 'under_accepted', p_received int default null) returns void language plpgsql as $f$
declare v uuid; i public.invoices;
begin
  select * into i from public.invoices where id = pg_temp.d(p_invoice);
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
  values (i.workspace_id, i.member_id, 'credit', 'payment', coalesce(p_received, p_cents), 'Transfer', to_char(pg_temp.today(), 'YYYY-MM'), 'explicit') returning id into v;
  perform pg_temp.must(format('select public.match_invoice(%L, %L, %L, ''a note'', %s)::text', i.id, v, p_resolution, p_cents));
end $f$;
create function pg_temp.credit(p_k text, p_line int, p_quantity text) returns void language sql as $f$
  insert into doc select 'credit of ' || p_k, (pg_temp.must(format('select public.issue_invoice_credit_note_v1(%L, %L, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(101), i.id,
      jsonb_build_array(jsonb_build_object('line_id', i.lines -> p_line #>> '{commercial,line_id}', 'quantity', p_quantity))))::jsonb ->> 'invoice_id')::uuid
    from public.invoices i where i.id = pg_temp.d('invoice of ' || p_k)
$f$;
grant select, insert on doc to authenticated;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $fixture$
begin
  perform pg_temp.must(format('select public.stock_move_v1(%L, gen_random_uuid(), %L::jsonb, ''receipt'')::text', pg_temp.u(101),
    (select jsonb_agg(jsonb_build_object('item_id', pg_temp.u(i), 'quantity', '500', 'from', pg_temp.loc('supplier'), 'to', pg_temp.loc('MAIN'))) from unnest(array[401, 402]) i)));
  perform pg_temp.customer('lumi', '{"company": "Atelier Lumi"}'), pg_temp.customer('elan', '{"first_name": "Ana", "last_name": "Élan"}'), pg_temp.customer('bo', '{"company": "bo & fils"}');
  -- confirmed in the currency the business had before
  update public.workspaces set currency_code = 'USD' where id = pg_temp.u(101);
  perform pg_temp.sale('dollars', 'bo', 3, jsonb_build_array(pg_temp.line('work', '1')));
  update public.workspaces set currency_code = 'EUR' where id = pg_temp.u(101);
  -- open ones: complete, and with a price missing
  perform pg_temp.sale('draft', 'lumi', 5, jsonb_build_array(pg_temp.line('work', '2')), false);
  perform pg_temp.sale('unpriced', 'elan', 6, jsonb_build_array(pg_temp.line('work', '2') - 'unit_price'), false);
  -- nothing delivered: late, and in time; work alone is delivered by nothing
  perform pg_temp.sale('waits', 'lumi', -2, jsonb_build_array(pg_temp.line('mug', '6'), pg_temp.line('work', '1')));
  perform pg_temp.sale('in time', 'elan', 9, jsonb_build_array(pg_temp.line('mug', '3')));
  perform pg_temp.sale('work', 'bo', -3, jsonb_build_array(pg_temp.line('work', '4')));
  -- delivered in part and whole, of one unit and of two
  perform pg_temp.sale('part', 'member', -1, jsonb_build_array(pg_temp.line('mug', '6'))), pg_temp.sends('part', 0, '2');
  perform pg_temp.sale('whole', 'lumi', -1, jsonb_build_array(pg_temp.line('mug', '4'))), pg_temp.sends('whole', 0, '4');
  perform pg_temp.sale('two lines', 'bo', 4, jsonb_build_array(pg_temp.line('mug', '4'), pg_temp.line('mug', '2.5'))), pg_temp.sends('two lines', 1, '1.5');
  perform pg_temp.sale('two units', 'bo', 4, jsonb_build_array(pg_temp.line('mug', '4'), pg_temp.line('coffee', '2.5'))), pg_temp.sends('two units', 0, '4');
  -- delivered, and a part of it came back: to go again, and for good
  perform pg_temp.sale('again', 'elan', -4, jsonb_build_array(pg_temp.line('mug', '5'))), pg_temp.sends('again', 0, '5'), pg_temp.comes_back('again', '2', true);
  perform pg_temp.sale('for good', 'elan', -4, jsonb_build_array(pg_temp.line('mug', '5'))), pg_temp.sends('for good', 0, '5'), pg_temp.comes_back('for good', '2', false);
  -- the day of the lines, the seller's day of the order, and of one line
  perform pg_temp.sale('line days', 'lumi', null, jsonb_build_array(pg_temp.line('mug', '1', jsonb_build_object('requested_on', pg_temp.today() - 1)), pg_temp.line('mug', '1', jsonb_build_object('requested_on', pg_temp.today() + 5))));
  perform pg_temp.sale('ships', 'lumi', -5, jsonb_build_array(pg_temp.line('mug', '2')));
  perform pg_temp.must(format('select public.set_order_ship_dates_v1(%L, %L, 0, %L)::text', pg_temp.u(101), pg_temp.d('ships'), pg_temp.today() + 3));
  perform pg_temp.sale('line ships', 'lumi', 8, jsonb_build_array(pg_temp.line('mug', '2')));
  perform pg_temp.must(format('select public.set_order_ship_dates_v1(%L, %L, 0, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.d('line ships'),
    (select jsonb_build_array(jsonb_build_object('line_id', lines -> 0 ->> 'line_id', 'date', pg_temp.today() - 1)) from public.customer_order_revisions where order_id = pg_temp.d('line ships'))));
  -- an amendment that waits, a closed rest, a cancelled order, and goods taken back by a return order
  perform pg_temp.sale('amended', 'bo', 2, jsonb_build_array(pg_temp.line('mug', '7')));
  perform pg_temp.must(format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), pg_temp.d('amended')));
  perform pg_temp.sale('closed', 'elan', -2, jsonb_build_array(pg_temp.line('mug', '9'))), pg_temp.sends('closed', 0, '4');
  perform pg_temp.must(format('select public.close_customer_order_rest_v1(%L, %L, 1, ''Enough'', gen_random_uuid())::text', pg_temp.u(101), pg_temp.d('closed')));
  perform pg_temp.sale('cancelled', 'lumi', 2, jsonb_build_array(pg_temp.line('mug', '7')));
  perform pg_temp.must(format('select public.cancel_customer_order_v1(%L, %L, ''Changed'')::text', pg_temp.u(101), pg_temp.d('cancelled')));
  perform pg_temp.sale('return', 'lumi', 3, jsonb_build_array(pg_temp.line('mug', '1', jsonb_build_object('line_id', (select lines -> 0 ->> 'line_id' from public.customer_order_revisions where order_id = pg_temp.d('whole'))))),
    true, jsonb_build_object('order_type', 'return', 'returns_order_id', pg_temp.d('whole')));
end $fixture$;
do $money$
begin
  -- invoices: open, paid in part, paid, paid too much, given up, void, credited whole; in another currency
  perform pg_temp.sale(k, 'lumi', -6, jsonb_build_array(pg_temp.line('work', '2'))), pg_temp.invoice(k) from unnest(array['unpaid', 'partly', 'paid', 'over', 'given up', 'void', 'credited']) k;
  perform pg_temp.pay('invoice of partly', 5000), pg_temp.pay('invoice of paid', 20000, 'exact'), pg_temp.pay('invoice of over', 21000, 'over_forced'), pg_temp.pay('invoice of given up', 5000);
  perform pg_temp.must(format('select public.request_invoice_writeoff(%L, ''gone'')::text', pg_temp.d('invoice of given up')), 5);
  perform pg_temp.must(format('select public.respond_to_event(%L, true)::text', e.id)) from public.events e where e.workspace_id = pg_temp.u(101) and e.status = 'pending' and e.payload ->> 'invoice_id' = pg_temp.d('invoice of given up')::text;
  perform pg_temp.must(format('select public.void_invoice(%L)::text', pg_temp.d('invoice of void')));
  perform pg_temp.credit('credited', 0, '2');
  -- two invoices taken into a collective one, which was paid in part
  perform pg_temp.sale(k, 'member', 1, jsonb_build_array(pg_temp.line('work', '1'))), pg_temp.invoice(k) from unnest(array['gathered', 'gathered too']) k;
  insert into doc select 'collective', pg_temp.must(format('select public.settle_invoices(%L, %L, %L::uuid[])::text', pg_temp.u(101), pg_temp.u(203), array[pg_temp.d('invoice of gathered'), pg_temp.d('invoice of gathered too')]))::uuid;
  perform pg_temp.pay('collective', 3000);
  -- delivered in part and then invoiced, and of the four pieces left three credited before they left, or all
  perform pg_temp.sale('ahead', 'bo', -1, jsonb_build_array(pg_temp.line('mug', '6'))), pg_temp.sends('ahead', 0, '2'), pg_temp.invoice('ahead'), pg_temp.credit('ahead', 0, '3');
  perform pg_temp.sale('rest credited', 'bo', -1, jsonb_build_array(pg_temp.line('mug', '6'))), pg_temp.sends('rest credited', 0, '2'), pg_temp.invoice('rest credited'), pg_temp.credit('rest credited', 0, '4');
  perform pg_temp.sale('invoiced part', 'bo', -1, jsonb_build_array(pg_temp.line('mug', '6'), pg_temp.line('work', '1'))), pg_temp.sends('invoiced part', 0, '5'), pg_temp.invoice('invoiced part');
  -- goods that left with their invoice, where no deliveries were made yet
  update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
  perform pg_temp.sale('at once', 'member', -3, jsonb_build_array(pg_temp.line('mug', '2'), pg_temp.line('coffee', '1'))), pg_temp.invoice('at once');
  update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
end $money$;
-- the quotes: a draft, one with a price missing, sent, expired, accepted, declined, cancelled, set aside, amended, ordered and invoiced
create function pg_temp.offer(p_k text, p_buyer text, p_lines jsonb, p_until int default 30, p_decision text default null, p_send boolean default true) returns void language plpgsql as $f$
declare v uuid;
begin
  v := pg_temp.must(format('select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, %L, '''', '''', '''', %L::jsonb)::text', pg_temp.u(101), pg_temp.d(p_buyer), pg_temp.today() - 1, pg_temp.today() + p_until, p_lines))::jsonb ->> 'quote_id';
  insert into doc values (p_k, v);
  if p_send then perform pg_temp.must(format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), v, (select draft_version from public.customer_quote_revisions where quote_id = v))); end if;
  if p_decision is not null then
    perform pg_temp.must(format('select public.record_customer_quote_decision_v1(%L, %L, 1, %L, %L, ''email'', ''mail'')::text', pg_temp.u(101), v, p_decision, pg_temp.today()));
  end if;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $offers$
declare v jsonb;
begin
  perform pg_temp.offer('q draft', 'lumi', jsonb_build_array(pg_temp.line('work', '1.5'), pg_temp.line('work', '1', '{"unit_price": "0.335"}')), 30, null, false);
  perform pg_temp.offer('q unpriced', 'elan', jsonb_build_array(pg_temp.line('work', '1') - 'unit_price'), 30, null, false);
  perform pg_temp.offer('q sent', 'bo', jsonb_build_array(pg_temp.line('work', '3'))), pg_temp.offer('q last day', 'bo', jsonb_build_array(pg_temp.line('work', '3')), 0),
          pg_temp.offer('q expired', 'lumi', jsonb_build_array(pg_temp.line('work', '5')), 1), pg_temp.offer('q amended', 'lumi', jsonb_build_array(pg_temp.line('work', '6')), 20);
  perform pg_temp.offer('q accepted', 'elan', jsonb_build_array(pg_temp.line('work', '2')), 30, 'accepted'), pg_temp.offer('q declined', 'bo', jsonb_build_array(pg_temp.line('work', '2')), 30, 'declined'),
          pg_temp.offer('q aside', 'bo', jsonb_build_array(pg_temp.line('work', '2')), 30, 'accepted'), pg_temp.offer('q cancelled', 'elan', jsonb_build_array(pg_temp.line('work', '2'))),
          pg_temp.offer('q ordered', 'lumi', jsonb_build_array(pg_temp.line('mug', '5')), 30, 'accepted');
  perform pg_temp.must(format('select public.amend_customer_quote_v1(%L, %L)::text', pg_temp.u(101), pg_temp.d('q amended')));
  perform pg_temp.must(format('select public.cancel_customer_quote_v1(%L, %L)::text', pg_temp.u(101), pg_temp.d('q cancelled')));
  perform pg_temp.must(format('select public.set_aside_customer_quote_v1(%L, %L, ''No stock'')::text', pg_temp.u(101), pg_temp.d('q aside')));
  -- a deposit is asked on the quote, a part is delivered on it, and it becomes an order
  v := pg_temp.must(format('select public.prepare_quote_deposit_v1(%L, %L, 30, null, pg_temp.today())::text', pg_temp.u(101), pg_temp.d('q ordered')));
  perform pg_temp.must(format('select public.issue_quote_deposit_v1(%L, %L, %s, gen_random_uuid())::text', pg_temp.u(101), pg_temp.d('q ordered'), v ->> 'draft_revision'));
  perform pg_temp.sends('q ordered', 0, '2', 'quote');
  insert into doc select 'from quote', (pg_temp.must(format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), pg_temp.d('q ordered')))::jsonb ->> 'order_id')::uuid;
  perform pg_temp.must(format('select public.confirm_customer_order_v1(%L, %L, 1, %s)::text', pg_temp.u(101), pg_temp.d('from quote'), pg_temp.version(pg_temp.d('from quote'))));
  -- another business sells too
  perform pg_temp.customer('theirs', '{"company": "Atelier Lumi"}', 4, 102);
  perform pg_temp.sale('their order', 'theirs', 2, jsonb_build_array(pg_temp.line('work', '1')), true, null, 4, 102);
end $offers$;
insert into public.freelance_projects (id, workspace_id, customer, title, starts) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(203), 'Sign', '2026-01-05'), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(203), 'Shelf', '2026-01-05');
-- the days go by: an order every hour, each fourth at the time of the one before; one offer is past its day
set local session_replication_role = replica;
with n as (select id, row_number() over (order by md5(id::text)) as i from public.customer_orders where workspace_id = pg_temp.u(101))
update public.customer_orders o set created_datetime = now() - (i - case when i % 4 = 0 then 1 else 0 end) * interval '1 hour' from n where n.id = o.id;
with n as (select id, row_number() over (order by md5(id::text)) as i from public.customer_quotes where workspace_id = pg_temp.u(101))
update public.customer_quotes q set created_datetime = now() - (i - case when i % 4 = 0 then 1 else 0 end) * interval '1 hour' from n where n.id = q.id;
update public.customer_quote_revisions set valid_until = issued_on where quote_id = pg_temp.d('q expired');
-- three orders were for two projects, one of them invoiced
update public.customer_orders set order_type = 'project', project_id = pg_temp.u(case id when pg_temp.d('in time') then 502 else 501 end)
 where id in (pg_temp.d('work'), pg_temp.d('invoiced part'), pg_temp.d('in time'));
set local session_replication_role = origin;

-- ── what the whole documents say ──
-- the rows a list must have, made from the whole documents as their own read gives them
create function pg_temp.order_row(j jsonb) returns jsonb language sql stable as $f$
  with r as (select e, (e ->> 'revision')::int as n, e ->> 'status' = 'confirmed' as sure, (e ->> 'superseded')::boolean as gone from jsonb_array_elements(j -> 'revisions') e),
  s as (select (select e from r where not sure order by n desc limit 1) as draft, (select e from r where sure and not gone order by n desc limit 1) as held, (select e from r order by n desc limit 1) as last),
  units as (select coalesce(l #>> '{commercial,line_id}', l ->> 'line_id') as line_id, coalesce(l #> '{commercial,unit}', l -> 'unit') as unit
              from s cross join lateral jsonb_array_elements(s.held -> 'lines') l),
  goods as (select (g ->> 'ordered')::numeric as ordered, (g ->> 'delivered')::numeric as delivered, (g ->> 'left')::numeric as still,
                   (select (u.unit ->> 'code') || '/' || (u.unit ->> 'label') from units u where u.line_id = g ->> 'line_id') as unit
              from jsonb_array_elements(coalesce(nullif(j #> '{delivery,lines}', 'null'), '[]')) g),
  -- pieces of one unit are added up, of several the lines are counted
  c as (select count(*) = 1 or (count(distinct unit) = 1 and count(unit) = count(*)) as one from goods)
  select jsonb_build_object(
    'order_id', j -> 'order_id', 'subject_id', j -> 'subject_id', 'customer_name', public.billing_customer_name((j ->> 'subject_id')::uuid),
    'reference', j -> 'reference', 'status', j -> 'status', 'order_type', j -> 'order_type',
    'amendment', case when s.held is not null then s.draft -> 'revision' end,
    'closed', case when jsonb_typeof(j -> 'closed') = 'object' then jsonb_build_object('ordered', j #> '{closed,ordered}', 'delivered', j #> '{closed,delivered}') end,
    'requested_on', coalesce(s.draft, s.held, s.last) -> 'requested_on', 'ship_confirmed_on', j -> 'ship_confirmed_on',
    'currency', coalesce(s.draft, s.held, s.last) -> 'currency',
    'totals', (select case when jsonb_typeof(t) = 'object' then jsonb_build_object('total_cents', t -> 'total_cents', 'currency', t -> 'currency') end from (select coalesce(s.held, s.last) -> 'totals' as t) x),
    'incomplete', s.draft is not null and jsonb_array_length(s.draft -> 'missing') > 0,
    'late', j -> 'late', 'goods_to_deliver', j -> 'goods_to_deliver',
    'delivery', case when jsonb_typeof(j -> 'delivery') = 'object' then (
      select jsonb_build_object('state', j #> '{delivery,state}', 'counts_lines', not c.one,
               'delivered', case when c.one then trim_scale(sum(delivered))::text else (count(*) filter (where still = 0))::text end,
               'ordered', case when c.one then trim_scale(sum(ordered))::text else count(*)::text end,
               'left', case when c.one then trim_scale(sum(still))::text else (count(*) filter (where still <> 0))::text end)
        from goods cross join c group by c.one) end,
    'invoicing', case when jsonb_typeof(j -> 'invoicing') = 'object' then (j -> 'invoicing') - 'invoiced_at' end,
    -- the advances and deposits of a payment are said on the page of the order
    'payment', (j -> 'payment') - array['advances', 'deposits', 'deposits_apply', 'deposits_missing', 'advance_minor', 'advance_pending_minor']) from s
$f$;
create function pg_temp.quote_row(j jsonb) returns jsonb language sql stable as $f$
  with r as (select e, (e ->> 'revision')::int as n, e ->> 'status' = 'sent' as sure, (e ->> 'superseded')::boolean as gone from jsonb_array_elements(j -> 'revisions') e),
  s as (select (select e from r where not sure order by n desc limit 1) as draft, (select e from r where sure and not gone order by n desc limit 1) as held, (select e from r order by n desc limit 1) as last)
  select jsonb_build_object(
    'quote_id', j -> 'quote_id', 'subject_id', j -> 'subject_id', 'customer_name', public.billing_customer_name((j ->> 'subject_id')::uuid),
    'reference', j -> 'reference', 'status', j -> 'status', 'expired', j -> 'expired', 'was_set_aside', jsonb_typeof(j -> 'set_aside') = 'object',
    'amendment', case when s.held is not null then s.draft -> 'revision' end, 'valid_until', coalesce(s.draft, s.held, s.last) -> 'valid_until',
    'totals', (select case when jsonb_typeof(t) = 'object' then jsonb_build_object('total_cents', t -> 'total_cents', 'currency', t -> 'currency') end from (select coalesce(s.held, s.last) -> 'totals' as t) x),
    'incomplete', s.draft is not null and jsonb_array_length(s.draft -> 'missing') > 0) from s
$f$;
create temp table whole (list text, id uuid, made timestamptz, x jsonb);
create function pg_temp.read_whole() returns void language plpgsql as $f$
begin
  delete from whole;
  insert into whole select 'orders', o.id, o.created_datetime, jsonb_strip_nulls(pg_temp.order_row(j))
    from jsonb_array_elements(pg_temp.must(format('select public.customer_orders_v1(%L)::text', pg_temp.u(101)))::jsonb) j join public.customer_orders o on o.id = (j ->> 'order_id')::uuid;
  insert into whole select 'quotes', q.id, q.created_datetime, jsonb_strip_nulls(pg_temp.quote_row(j))
    from jsonb_array_elements(pg_temp.must(format('select public.customer_quotes_v1(%L)::text', pg_temp.u(101)))::jsonb) j join public.customer_quotes q on q.id = (j ->> 'quote_id')::uuid;
end $f$;
-- a page of a list as user n: what it answers, or the refusal
create function pg_temp.page(p_list text, p_query jsonb, p_limit int default 200, p_after jsonb default null, n int default 1, p_ws int default 101) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.%I(%L, %L, %s, %L)::text', 'customer_' || p_list || '_page_v1', pg_temp.u(p_ws), p_query, p_limit, p_after))
$f$;
-- the ids of a list, put together from pages of [p_limit]; a list that never ends stops after 99
create function pg_temp.walk(p_list text, p_query jsonb, p_limit int, p_after jsonb default null) returns uuid[] language plpgsql as $f$
declare v jsonb; v_ids uuid[] := '{}'; v_after jsonb := p_after;
begin
  for i in 1 .. 99 loop
    v := pg_temp.must(format('select pg_temp.page(%L, %L, %s, %L)', p_list, p_query, p_limit, v_after))::jsonb;
    v_ids := v_ids || array(select coalesce(e ->> 'order_id', e ->> 'quote_id')::uuid from jsonb_array_elements(v -> p_list) with ordinality x (e, place) order by place);
    v_after := nullif(v -> 'next', 'null');
    exit when v_after is null;
  end loop;
  return v_ids;
end $f$;
-- the documents whose row is not what the whole document says, each with the fields that differ
create function pg_temp.differences(p_list text) returns text language sql as $f$
  with listed as (select coalesce(e ->> 'order_id', e ->> 'quote_id')::uuid as id, jsonb_strip_nulls(e - 'net_so_far') as x from jsonb_array_elements(pg_temp.page(p_list, '{}')::jsonb -> p_list) e)
  select string_agg(coalesce((select min(k) from doc where doc.id = coalesce(w.id, l.id)), '?') || ': ' ||
           coalesce((select string_agg(concat_ws(' ', k, coalesce(l.x -> k, 'null')::text, 'for', coalesce(w.x -> k, 'null')::text), ', ') from jsonb_object_keys(coalesce(w.x, '{}') || coalesce(l.x, '{}')) k
                      where l.x -> k is distinct from w.x -> k), 'missing'), '; ')
    from (select * from whole where list = p_list) w full join listed l on l.id = w.id where l.x is distinct from w.x
$f$;
grant select on whole to authenticated;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $d$ begin perform pg_temp.read_whole(); end $d$;

-- the fixture is as mixed as it says
select is((select string_agg(distinct x ->> 'status', ' ') || ' | ' || string_agg(distinct coalesce(x #>> '{delivery,state}', '-'), ' ') || ' | ' || string_agg(distinct x #>> '{payment,state}', ' ')
                  || ' | ' || string_agg(distinct x ->> 'order_type', ' ') || ' | ' || string_agg(distinct x #>> '{totals,currency}', ' ') from whole where list = 'orders'),
  'cancelled confirmed draft invoiced | - complete none partial | credited given_up none paid partly unpaid void | project return sales | EUR USD', 'the orders are in every state, delivered and paid in every way, in two currencies');
select is((select string_agg(k || ' ' || coalesce(x #>> '{delivery,state}', '-') || coalesce(' ' || (x #>> '{delivery,delivered}') || '/' || (x #>> '{delivery,ordered}') || '/' || (x #>> '{delivery,left}'), '')
                             || case when (x #>> '{delivery,counts_lines}')::boolean then ' lines' else '' end || case when (x ->> 'late')::boolean then ' late' else '' end, '; ' order by k collate "C")
             from whole join doc using (id) where k in ('waits', 'part', 'whole', 'two lines', 'two units', 'again', 'for good', 'line days', 'ships', 'line ships', 'amended', 'closed', 'ahead', 'rest credited', 'at once', 'from quote', 'work')),
  'again partial 3/5/2 late; ahead partial 2/6/1 late; amended none 0/7/7; at once complete 2/2/0 lines late; closed complete 4/4/0; for good complete 5/5/0; from quote partial 2/5/3; line days none 0/2/2 late; line ships none 0/2/2 late; '
  || 'part partial 2/6/4 late; rest credited complete 2/6/0; ships none 0/2/2; two lines partial 1.5/6.5/5; two units partial 1/2/1 lines; waits none 0/6/6 late; whole complete 4/4/0; work -', 'and their goods stand as the steps left them');

-- ── a row says what the whole document says ──
select is(pg_temp.differences('orders'), null, 'the row of every order says what the whole order says: its state, amount, days, goods, lateness and payment');
select is(pg_temp.differences('quotes'), null, 'and the row of every quote');
select is((select string_agg(k || ' ' || g.state || ' for ' || coalesce(s.state, 'none'), '; ') from public.customer_orders_payment_states(pg_temp.u(101), array(select id from public.customer_orders where workspace_id = pg_temp.u(101))) g
             join doc on doc.id = g.order_id left join public.customer_order_invoicings i on i.order_id = g.order_id left join lateral public.invoice_standing(i.invoice_id) s on true
            where g.state is distinct from coalesce(s.state, 'none')), null, 'the payment state the list is sorted by is that of the invoice, for every order');
select is((select string_agg(k || ' ' || (e ->> 'net_so_far'), '; ') from jsonb_array_elements(pg_temp.page('quotes', '{}')::jsonb -> 'quotes') e join doc on doc.id = (e ->> 'quote_id')::uuid where e ->> 'net_so_far' is not null),
  'q draft {"currency": "EUR", "net_minor": 12034}', 'a complete draft says what its lines come to before VAT, each rounded for itself; one with a price missing says nothing');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
do $d$ begin perform pg_temp.read_whole(); end $d$;
select is(pg_temp.differences('orders'), null, 'the same where a business makes no deliveries');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
do $d$ begin perform pg_temp.read_whole(); end $d$;

-- ── the pages put together ──
-- what each column sorts by, read from the rows that were just compared: a number and a text, both null where the row has none
create function pg_temp.key_of(p_list text, p_sort text, x jsonb, out n numeric, out t text) language sql stable as $f$
  select case p_sort when 'type' then array_position(array['sales', 'return', 'project', 'retail'], x ->> 'order_type')
                     when 'state' then array_position(case p_list when 'orders' then array['draft', 'confirmed', 'invoiced', 'cancelled'] else array['draft', 'sent', 'accepted', 'declined', 'cancelled', 'converted'] end, x ->> 'status')
                     when 'delivery' then array_position(array['none', 'partial', 'complete'], x #>> '{delivery,state}')
                     when 'payment' then array_position(array['none', 'unpaid', 'partly', 'paid', 'void', 'credited', 'given_up'], x #>> '{payment,state}')
                     when 'wanted-by' then (x ->> 'requested_on')::date - date '2000-01-01' when 'ships-on' then (x ->> 'ship_confirmed_on')::date - date '2000-01-01'
                     when 'valid-until' then (x ->> 'valid_until')::date - date '2000-01-01' when 'total' then (x #>> '{totals,total_cents}')::numeric end,
         case p_sort when 'number' then public.document_number_key(nullif(x ->> 'reference', '')) when 'customer' then public.fold_for_search(x ->> 'customer_name') end
$f$;
-- the whole list in the order a column asks for: rows without the value last, equal ones newest first
create function pg_temp.sorted(p_list text, p_sort text, p_down boolean) returns uuid[] language sql stable as $f$
  select array_agg(w.id order by k.n is null and k.t is null, case when p_down then -k.n else k.n end, case when not p_down then k.t end collate "C", case when p_down then k.t end collate "C" desc, w.made desc, w.id)
    from whole w cross join lateral pg_temp.key_of(p_list, p_sort, w.x) k where w.list = p_list
$f$;
-- the columns whose pages of [p_limit] are not the whole list in its order
create function pg_temp.wrong_orders(p_list text, p_sorts text[], p_limit int) returns text language sql as $f$
  select string_agg(s || case when d then ' down' else ' up' end, ', ') from unnest(p_sorts) s cross join unnest(array[false, true]) d
   where pg_temp.walk(p_list, jsonb_build_object('sort', s, 'descending', d), p_limit) is distinct from pg_temp.sorted(p_list, s, d)
$f$;
create function pg_temp.newest_first(p_list text) returns uuid[] language sql stable as $f$ select array_agg(id order by made desc, id) from whole where list = p_list $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select is(pg_temp.wrong_orders('orders', array['number', 'type', 'customer', 'state', 'delivery', 'payment', 'wanted-by', 'ships-on', 'total'], 4), null,
  'the orders sorted by each column, both ways, in pages of four: every one once and in its order, equal values newest first, one without the value last');
select is(pg_temp.wrong_orders('quotes', array['number', 'customer', 'state', 'valid-until', 'total'], 2), null, 'the quotes likewise, in pages of two');
select is(pg_temp.walk('orders', '{}', 1), pg_temp.newest_first('orders'), 'without a column the newest are first, one a page too');
select is(pg_temp.walk('quotes', '{}', 3), pg_temp.newest_first('quotes'), 'so are the quotes');
select is((select count(*)::int from (select made from whole where list = 'orders' group by made having count(*) > 1) x) > 0, true, 'some were written at the same moment');

-- an order written while somebody reads the list
create temp table before_it as select pg_temp.page('orders', '{}', 5)::jsonb as newest, pg_temp.page('orders', '{"sort": "customer"}', 5)::jsonb as by_name;
grant select on before_it to authenticated;
do $d$ begin perform pg_temp.customer('zz', '{"company": "Zz last"}'), pg_temp.sale('later', 'zz', 7, jsonb_build_array(pg_temp.line('work', '9'))); end $d$;
select is((select array(select (e ->> 'order_id')::uuid from jsonb_array_elements(newest -> 'orders') with ordinality x (e, i) order by i) || pg_temp.walk('orders', '{}', 5, newest -> 'next') from before_it),
  pg_temp.newest_first('orders'), 'an order written between two pages moves none: the pages go on where they were, none twice and none left out');
select is((select array(select (e ->> 'order_id')::uuid from jsonb_array_elements(by_name -> 'orders') with ordinality x (e, i) order by i) || pg_temp.walk('orders', '{"sort": "customer"}', 5, by_name -> 'next') from before_it),
  pg_temp.sorted('orders', 'customer', false) || pg_temp.d('later'), 'and where its place is still to come it is there');
do $d$ begin perform pg_temp.read_whole(); end $d$;

-- ── filters, counts and totals are over every document ──
-- the ids a filter finds in pages of two, beside the ids [p_keep] keeps of the whole list; the same for what it counts and adds up
create function pg_temp.filter_says(p_list text, p_query jsonb, p_keep text) returns text language plpgsql as $f$
declare v jsonb := pg_temp.page(p_list, p_query, 2)::jsonb; v_ids uuid[]; v_sums jsonb; v_none int; v_out text;
begin
  execute format('select array_agg(id order by made desc, id) from whole where list = %L and (%s)', p_list, p_keep) into v_ids;
  select coalesce(jsonb_agg(jsonb_build_object('currency', c, 'total_cents', s) order by c), '[]') into v_sums
    from (select x #>> '{totals,currency}' as c, sum((x #>> '{totals,total_cents}')::numeric) as s from whole where list = p_list and id = any (v_ids) and x #>> '{totals,total_cents}' is not null group by 1) t;
  select count(*) into v_none from whole where list = p_list and id = any (v_ids) and x #>> '{totals,total_cents}' is null;
  v_out := concat_ws(', ', case when pg_temp.walk(p_list, p_query, 2) is distinct from coalesce(v_ids, '{}') then 'other rows' end,
    case when (v ->> 'matched')::int <> coalesce(cardinality(v_ids), 0) then 'matched ' || (v ->> 'matched') end,
    case when v -> 'totals' <> v_sums then 'totals ' || (v -> 'totals')::text || ' for ' || v_sums end, case when (v ->> 'without_total')::int <> v_none then 'without ' || (v ->> 'without_total') || ' for ' || v_none end);
  return p_query::text || ' ' || case when cardinality(v_ids) > 2 then 'many' else coalesce(cardinality(v_ids), 0)::text end || coalesce(': ' || nullif(v_out, ''), '');
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is((select string_agg(pg_temp.filter_says('orders', q::jsonb, k), E'\n' order by i) from (values
    (1, '{"status": "draft"}', $$x ->> 'status' = 'draft'$$), (2, '{"status": "confirmed"}', $$x ->> 'status' = 'confirmed'$$), (3, '{"status": "invoiced"}', $$x ->> 'status' = 'invoiced'$$), (4, '{"status": "cancelled"}', $$x ->> 'status' = 'cancelled'$$),
    (5, '{"type": "return"}', $$x ->> 'order_type' = 'return'$$), (6, '{"type": "sales"}', $$x ->> 'order_type' = 'sales'$$), (16, '{"type": "project"}', $$x ->> 'order_type' = 'project'$$), (7, '{"standing": "to-deliver"}', $$(x ->> 'goods_to_deliver')::boolean$$),
    (8, '{"standing": "part-delivered"}', $$x #>> '{delivery,state}' = 'partial'$$), (9, '{"standing": "late"}', $$(x ->> 'late')::boolean$$), (10, '{"standing": "late", "status": "invoiced"}', $$(x ->> 'late')::boolean and x ->> 'status' = 'invoiced'$$),
    (11, '{"text": "ÉLAN"}', $$x ->> 'subject_id' = pg_temp.d('elan')::text$$), (12, '{"text": "elan", "status": "invoiced"}', 'false'), (13, '{"text": "nobody"}', 'false'), (14, '{"customer_ids": []}', 'false'), (15, '{"text": " ", "status": null}', 'true'),
    (17, '{"text": "élan  ANA"}', $$x ->> 'subject_id' = pg_temp.d('elan')::text$$), (18, '{"text": "elan lumi"}', 'false')) v (i, q, k)),
  concat_ws(E'\n', '{"status": "draft"} 2', '{"status": "confirmed"} many', '{"status": "invoiced"} many', '{"status": "cancelled"} 1', '{"type": "return"} 1', '{"type": "sales"} many', '{"standing": "to-deliver"} many',
    '{"standing": "part-delivered"} many', '{"standing": "late"} many', '{"status": "invoiced", "standing": "late"} many', '{"text": "ÉLAN"} many', '{"text": "elan", "status": "invoiced"} 0', '{"text": "nobody"} 0', '{"customer_ids": []} 0', '{"text": " ", "status": null} many', '{"type": "project"} many', '{"text": "élan  ANA"} many', '{"text": "elan lumi"} 0'),
  'each filter of the orders finds, counts and adds up over all of them, whatever page is read, each currency for itself; a draft has no amount and is in no sum');
select is((select string_agg(pg_temp.filter_says('quotes', q::jsonb, k), E'\n' order by i) from (values
    (1, '{"status": "draft"}', $$x ->> 'status' = 'draft'$$), (2, '{"status": "sent"}', $$x ->> 'status' = 'sent' and not (x ->> 'expired')::boolean$$), (3, '{"status": "accepted"}', $$x ->> 'status' = 'accepted'$$),
    (4, '{"text": "fils"}', $$x ->> 'customer_name' like 'bo%'$$), (5, '{}', 'true')) v (i, q, k)),
  concat_ws(E'\n', '{"status": "draft"} 2', '{"status": "sent"} many', '{"status": "accepted"} 2', '{"text": "fils"} many', '{} many'), 'so does each of the quotes; an offer past its day is not among the sent ones');
select is(pg_temp.filter_says('orders', jsonb_build_object('customer_ids', jsonb_build_array(pg_temp.d('bo'), pg_temp.u(203))), format($$x ->> 'subject_id' in (%L, %L)$$, pg_temp.d('bo'), pg_temp.u(203))) like '% many', true, 'the orders of two customers are found, counted and added up');
select is((select (pg_temp.page('orders', jsonb_build_object('text', x ->> 'reference'), 2)::jsonb #>> '{orders,0,order_id}')::uuid from whole join doc using (id) where k = 'waits'), pg_temp.d('waits'), 'a number finds its order');
select is((select string_agg(pg_temp.filter_says('orders', q, k), E'\n' order by i) from (values
    (1, jsonb_build_object('project_id', pg_temp.u(501)), format('id in (%L, %L)', pg_temp.d('work'), pg_temp.d('invoiced part'))), (2, jsonb_build_object('project_id', pg_temp.u(502), 'type', 'project'), format('id = %L', pg_temp.d('in time'))),
    (3, jsonb_build_object('project_id', pg_temp.u(503)), 'false'), (4, '{"project_id": null}'::jsonb, 'true')) v (i, q, k)),
  format(E'{"project_id": "%s"} 2\n{"type": "project", "project_id": "%s"} 1\n{"project_id": "%s"} 0\n{"project_id": null} many', pg_temp.u(501), pg_temp.u(502), pg_temp.u(503)),
  'the orders of one project are found, counted and added up; a project without orders has none');
select is((select string_agg(e #>> '{invoicing,number}', ' ') from jsonb_array_elements(pg_temp.page('orders', jsonb_build_object('project_id', pg_temp.u(501)))::jsonb -> 'orders') e),
  (select number from public.invoices where id = pg_temp.d('invoice of invoiced part')), 'and a row says which of them is invoiced');

-- the chips count what type, customers and text keep, whichever of them is chosen
create function pg_temp.chips(p_keep text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  execute format($q$select jsonb_build_object('draft', count(*) filter (where x ->> 'status' = 'draft'), 'confirmed', count(*) filter (where x ->> 'status' = 'confirmed'), 'invoiced', count(*) filter (where x ->> 'status' = 'invoiced'),
    'cancelled', count(*) filter (where x ->> 'status' = 'cancelled'), 'to-deliver', count(*) filter (where (x ->> 'goods_to_deliver')::boolean), 'part-delivered', count(*) filter (where x #>> '{delivery,state}' = 'partial'),
    'late', count(*) filter (where (x ->> 'late')::boolean)) from whole where list = 'orders' and (%s)$q$, p_keep) into v;
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.page('orders', '{"status": "cancelled", "standing": "late"}', 1)::jsonb -> 'counts', pg_temp.chips('true'), 'the chips hold the numbers of all orders while two of them are chosen');
select is(pg_temp.page('orders', '{"status": "draft", "text": "élan"}', 1)::jsonb -> 'counts', pg_temp.chips($$x ->> 'subject_id' = pg_temp.d('elan')::text$$), 'of those a text finds');
select is(pg_temp.page('orders', jsonb_build_object('type', 'sales', 'customer_ids', jsonb_build_array(pg_temp.d('lumi'))), 1)::jsonb -> 'counts', pg_temp.chips(format($$x ->> 'order_type' = 'sales' and x ->> 'subject_id' = %L$$, pg_temp.d('lumi'))), 'and of one type and one customer');
select is(pg_temp.page('quotes', '{"status": "draft"}', 1)::jsonb -> 'counts', '{"draft": 2, "sent": 3, "accepted": 2}', 'the chips of the quotes: the one past its day is in none');

-- ── what is refused, and who reads nothing ──
select is((select string_agg(l || ' ' || q || ' ' || pg_temp.page(l, q::jsonb), E'\n' order by i) from (values
    (1, 'orders', '{"status": "sold"}'), (2, 'orders', '{"type": "gift"}'), (3, 'orders', '{"standing": "soon"}'), (4, 'orders', '{"sort": "colour"}'), (5, 'orders', '{"colour": "red"}'), (6, 'orders', '{"colour": null}'), (7, 'orders', '{"descending": "yes"}'),
    (8, 'orders', '{"customer_ids": "all"}'), (9, 'orders', '{"customer_ids": ["x"]}'), (10, 'orders', '{"text": 5}'), (11, 'orders', '["draft"]'), (12, 'quotes', '{"status": "declined"}'), (13, 'quotes', '{"standing": "late"}'), (14, 'quotes', '{"sort": "payment"}'),
    (15, 'orders', '{"project_id": "sign"}'), (16, 'orders', '{"project_id": ["sign"]}'), (17, 'quotes', '{"project_id": null}')) v (i, l, q)),
  concat_ws(E'\n', 'orders {"status": "sold"} ERR DKQ06 status', 'orders {"type": "gift"} ERR DKQ06 type', 'orders {"standing": "soon"} ERR DKQ06 standing', 'orders {"sort": "colour"} ERR DKQ06 sort', 'orders {"colour": "red"} ERR DKQ06 colour',
    'orders {"colour": null} ERR DKQ06 colour', 'orders {"descending": "yes"} ERR DKQ06 descending', 'orders {"customer_ids": "all"} ERR DKQ06 customer_ids', 'orders {"customer_ids": ["x"]} ERR DKQ06 customer_ids', 'orders {"text": 5} ERR DKQ06 text',
    'orders ["draft"] ERR DKQ06 query', 'quotes {"status": "declined"} ERR DKQ06 status', 'quotes {"standing": "late"} ERR DKQ06 standing', 'quotes {"sort": "payment"} ERR DKQ06 sort',
    'orders {"project_id": "sign"} ERR DKQ06 project_id', 'orders {"project_id": ["sign"]} ERR DKQ06 project_id', 'quotes {"project_id": null} ERR DKQ06 project_id'), 'a word or a filter the list does not know is refused by its name, never left out');
create temp table cursors as select pg_temp.page('orders', '{"sort": "total"}', 2)::jsonb -> 'next' as total, pg_temp.page('orders', '{}', 2)::jsonb -> 'next' as newest;
grant select on cursors to authenticated;
select is((select concat_ws('; ', pg_temp.page('orders', '{"sort": "number"}', 2, total), pg_temp.page('orders', '{"sort": "total", "descending": true}', 2, total), pg_temp.page('orders', '{}', 2, total), pg_temp.page('orders', '{"sort": "total"}', 2, newest),
      pg_temp.page('orders', '{"sort": "total"}', 2, total - 'id'), pg_temp.page('orders', '{"sort": "total"}', 2, total || '{"value": "much"}'), pg_temp.page('orders', '{"sort": "total"}', 2, total || '{"created": "then"}'), pg_temp.page('quotes', '{}', 2, '"next"')) from cursors),
  'ERR DKQ06 after; ERR DKQ06 after; ERR DKQ06 after; ERR DKQ06 after; ERR DKQ06 after; ERR DKQ06 after; ERR DKQ06 after; ERR DKQ06 after', 'a page is not continued from another order of the list, nor from something the list never gave');
select is(concat_ws(' ', jsonb_array_length(pg_temp.page('orders', '{}', 0)::jsonb -> 'orders'), jsonb_array_length(pg_temp.page('orders', '{}', -5)::jsonb -> 'orders')), '1 1', 'a page holds one row at least');
select is(concat_ws('; ', pg_temp.page('orders', '{}', 5, null, 2), pg_temp.page('quotes', '{}', 5, null, 2), pg_temp.page('orders', '{}', 5, null, 3), pg_temp.page('orders', '{}', 5, null, 4), pg_temp.page('quotes', '{}', 5, null, 4), pg_temp.page('orders', '{}', 5, null, null), pg_temp.page('quotes', '{}', 5, null, null)),
  'ERR DKN01; ERR DKN01; ERR DKN01; ERR DKN01; ERR DKN01; ERR DKN01; ERR DKN01', 'a member without the right, the customer, the owner of another business and nobody at all read neither list');
select is((select string_agg(e ->> 'order_id', ',') from jsonb_array_elements(pg_temp.page('orders', '{}', 200, null, 4, 102)::jsonb -> 'orders') e), pg_temp.d('their order')::text, 'the other business reads its own order and no other');
select is((select count(*)::int from unnest(pg_temp.walk('orders', '{"text": "Atelier Lumi"}', 3)) i where i = pg_temp.d('their order')), 0, 'and its order is in no list of this one, though the customer has the same name');
select is((select string_agg(p.proname || ' ' || has_function_privilege('anon', p.oid, 'execute') || ' ' || has_function_privilege('authenticated', p.oid, 'execute'), '; ' order by p.proname collate "C") from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname in ('customer_orders_page_v1', 'customer_quotes_page_v1', 'customer_orders_goods', 'customer_orders_payment_states', 'sales_list_query_check', 'sales_list_cursor')),
  'customer_orders_goods false false; customer_orders_page_v1 false true; customer_orders_payment_states false false; customer_quotes_page_v1 false true; sales_list_cursor false false; sales_list_query_check false false', 'the two lists are for who is signed in, their parts for nobody');
select * from finish();
rollback;
