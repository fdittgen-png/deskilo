-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A draft of a quote or an order may be unfinished. What is left out is saved as absent and named, by the save and by every
-- later read, and such a draft has no total. What is typed wrong is refused as before. An unfinished draft goes to nobody:
-- sending, confirming and every conversion refuse it with DKQ06 and the names. Rolled back.
begin;
select plan(69);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00054440' || lpad(n::text, 4, '0'))::uuid;
$$;
-- runs a statement as user n and answers its text, or ERR with the code and the names in its detail
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2') || p_claims)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'draft00054440x' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Drafts 00054440', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
          "goodsDelivery": true, "billingCustomers": true, "salesOrders": true}',
        '{"admin": ["manageStock"], "member": ["makeReservations"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id in (pg_temp.u(3), pg_temp.u(4));
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true),
  (pg_temp.u(402), pg_temp.u(101), 'Shirts', 1000, true, 'piece', 'none', true),
  (pg_temp.u(403), pg_temp.u(101), 'Caps', 800, true, 'piece', 'none', true);
-- the shirts cost by their size, the caps cost the same in every colour
insert into public.item_variants (id, workspace_id, item_id, canonical, price_cents) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(402), 'size:xl', 1200), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(402), 'size:m', null),
  (pg_temp.u(503), pg_temp.u(101), pg_temp.u(403), 'color:red', null);
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- the business's day, which a signed-in member may not ask for directly
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- a whole line, with what a test says otherwise laid over it
create function pg_temp.l(p_other jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('description', 'Linen apron', 'quantity', '2', 'unit_price', '24', 'basis', 'net',
    'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')) || p_other
