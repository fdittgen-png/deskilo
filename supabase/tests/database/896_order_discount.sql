-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The discount on an order (1271): it stands in place of the customer's negotiated price, is taken once from the list
-- price through every save, amendment and confirmation, leaves typed prices and lines without a list price alone, is
-- judged by its shape and by the business's maximum, and is what the totals and the invoice are made of. Rolled back.
begin;
select plan(45);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00008960' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the business: workspace_today is not the caller's to execute, so the fixture reads it as its owner
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- the answer of [p_sql] as user n, or ERR, the code and its detail
create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
end $f$;
-- a billing customer of the business, made by its issuer
create function pg_temp.customer(p_company text) returns text language sql as $$
  select pg_temp.as_user(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
                       'country_code', 'FR', 'vat_id', 'FR12345678901')))
$$;
-- a negotiation of customer [p_key], stored as the decision leaves it
create function pg_temp.deal(p_key text, p_percent numeric, p_items jsonb, p_status text default 'active', p_from int default -30)
returns void language sql as $$
  insert into public.price_negotiations (workspace_id, member_id, discount_percent, items, valid_from, status)
  values (pg_temp.u(101), current_setting(p_key)::uuid, p_percent, jsonb_build_object('services', p_items), pg_temp.today() + p_from, p_status);
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'orderdiscount8960-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
select pg_temp.u(100 + n), 'Discounted orders ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n),
       '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "services": true, "stockManagement": true, "priceNegotiations": true}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{}' from generate_series(1, 2) n;
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where vat_regime_confirmed_at is null;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(n), true, true, 'active', '2026-01-01' from generate_series(1, 2) n;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;

insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true);
-- services whose list price less a percentage does not end on a cent
insert into public.services (id, workspace_id, name, price_cents, active, stockable) values
  (pg_temp.u(402), pg_temp.u(101), 'Coaching', 10000, true, false),
  (pg_temp.u(411), pg_temp.u(101), 'Print', 999, true, false),
  (pg_temp.u(412), pg_temp.u(101), 'Scan', 1005, true, false),
  (pg_temp.u(413), pg_temp.u(101), 'Copy', 333, true, false);

-- a line of [p_item] (401 goods, another number a service, null neither) at the price typed or shown, with [p_more] of its keys
create function pg_temp.line(p_item int, p_price text, p_more jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('description', 'Line', 'quantity', '1', 'unit_price', p_price, 'basis', 'gross',
    'supply', case when p_item = 401 then 'goods' else 'general' end, 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
    || case when p_item is null then '{}'::jsonb when p_item = 401 then jsonb_build_object('item_id', pg_temp.u(401))
            else jsonb_build_object('service_id', pg_temp.u(p_item)) end
    || p_more
$$;
create function pg_temp.draft(p_order text) returns public.customer_order_revisions language sql as $$
  select * from public.customer_order_revisions where order_id = p_order::uuid and status = 'draft'
$$;
create function pg_temp.quote_draft(p_quote text) returns public.customer_quote_revisions language sql as $$
  select * from public.customer_quote_revisions where quote_id = p_quote::uuid and status = 'draft'
$$;
create function pg_temp.save_quote(p_quote text, p_lines jsonb) returns text language plpgsql as $f$
begin
  return pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, %L, %s, %L, null, null, '', '', '', %L::jsonb) ->> 'quote_id'$s$,
    pg_temp.u(101), p_quote, coalesce((pg_temp.quote_draft(p_quote)).draft_version::text, 'null'), current_setting('c.id'),
    p_lines::text));
end $f$;
-- [p_lines] as price|basis|source|list|percent, in their order
create function pg_temp.shown(p_lines jsonb) returns text language sql as $$
  select string_agg(concat_ws('|', e ->> 'unit_price', e ->> 'basis', e ->> 'price_source', coalesce(e ->> 'list_unit_price', '-'),
                              coalesce(e ->> 'discount_percent', '-')), ' ' order by i)
    from jsonb_array_elements(p_lines) with ordinality t(e, i)
$$;
create function pg_temp.prices(p_order text) returns text language sql as $$ select pg_temp.shown((pg_temp.draft(p_order)).lines) $$;
create function pg_temp.confirm(p_order text) returns text language sql as $$
  select pg_temp.as_user(1, format('select (public.confirm_customer_order_v1(%L, %L, %s, %s) ->> ''replayed'')', pg_temp.u(101), p_order,
    (pg_temp.draft(p_order)).revision, (pg_temp.draft(p_order)).draft_version))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$ begin
  perform set_config('c.id', pg_temp.customer('Atelier Lumi'), false);
  perform pg_temp.deal('c.id', null, jsonb_build_object(pg_temp.u(401), 850, pg_temp.u(402), 8500));
end $setup$;

-- ── saving with a discount ──
-- saves [p_lines] on order [p_order] (null: a new one) with the header [p_header]; the order's id, or the refusal
create function pg_temp.save(p_order text, p_lines jsonb, p_header jsonb) returns text language plpgsql as $f$
begin
  return pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, pg_temp.today(), null, '', '', %L::jsonb, %L::jsonb) ->> 'order_id'$s$,
    pg_temp.u(101), p_order, coalesce((pg_temp.draft(p_order)).draft_version::text, 'null'), current_setting('c.id'), p_lines::text,
    p_header::text));
end $f$;
-- the draft of [p_order] saved again as it is, with [p_header], and [p_new] lines added
create function pg_temp.resave(p_order text, p_header jsonb, p_new jsonb default '[]') returns text language sql as $$
  select pg_temp.save(p_order, (pg_temp.draft(p_order)).lines || p_new, p_header)
$$;
create function pg_temp.less(p_percent text) returns jsonb language sql as $$ select jsonb_build_object('discount_percent', p_percent) $$;
create function pg_temp.amend(p_order text) returns text language sql as $$
  select pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), p_order))
$$;
-- the configured price as the editor asks for it, for item or service [p_item] at the discount [p_percent]
create function pg_temp.asked(p_item int, p_percent text) returns text language sql as $$
  select pg_temp.as_user(1, format('select public.order_line_price_v1(%L, %L, %L, null, ''piece'', 1, null, null, %s)::text',
    pg_temp.u(101), current_setting('c.id'), pg_temp.u(p_item), p_percent))
$$;
-- what the reader is told of the newest revision's lines: how many keep an accepted price, and the prices replaced
create function pg_temp.told(p_order text) returns text language sql as $$
  select jsonb_array_length(r -> 'accepted_lines') || '|' || coalesce((
           select string_agg(coalesce(p ->> 'negotiated_unit_price', '-'), ' ' order by p ->> 'negotiated_unit_price')
             from jsonb_each(r -> 'line_prices') x(k, p)), '')
    from (select pg_temp.as_user(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_order))::jsonb
                 -> 'revisions' -> -1) t(r)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── in place of the negotiated price (list 10.00, agreed 8.50) ──
do $a$ begin
  perform set_config('o.a', pg_temp.save(null, jsonb_build_array(pg_temp.line(401, '1', '{"price_source": "list"}')), pg_temp.less('5')), false);
end $a$;
select is(pg_temp.prices(current_setting('o.a')), '9.5|gross|order_discount|10|5', '5 % off the list price stands in place of the agreed one');
select is(pg_temp.told(current_setting('o.a')), '0|8.5', 'the reader is told what was agreed');
do $b$ begin perform pg_temp.resave(current_setting('o.a'), pg_temp.less('5')); perform pg_temp.resave(current_setting('o.a'), pg_temp.less('5')); end $b$;
select is(pg_temp.prices(current_setting('o.a')), '9.5|gross|order_discount|10|5', 'saved again and again, it is taken off once');
do $c$ begin perform pg_temp.resave(current_setting('o.a'), pg_temp.less('20')); end $c$;
select is(pg_temp.prices(current_setting('o.a')), '8|gross|order_discount|10|20', 'another percentage is taken from the list price too');
do $d$ begin perform pg_temp.resave(current_setting('o.a'), '{}'); perform pg_temp.resave(current_setting('o.a'), null); end $d$;
select is(pg_temp.prices(current_setting('o.a')) || ' ' || ((pg_temp.draft(current_setting('o.a'))).header ->> 'discount_percent'),
  '8|gross|order_discount|10|20 20', 'an app that sends no discount leaves the stored one');