$$;
create function pg_temp.quote(p_lines jsonb, p_id text default null, p_version int default null, n int default 1,
                              p_claims jsonb default '{}') returns text language sql as $$
  select pg_temp.run_as(n, format('select public.save_customer_quote_draft_v1(%L, %L, %L, %L, null, null, '''', '''', '''', %L::jsonb)::text',
    pg_temp.u(101), p_id, p_version, pg_temp.u(203), p_lines), p_claims)
$$;
create function pg_temp.ord(p_lines jsonb, p_id text default null, p_version int default null, n int default 1,
                            p_header text default null) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '''', '''', %L::jsonb, %L::jsonb)::text',
    pg_temp.u(101), p_id, p_version, pg_temp.u(203), p_lines, p_header))
$$;
-- what an answer names as missing, or the refusal itself
create function pg_temp.missing(p_answer text) returns text language sql as $$
  select case when p_answer like 'ERR %' then p_answer
              else coalesce((select string_agg(m, ',' order by i) from jsonb_array_elements_text(p_answer::jsonb -> 'missing')
                               with ordinality t(m, i)), case when p_answer::jsonb ? 'missing' then 'nothing' else 'not said' end) end
$$;
create function pg_temp.read(p_fn text, p_key text) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.%I(%L, %L)::text', p_fn, pg_temp.u(101), current_setting(p_key)))::jsonb
$$;
-- a call that names one document, by its short form
create function pg_temp.call(p_call text, p_key text, n int default 1) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.' || p_call, quote_literal(pg_temp.u(101)), quote_literal(current_setting(p_key))))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── a quote with one line without a price ──
do $$ begin perform set_config('t.a1', pg_temp.quote(jsonb_build_array(pg_temp.l('{"unit_price": ""}'))), false);
  perform set_config('t.q', coalesce(case when current_setting('t.a1') like '{%' then current_setting('t.a1')::jsonb ->> 'quote_id' end,
    pg_temp.u(999)::text), false); end $$;
select is(pg_temp.missing(current_setting('t.a1')), 'line_1_unit_price', 'a quote is saved without a price, and the save names it');
select is(pg_temp.read('customer_quote_v1', 't.q') #> '{revisions,0,missing}', '["line_1_unit_price"]'::jsonb,
  'read again, the quote still names what is missing');
select is(pg_temp.read('customer_quote_v1', 't.q') #> '{revisions,0,lines,0}' ? 'unit_price', false,
  'the price left out is stored as absent, not as 0');
select is(pg_temp.read('customer_quote_v1', 't.q') #>> '{revisions,0,lines,0,quantity}', '2', 'and what was typed is kept');
select is(pg_temp.read('customer_quote_v1', 't.q') #> '{revisions,0,totals}', 'null'::jsonb, 'the draft has no total');
select is((select r #> '{revisions,0,missing}' || jsonb_build_array(r #> '{revisions,0,totals}')
             from jsonb_array_elements(pg_temp.run_as(1, format('select public.customer_quotes_v1(%L)::text', pg_temp.u(101)))::jsonb) r),
  '["line_1_unit_price", null]'::jsonb, 'the list says the same, with no total');
select is(pg_temp.call('send_customer_quote_v1(%s, %s, 1, 1)::text', 't.q'), 'ERR DKQ06 line_1_unit_price',
  'an unfinished quote is not sent, and the refusal names the price');
select is((select q.status || ' ' || r.status || ' ' || coalesce(r.frozen::text, '-') from public.customer_quotes q
             join public.customer_quote_revisions r on r.quote_id = q.id where q.id::text = current_setting('t.q')), 'draft draft -',
  'the refused quote stays a draft, with nothing frozen');
select is(pg_temp.call('create_order_from_quote_v1(%s, %s)::text', 't.q'), 'ERR DKQ06 line_1_unit_price', 'no order is made from it');
select is(pg_temp.call('prepare_quote_conversion_v1(%s, %s, pg_temp.today(), pg_temp.today() + 30)::text', 't.q'),
  'ERR DKQ06 line_1_unit_price', 'no invoice is prepared from it');
select is(pg_temp.call('convert_customer_quote_v1(%s, %s, 1, gen_random_uuid())::text', 't.q'),
  'ERR DKQ06 line_1_unit_price', 'and none is issued');

-- ── everything that may be left out ──
select is(pg_temp.missing(pg_temp.quote('[{"supply": "general", "description": "  ", "quantity": "", "unit_price": "", "unit": {"code": "", "label": ""}},
  {"supply": "general"}]')),
  'line_1_description,line_1_quantity,line_1_unit_price,line_1_unit,line_2_description,line_2_quantity,line_2_unit_price,line_2_unit',
  'a line may be all empty, and each part is named');
select is(pg_temp.missing(pg_temp.quote(jsonb_build_array(pg_temp.l('{"supply": "goods"}')))), 'line_1_item',
  'a goods line may wait for its item');
select is(pg_temp.missing(pg_temp.quote('[]')), 'lines', 'a quote may be saved before its first line');
do $$ begin perform set_config('t.nounit', pg_temp.quote(jsonb_build_array(pg_temp.l(jsonb_build_object(
    'supply', 'goods', 'item_id', pg_temp.u(401), 'unit', '{"code": "", "label": ""}'::jsonb, 'unit_price', '', 'price_source', 'list')))), false); end $$;
select is(pg_temp.missing(current_setting('t.nounit')), 'line_1_unit_price,line_1_unit',
  'without a unit an item has no price: none is guessed');
select is(pg_temp.missing(pg_temp.quote(jsonb_build_array(pg_temp.l(jsonb_build_object(
    'supply', 'goods', 'item_id', pg_temp.u(401), 'unit_price', '', 'price_source', 'list'))))), 'nothing',
  'with its unit the item takes its configured price, as before');

-- ── an item that has variants, and none chosen yet ──
create function pg_temp.item(p_item int, p_other jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_array(pg_temp.l(jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(p_item), 'unit_price', '',
                                                        'price_source', 'list') || p_other))
$$;
do $$ begin perform set_config('t.v', pg_temp.quote(pg_temp.item(402, '{"unit_price": "10", "price_source": "manual"}')), false);
  perform set_config('t.vq', coalesce(case when current_setting('t.v') like '{%' then current_setting('t.v')::jsonb ->> 'quote_id' end,
    pg_temp.u(999)::text), false); end $$;
select is(pg_temp.missing(current_setting('t.v')), 'line_1_variant', 'a quote is saved before the variant is chosen, and names it');
select is(pg_temp.read('customer_quote_v1', 't.vq') #> '{revisions,0,missing}', '["line_1_variant"]'::jsonb, 'read again, it still does');
select is(pg_temp.call('send_customer_quote_v1(%s, %s, 1, 1)::text', 't.vq'), 'ERR DKQ06 line_1_variant', 'it is not sent so');
select is(pg_temp.call('create_order_from_quote_v1(%s, %s)::text', 't.vq'), 'ERR DKQ06 line_1_variant', 'and becomes no order');
select is(pg_temp.call('prepare_quote_conversion_v1(%s, %s, pg_temp.today(), pg_temp.today() + 30)::text', 't.vq'), 'ERR DKQ06 line_1_variant',
  'nor an invoice');
select is(pg_temp.missing(pg_temp.quote(pg_temp.item(402))), 'line_1_unit_price,line_1_variant',
  'variants that cost differently: no price is put in before one is chosen');
select is(pg_temp.missing(pg_temp.quote(pg_temp.item(402, '{"unit_price": "10"}'))), 'line_1_unit_price,line_1_variant',
  'nor is the item''s own price kept, which nobody typed');
select is(pg_temp.missing(pg_temp.quote(pg_temp.item(403))), 'line_1_variant', 'one price for all: the line has it before the variant is chosen');
do $$ begin perform set_config('t.v2', pg_temp.quote(pg_temp.item(402, jsonb_build_object('variant_id', pg_temp.u(501))),
  current_setting('t.vq'), 1), false); end $$;
select is(pg_temp.missing(current_setting('t.v2')) || ' ' || (pg_temp.read('customer_quote_v1', 't.vq') #>> '{revisions,0,lines,0,unit_price}'),
  'nothing 12', 'with its variant chosen the line takes the variant''s price');
select is(pg_temp.call('send_customer_quote_v1(%s, %s, 1, 2)::text', 't.vq') like '{%', true, 'and the quote is sent');
select is(pg_temp.quote(pg_temp.item(402, jsonb_build_object('variant_id', pg_temp.u(503)))), 'ERR DKQ06 line_1_variant',
  'a variant of another item is typed wrong and refused');
do $$ begin perform set_config('t.v', pg_temp.ord(pg_temp.item(402)), false);
  perform set_config('t.vo', coalesce(case when current_setting('t.v') like '{%' then current_setting('t.v')::jsonb ->> 'order_id' end,
    pg_temp.u(999)::text), false); end $$;
select is(pg_temp.missing(current_setting('t.v')), 'line_1_unit_price,line_1_variant', 'an order waits for its variant as well');
select is(pg_temp.call('confirm_customer_order_v1(%s, %s, 1, 1)::text', 't.vo'), 'ERR DKQ06 line_1_unit_price,line_1_variant', 'and is not confirmed so');
select is(pg_temp.call('prepare_order_invoice_v1(%s, %s, pg_temp.today(), pg_temp.today() + 30)::text', 't.vo'),
  'ERR DKQ06 line_1_unit_price,line_1_variant', 'nor invoiced');
select is(pg_temp.run_as(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, null, null, '''', '''', %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(203), pg_temp.item(402, '{"unit_price": "10"}'))), 'ERR DKI01 line_1_variant',
  'an invoice draft still asks for the variant at once');

-- ── what is typed wrong is refused as before ──
select is(pg_temp.quote(jsonb_build_array(pg_temp.l('{"unit_price": "12a"}'))), 'ERR DKQ06 line_1_unit_price', 'a letter in a price');
select is(pg_temp.quote(jsonb_build_array(pg_temp.l('{"quantity": "0"}'))), 'ERR DKQ06 line_1_quantity', 'a quantity of 0');
select is(pg_temp.quote(jsonb_build_array(pg_temp.l('{"unit_price": ""}'), pg_temp.l('{"quantity": "-1"}'))),
  'ERR DKQ06 line_2_quantity', 'a quantity below 0, and the price left out is not in the refusal');
select is(pg_temp.quote(jsonb_build_array(pg_temp.l(jsonb_build_object('description', repeat('x', 301))))),
  'ERR DKQ06 line_1_description', 'a text over its length');
select is(pg_temp.quote(jsonb_build_array(pg_temp.l('{"unit": {"code": "piece", "label": ""}}'))), 'ERR DKQ06 line_1_unit',
  'half a unit');
select is(pg_temp.quote(jsonb_build_array(pg_temp.l('{"unit": "piece"}'))), 'ERR DKQ06 line_1_unit', 'a unit that is none');
select is(pg_temp.quote(jsonb_build_array(pg_temp.l('{"supply": "goods", "item_id": "mug"}'))), 'ERR DKQ06 line_1_item',
  'an item that is none');
select is(pg_temp.quote(jsonb_build_array(pg_temp.l(jsonb_build_object('service_id', pg_temp.u(998))))), 'ERR DKQ06 line_1_service',
  'a service of another business');
select is(pg_temp.quote(jsonb_build_array(pg_temp.l('{"requested_on": "2020-01-01"}'))), 'ERR DKQ06 line_1_requested_on',
  'a day out of range');
select is(pg_temp.quote((select jsonb_agg(pg_temp.l()) from generate_series(1, 101))), 'ERR DKQ06 lines_too_many', '101 lines');
select is(pg_temp.quote('{}'), 'ERR DKQ06 lines', 'lines that are no list');

-- ── completed, sent, amended ──
select is(pg_temp.missing(pg_temp.quote(jsonb_build_array(pg_temp.l()), current_setting('t.q'), 1)), 'nothing',
  'the draft is completed and nothing is missing');
select is(pg_temp.call('create_order_from_quote_v1(%s, %s)::text', 't.q'), 'ERR DKQ03',
  'a complete draft is refused as before: only an accepted quote becomes an order');
select is(pg_temp.call('send_customer_quote_v1(%s, %s, 1, 2)::text', 't.q') like '{%', true, 'the completed quote is sent');
select is(pg_temp.read('customer_quote_v1', 't.q') #> '{revisions,0,missing}', '[]'::jsonb, 'a sent quote misses nothing');
do $$ begin perform pg_temp.call('amend_customer_quote_v1(%s, %s)::text', 't.q'); end $$;
select is(pg_temp.missing(pg_temp.quote(jsonb_build_array(pg_temp.l('{"quantity": ""}')), current_setting('t.q'), 1)),
  'line_1_quantity', 'the amendment of a sent quote may be unfinished too');
select is(pg_temp.call('send_customer_quote_v1(%s, %s, 2, 2)::text', 't.q'), 'ERR DKQ06 line_1_quantity', 'and is not sent so');
select is((pg_temp.read('customer_quote_v1', 't.q') #>> '{revisions,0,totals,total_cents}'), '5760', 'what was sent stands');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys((pg_temp.quote(jsonb_build_array(pg_temp.l())))::jsonb - 'missing') k),
  'quote_id,revision,version', 'an app that sends complete lines gets the answer it knows, with one key more');

-- ── an order ──
do $$ begin perform set_config('t.a2', pg_temp.ord(jsonb_build_array(pg_temp.l('{"unit_price": ""}'),
    pg_temp.l(jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(401), 'quantity', '')))), false);
  perform set_config('t.o', coalesce(case when current_setting('t.a2') like '{%' then current_setting('t.a2')::jsonb ->> 'order_id' end,
    pg_temp.u(999)::text), false); end $$;
select is(pg_temp.missing(current_setting('t.a2')), 'line_1_unit_price,line_2_quantity', 'an order is saved unfinished, and the save names what is missing');
select is(pg_temp.read('customer_order_v1', 't.o') #> '{revisions,0,missing}', '["line_1_unit_price", "line_2_quantity"]'::jsonb,
  'read again, the order names it too');
select is(pg_temp.read('customer_order_v1', 't.o') #> '{revisions,0,totals}', 'null'::jsonb, 'and has no total');
select is(pg_temp.call('confirm_customer_order_v1(%s, %s, 1, 1)::text', 't.o'), 'ERR DKQ06 line_1_unit_price,line_2_quantity',
  'an unfinished order is not confirmed');
select is(pg_temp.call('prepare_order_invoice_v1(%s, %s, pg_temp.today(), pg_temp.today() + 30)::text', 't.o'),
  'ERR DKQ06 line_1_unit_price,line_2_quantity', 'no invoice is prepared from it');
select is(pg_temp.call('invoice_customer_order_v1(%s, %s, 1, gen_random_uuid())::text', 't.o'),
  'ERR DKQ06 line_1_unit_price,line_2_quantity', 'and none is issued');
select is(pg_temp.call('deliver_goods_v1(%s, ''order'', %s, ''[{"line_id": "00000000-0000-4000-8000-000000000001", "quantity": "1"}]'', gen_random_uuid())::text', 't.o')
  like 'ERR %', true, 'no goods leave for it');
select is(pg_temp.run_as(1, format('select public.order_backlog_v1(%L)::text', pg_temp.u(101))), '[]', 'the backlog answers without it');
select is((select count(*)::int from public.stock_outlook(pg_temp.u(101)) where promised <> 0), 0, 'and no goods are promised for it');
select is(pg_temp.ord(jsonb_build_array(pg_temp.l('{"unit_price": "x"}')), current_setting('t.o'), 1), 'ERR DKQ06 line_1_unit_price',
  'a price typed wrong is refused on an order too');
select is(pg_temp.missing(pg_temp.ord(jsonb_build_array(pg_temp.l(), pg_temp.l(jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(401)))),
  current_setting('t.o'), 1)), 'nothing', 'the order is completed');
select is(pg_temp.call('confirm_customer_order_v1(%s, %s, 1, 2)::text', 't.o') like '{%', true, 'and confirmed');

-- ── a return may be unfinished: it names the line and not yet how many ──
do $$ begin perform set_config('t.ret', pg_temp.ord(jsonb_build_array(pg_temp.l(jsonb_build_object('quantity', '',
    'supply', 'goods', 'item_id', pg_temp.u(401), 'line_id', pg_temp.read('customer_order_v1', 't.o') #> '{revisions,0,lines,1,commercial,line_id}'))),
    null, null, 1, jsonb_build_object('order_type', 'return', 'returns_order_id', current_setting('t.o'))::text), false);
  perform set_config('t.r', coalesce(case when current_setting('t.ret') like '{%' then current_setting('t.ret')::jsonb ->> 'order_id' end,
    pg_temp.u(999)::text), false); end $$;
select is(pg_temp.missing(current_setting('t.ret')), 'line_1_quantity', 'a return is saved without its quantity');
select is(pg_temp.call('confirm_customer_order_v1(%s, %s, 1, 1)::text', 't.r'), 'ERR DKQ06 line_1_quantity', 'and is not confirmed so');

-- ── an order made from an accepted quote ──
do $$ declare v text; begin
  perform set_config('t.q2', pg_temp.quote(jsonb_build_array(pg_temp.l()))::jsonb ->> 'quote_id', false);
  perform pg_temp.call('send_customer_quote_v1(%s, %s, 1, 1)::text', 't.q2');
  update public.customer_quotes set status = 'accepted' where id::text = current_setting('t.q2');
  insert into public.customer_quote_decisions (quote_id, workspace_id, revision_id, decision, decided_on, source, evidence, recorded_by_member_id)
    select q.id, q.workspace_id, r.id, 'accepted', public.workspace_today(q.workspace_id), 'email', 'their mail', pg_temp.u(201)
      from public.customer_quotes q join public.customer_quote_revisions r on r.quote_id = q.id where q.id::text = current_setting('t.q2');
  v := pg_temp.call('create_order_from_quote_v1(%s, %s)::text', 't.q2');
  perform set_config('t.o2', coalesce(case when v like '{%' then v::jsonb ->> 'order_id' end, pg_temp.u(999)::text), false); end $$;
select is(pg_temp.missing(pg_temp.ord((select jsonb_build_array((r.lines -> 0) - 'origin' || '{"unit_price": ""}') from public.customer_order_revisions r
    where r.order_id::text = current_setting('t.o2')), current_setting('t.o2'), 1)), 'line_1_unit_price',
  'an order made from a quote may be left unfinished');
select is(pg_temp.call('confirm_customer_order_v1(%s, %s, 1, 2)::text', 't.o2'), 'ERR DKQ06 line_1_unit_price', 'and is not confirmed so');

-- ── somebody without the right, and an assistant ──
select is(pg_temp.quote(jsonb_build_array(pg_temp.l('{"unit_price": ""}')), null, null, 3), 'ERR P0001',
  'a member who may not issue saves no draft');
select is(pg_temp.call('customer_quote_v1(%s, %s)::text', 't.q', 3), 'ERR DKN01', 'and reads none');
select is(pg_temp.quote(jsonb_build_array(pg_temp.l('{"unit_price": ""}')), null, null, 1, '{"client_id": "assistant"}'), 'ERR DKQ07',
  'an assistant saves no draft');
select * from finish();
rollback;