do $e$ begin perform pg_temp.resave(current_setting('o.a'), '{"discount_percent": null}'); end $e$;
select is(pg_temp.prices(current_setting('o.a')), '8.5|gross|negotiated_price|10|-', 'cleared, the line has the agreed price again');
select is((pg_temp.draft(current_setting('o.a'))).header ? 'discount_percent', false, 'and the header names no discount');

-- ── the lines it leaves alone ──
do $f$ begin
  perform set_config('o.b', pg_temp.save(null, jsonb_build_array(pg_temp.line(401, '7', '{"price_source": "manual"}'), pg_temp.line(null, '12.345'),
    pg_temp.line(401, '30', '{"price_source": "list", "unit": {"code": "box", "label": "box", "un_ece_code": "BX"}}'),
    pg_temp.line(401, '1', '{"price_source": "list"}')), pg_temp.less('10')), false);
end $f$;
select is(pg_temp.prices(current_setting('o.b')),
  '7|gross|manual|-|- 12.345|gross|none|-|- 30|gross|none|-|- 9|gross|order_discount|10|10',
  'a typed price, a line of nothing in the catalogue and one without a list price stay');

-- ── rounding ──
do $g$ begin
  perform set_config('o.c', pg_temp.save(null, jsonb_build_array(pg_temp.line(411, '1', '{"price_source": "list"}'),
    pg_temp.line(412, '1', '{"price_source": "list"}'), pg_temp.line(413, '1', '{"price_source": "list"}')), pg_temp.less('12.5')), false);
end $g$;
select is(pg_temp.prices(current_setting('o.c')),
  '8.74|gross|order_discount|9.99|12.5 8.79|gross|order_discount|10.05|12.5 2.91|gross|order_discount|3.33|12.5',
  'each price is rounded to the cent');
do $h$ begin perform pg_temp.resave(current_setting('o.c'), pg_temp.less('50')); end $h$;
select is(pg_temp.prices(current_setting('o.c')),
  '5|gross|order_discount|9.99|50 5.03|gross|order_discount|10.05|50 1.67|gross|order_discount|3.33|50', 'half a cent is rounded up');

-- ── what is a discount ──
select is(pg_temp.resave(current_setting('o.a'), pg_temp.less(x.sent)), 'ERR DKQ06 discount_percent', x.sent || ' is no discount')
  from (values ('-1'), ('100.01'), ('5.123'), ('five'), ('')) x(sent);
select is(pg_temp.resave(current_setting('o.a'), '{"discount_percent": true}'), 'ERR DKQ06 discount_percent', 'nor is a word that is no text');
do $i$ begin perform pg_temp.resave(current_setting('o.a'), '{"discount_percent": 12.50}'); end $i$;
select is((pg_temp.draft(current_setting('o.a'))).header -> 'discount_percent', '"12.5"'::jsonb, 'a number is kept as its decimal text');
do $j$ begin perform pg_temp.resave(current_setting('o.a'), pg_temp.less('100')); end $j$;
select is(pg_temp.prices(current_setting('o.a')), '0|gross|order_discount|10|100', 'all of it may be given');
do $k$ begin perform pg_temp.resave(current_setting('o.a'), pg_temp.less('0')); end $k$;
select is(pg_temp.prices(current_setting('o.a')), '10|gross|order_discount|10|0', 'and none at all: the list price, not the agreed one');

-- ── the question of the editor ──
select is(pg_temp.asked(401, '5')::jsonb - 'found' - 'basis',
  '{"unit_price": "9.5", "list_unit_price": "10", "discount_percent": "5", "agreed_from": null, "source": "order_discount", "negotiated_unit_price": "8.5"}'::jsonb,
  'the editor is answered the price the save will store, and the agreed one');
select is(pg_temp.asked(411, '5')::jsonb -> 'negotiated_unit_price', 'null'::jsonb, 'nothing agreed is nothing to tell');
select is(pg_temp.asked(401, 'null')::jsonb ->> 'unit_price', '8.5', 'without a discount the answer is as before');
select is(pg_temp.asked(401, '101'), 'ERR DKQ06 discount_percent', 'a discount out of range is refused');

-- ── totals, the confirmation and the invoice ──
do $l$ begin
  perform set_config('o.d', pg_temp.save(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list", "quantity": "3"}'),
    pg_temp.line(411, '1', '{"price_source": "list"}'), pg_temp.line(null, '20')), pg_temp.less('5')), false);
end $l$;
select is(pg_temp.confirm(current_setting('o.d')), 'false', 'a discounted order is confirmed');
create function pg_temp.in_force(p_order text) returns public.customer_order_revisions language sql as $$
  select * from public.customer_order_revisions where order_id = p_order::uuid and status = 'confirmed' and superseded_at is null
$$;
-- 3 x 95.00 + 9.49 + 20.00
select is((pg_temp.in_force(current_setting('o.d'))).frozen #>> '{totals,total_cents}', '31449', 'its total is the sum of the discounted lines');
select is((select sum((e #>> '{commercial,amounts,net_minor}')::int + (e #>> '{commercial,amounts,tax_minor}')::int)::text
             from jsonb_array_elements((pg_temp.in_force(current_setting('o.d'))).frozen -> 'lines') e), '31449', 'their VAT included');
select is((pg_temp.in_force(current_setting('o.d'))).frozen #>> '{header,discount_percent}', '5', 'the discount is frozen with the header');
do $m$ begin
  perform set_config('p.d', pg_temp.as_user(1, format('select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text',
    pg_temp.u(101), current_setting('o.d'))), false);
  perform set_config('i.d', pg_temp.as_user(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101),
    current_setting('o.d'), current_setting('p.d')::jsonb ->> 'draft_revision', pg_temp.u(901))), false);
end $m$;
select is((select total_cents::text from public.invoices where id = (current_setting('i.d')::jsonb ->> 'invoice_id')::uuid), '31449',
  'the invoice comes to what the order froze');

-- ── an amendment ──
do $n$ begin
  perform set_config('o.e', pg_temp.save(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list"}'),
    pg_temp.line(411, '7', '{"price_source": "manual"}')), pg_temp.less('5')), false);
  perform pg_temp.confirm(current_setting('o.e'));
  update public.services set price_cents = 12000 where id = pg_temp.u(402);
  perform pg_temp.amend(current_setting('o.e'));
end $n$;
select is((pg_temp.draft(current_setting('o.e'))).header ->> 'discount_percent', '5', 'an amendment carries the discount');
do $o$ begin perform pg_temp.resave(current_setting('o.e'), pg_temp.less('5.00')); end $o$;
select is(pg_temp.prices(current_setting('o.e')), '95|gross|order_discount|100|5 7|gross|manual|-|-',
  'the discount unchanged, the confirmed price stays, taken off once');
select is(pg_temp.told(current_setting('o.e')), '1|85 -', 'and the reader is told it is kept');
do $p$ begin perform pg_temp.resave(current_setting('o.e'), pg_temp.less('10')); end $p$;
select is(pg_temp.prices(current_setting('o.e')), '108|gross|order_discount|120|10 7|gross|manual|-|-',
  'another discount prices the line again from the list price of the day, and no typed one');
select is(pg_temp.confirm(current_setting('o.e')), 'false', 'the amendment is confirmed');
do $q$ begin
  perform pg_temp.amend(current_setting('o.e'));
  perform pg_temp.resave(current_setting('o.e'), null, jsonb_build_array(pg_temp.line(412, '1', '{"price_source": "list"}')));
end $q$;
select is(pg_temp.prices(current_setting('o.e')), '108|gross|order_discount|120|10 7|gross|manual|-|- 9.05|gross|order_discount|10.05|10',
  'amended once more, the kept price is not reduced again and a new line takes the discount');
do $r$ begin perform pg_temp.resave(current_setting('o.e'), '{"discount_percent": null}'); end $r$;
select is(pg_temp.prices(current_setting('o.e')), '85|gross|negotiated_price|120|- 7|gross|manual|-|- 10.05|gross|list|10.05|-',
  'cleared, the lines take the configured prices of the day');

-- given to an order confirmed without one
do $s$ begin
  update public.services set price_cents = 10000 where id = pg_temp.u(402);
  perform set_config('o.f', pg_temp.save(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list"}')), null), false);
  perform pg_temp.confirm(current_setting('o.f'));
  perform pg_temp.amend(current_setting('o.f'));
  perform pg_temp.resave(current_setting('o.f'), pg_temp.less('5'));
end $s$;
select is(pg_temp.prices(current_setting('o.f')), '95|gross|order_discount|100|5', 'a discount given in an amendment replaces the confirmed agreed price');

-- two percentages that round to one price
do $t$ begin
  perform set_config('o.g', pg_temp.save(null, jsonb_build_array(pg_temp.line(413, '1', '{"price_source": "list"}')), pg_temp.less('5')), false);
  perform pg_temp.confirm(current_setting('o.g'));
  perform pg_temp.amend(current_setting('o.g'));
  perform pg_temp.resave(current_setting('o.g'), pg_temp.less('5.01'));
  perform pg_temp.resave(current_setting('o.g'), pg_temp.less('5.01'));
end $t$;
select is(pg_temp.prices(current_setting('o.g')), '3.16|gross|order_discount|3.33|5.01', 'the line says the percentage it was priced with, not the confirmed one');

-- ── a list price that moved before the confirmation ──
do $u$ begin
  perform set_config('o.h', pg_temp.save(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list"}')), pg_temp.less('5')), false);
  update public.services set price_cents = 11000 where id = pg_temp.u(402);
end $u$;
select is(pg_temp.confirm(current_setting('o.h')), 'ERR DKQ13 line_1_unit_price:95:104.5', 'the confirmation compares the discounted prices');
do $v$ begin perform pg_temp.resave(current_setting('o.h'), null); end $v$;

-- ── the most the business allows ──
do $w$ begin
  insert into public.setting_values (scope, workspace_id, key, value)
  values ('workspace', pg_temp.u(101), 'sales.max_order_discount_percent', '4'::jsonb);
end $w$;
select is(pg_temp.confirm(current_setting('o.h')), 'ERR DKQ14 discount_percent:4', 'a maximum lowered since the save stops the confirmation');
select is(pg_temp.resave(current_setting('o.h'), pg_temp.less('4.01')), 'ERR DKQ14 discount_percent:4', 'a discount above it is refused');
select is(pg_temp.resave(current_setting('o.h'), pg_temp.less('4')), current_setting('o.h'), 'the maximum itself is allowed');
do $x$ begin
  perform pg_temp.as_user(1, format('select public.discard_customer_order_draft_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.e')));
  perform pg_temp.amend(current_setting('o.e'));
end $x$;
select is(pg_temp.resave(current_setting('o.e'), null), current_setting('o.e'), 'the discount an order was confirmed with stays allowed in its amendment');
select is(pg_temp.confirm(current_setting('o.e')), 'false', 'which is confirmed with it');

-- ── a quote has none; the order made from it may take one ──
do $y$ begin
  perform set_config('q.a', pg_temp.save_quote(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "order_discount"}'))), false);
  perform set_config('q.shown', pg_temp.shown((pg_temp.quote_draft(current_setting('q.a'))).lines), false);
  perform pg_temp.as_user(1, format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), current_setting('q.a'),
    (pg_temp.quote_draft(current_setting('q.a'))).draft_version));
  perform pg_temp.as_user(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), current_setting('q.a')));
  perform set_config('o.q', pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$,
    pg_temp.u(101), current_setting('q.a'))), false);
end $y$;
select is(current_setting('q.shown'), '85|gross|negotiated_price|110|-', 'a quote is priced as before');
do $z$ begin perform pg_temp.resave(current_setting('o.q'), pg_temp.less('4')); end $z$;
select is(pg_temp.prices(current_setting('o.q')), '105.6|gross|order_discount|110|4', 'a discount on the order made from it replaces the quoted price');

select * from finish();
rollback;
