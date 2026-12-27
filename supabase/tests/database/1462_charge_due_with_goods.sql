-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The VAT of a delivery charge falls due with the goods it goes with, in the return and in the books; a charge that is a
-- service of its own waits for the payment. Each invoice comes from a real order and is then dated 29 December 2026 and paid
-- on 8 January 2027. Closing the rest shares the amount of a charge again over what was delivered. Rolled back.
begin;
select plan(56);


create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001462' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the business: workspace_today is not the caller's to execute, so the fixture reads it as its owner
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- the answer of [p_sql] as user n, or ERR, the code and its detail
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}'::jsonb) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::jsonb || p_claims)::text, true);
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
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then p_answer else 'ok' end
$$;
create function pg_temp.loc(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = p_code
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'chargedue' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 the owner of business 101; 2 a coworker there without any right; 3 an administrator there who issues invoices only;
-- 4 the owner of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(100 + n), 'Charge due ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 1 then 1 else 4 end),
       '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
         "goodsDelivery": true, "billingCustomers": true, "salesOrders": true, "configurableSettings": true,
         "deliveryCharges": true, "invoiceCreditNotes": true, "moneyTab": true, "accountingBook": true, "vatManagement": true, "vatDeclarations": true}',
       '{"admin": ["manageStock", "issueInvoices"]}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas' from generate_series(1, 2) n;
update public.workspaces set vat_regime_confirmed_at = now() where vat_regime_confirmed_at is null;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
       (pg_temp.u(302), pg_temp.u(101), 'Reduced 5.5 %', 5.5, 'S', false, true, '2000-01-01'),
       (pg_temp.u(303), pg_temp.u(101), 'Middle 10 %', 10, 'S', false, true, '2000-01-01'),
       (pg_temp.u(304), pg_temp.u(102), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
-- the items carry their rate themselves: 401 the default one, 402 5.5 %, 403 10 %
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, vat_rate_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true, null),
  (pg_temp.u(402), pg_temp.u(101), 'Tea', 1000, true, 'piece', 'none', true, pg_temp.u(302)),
  (pg_temp.u(403), pg_temp.u(101), 'Biscuits', 1000, true, 'piece', 'none', true, pg_temp.u(303));
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

create function pg_temp.customer(n int, ws int, p_company text, p_country text, p_vat text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(ws),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
                       'country_code', p_country, 'vat_id', p_vat)))
$$;
do $fixture$
begin
  perform pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(901),
    (select jsonb_agg(jsonb_build_object('item_id', pg_temp.u(n), 'quantity', '100',
              'from', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = 'supplier'
                        order by created_datetime limit 1),
              'to', pg_temp.loc('MAIN'))) from generate_series(401, 403) n), 'receipt'));
  perform set_config('g.id', pg_temp.run_as(1, format('select public.save_customer_group_v1(%L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(902), '{"code": "SHOP", "name": "Shops"}'))::jsonb ->> 'id', false);
  perform set_config('c.a', pg_temp.customer(1, 101, 'Grouped SARL', 'FR', 'FR12345678901'), false);
  perform set_config('c.de', pg_temp.customer(1, 101, 'Nachbar GmbH', 'DE', 'DE123456789'), false);
  perform set_config('c.b', pg_temp.customer(4, 102, 'Elsewhere SARL', 'FR', 'FR12345678901'), false);
  perform pg_temp.run_as(1, format('select public.set_customer_group_v1(%L, %L, %L)::text', pg_temp.u(101),
    current_setting('c.a'), current_setting('g.id')));
end $fixture$;

-- ── the helpers ──
-- a goods line of item n at [p_price], or a line of a service; [p_more] adds or replaces keys
create function pg_temp.goods(n int, p_price text, p_more jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('description', 'Goods ' || n, 'quantity', '1', 'unit_price', p_price, 'price_source', 'manual',
    'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(n), 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')) || p_more
$$;
create function pg_temp.service(p_price text, p_more jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select pg_temp.goods(401, p_price) - 'item_id' || '{"supply": "general", "description": "Advice"}'::jsonb || p_more
$$;
-- a typed charge of the code [p_code]
create function pg_temp.typed(p_code text, p_price text, p_more jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('description', 'Typed ' || p_code, 'unit_price', p_price, 'basis', 'net', 'supply', 'general',
                            'charge', jsonb_build_object('code', p_code, 'auto', false)) || p_more
$$;
-- saves the code [p_code] (its id and revision taken from the row where it has one) as user n of business ws
create function pg_temp.set_code(p_code text, p_more jsonb default '{}'::jsonb, n int default 1, ws int default 101)
returns text language plpgsql as $f$
declare v jsonb;
begin
  select jsonb_build_object('id', c.id, 'revision', c.revision) into v
    from public.charge_codes c where c.workspace_id = pg_temp.u(ws) and c.code = p_code;
  return pg_temp.run_as(n, format('select public.save_charge_code_v1(%L, %L, %L::jsonb)::text', pg_temp.u(ws), gen_random_uuid(),
    coalesce(v, '{}'::jsonb) || jsonb_build_object('code', p_code, 'label', 'Freight ' || p_code, 'vat_mode', 'follow',
      'auto', 'per_order', 'amount_minor', 1000, 'free_from_minor', null, 'active', true) || p_more));
end $f$;
create function pg_temp.draft_version(p_order text) returns integer language sql stable as $$
  select r.draft_version from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'
$$;
-- saves a draft of [p_order] (null: a new one) for the customer named by the setting [p_customer], delivered unless the
-- header says otherwise; the server's answer
create function pg_temp.save(p_order text, p_lines jsonb, p_header jsonb default '{}'::jsonb, p_customer text default 'c.a')
returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '', '', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_order, pg_temp.draft_version(p_order), current_setting(p_customer), p_lines,
    '{"delivery_mode": "delivered", "addresses": {"delivery": {"source": "customer"}}}'::jsonb || p_header))
$$;
-- the newest lines of [p_order]
create function pg_temp.lines(p_order text) returns jsonb language sql stable as $$
  select r.lines from public.customer_order_revisions r where r.order_id = p_order::uuid order by r.revision desc limit 1
$$;
-- the charges among [p_lines], one after the other: amount@rate, with + for an automatic one
create function pg_temp.charges(p_lines jsonb) returns text language sql stable as $$
  select coalesce(string_agg(case when (e #>> '{charge,auto}')::boolean then '+' else '' end || coalesce(e ->> 'unit_price', '?') || '@'
           || coalesce((select trim_scale(v.percent)::text from public.vat_rates v where v.id = (e ->> 'vat_rate_id')::uuid), '-'),
           ' ' order by i), 'none')
    from jsonb_array_elements(p_lines) with ordinality t(e, i) where e ? 'charge'
$$;
-- a new order of [p_lines]: its charges, or the refusal; the order's id stays in the setting o.last
create function pg_temp.made(p_lines jsonb, p_header jsonb default '{}'::jsonb, p_customer text default 'c.a')
returns text language plpgsql as $f$
declare v text := pg_temp.save(null, p_lines, p_header, p_customer);
begin
  if v not like '{%' then return v; end if;
  perform set_config('o.last', v::jsonb ->> 'order_id', false);
  return pg_temp.charges(pg_temp.lines(current_setting('o.last')));
end $f$;
-- the lines [p_lines] without what [p_drop] names, as an app that does not know the key sends them back
create function pg_temp.without(p_lines jsonb, p_drop text) returns jsonb language sql immutable as $$
  select jsonb_agg(e - p_drop order by i) from jsonb_array_elements(p_lines) with ordinality t(e, i)
$$;
create function pg_temp.confirm(p_order text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101), p_order,
      r.revision, r.draft_version))
    from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'
$$;
-- what an amount list adds up to: net/VAT/total
create function pg_temp.sums(p_totals jsonb) returns text language sql immutable as $$
  select (select sum((t ->> 'net_cents')::int) || '/' || sum((t ->> 'vat_cents')::int)
            from jsonb_array_elements(p_totals -> 'vat_totals') t) || '/' || (p_totals ->> 'total_cents')
$$;
create function pg_temp.frozen_sums(p_order text) returns text language sql stable as $$
  select pg_temp.sums(r.frozen -> 'totals') from public.customer_order_revisions r
   where r.order_id = p_order::uuid and r.status = 'confirmed' and r.superseded_at is null
$$;
-- the lines of [p_order] delivered in the quantities [p_qty], by item number
create function pg_temp.deliver(p_order text, p_qty jsonb) returns text language sql as $$
  select pg_temp.code(pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), p_order,
    (select jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id', 'quantity', p_qty ->> right(l ->> 'item_id', 3)))
       from jsonb_array_elements(pg_temp.lines(p_order)) l where p_qty ? right(l ->> 'item_id', 3)), gen_random_uuid())))
$$;
-- a confirmed order of [p_lines]: its id
create function pg_temp.ordered(p_lines jsonb) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.save(null, p_lines)::jsonb ->> 'order_id';
  perform pg_temp.confirm(v);
  return v;
end $f$;
-- the order [p_order] invoiced: the invoice's id
create function pg_temp.invoiced(p_order text) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_order, pg_temp.today(), pg_temp.today() + 30));
  if v like 'ERR%' then return v; end if;
  v := pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), p_order, v::jsonb ->> 'draft_revision', gen_random_uuid()));
  return case when v like 'ERR%' then v else v::jsonb ->> 'invoice_id' end;
end $f$;
-- an accepted quote of [p_lines]: its id
create function pg_temp.quoted(p_lines jsonb) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format($s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('c.a'), p_lines))::jsonb ->> 'quote_id';
  perform pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v));
  perform pg_temp.run_as(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), v, pg_temp.today()));
  return v;
end $f$;
-- a deposit of [p_percent] on the quote, asked and issued: the deposit invoice's id
create function pg_temp.deposit(p_quote text, p_percent numeric) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.prepare_quote_deposit_v1(%L, %L, %L, null, %L)::text', pg_temp.u(101), p_quote, p_percent, pg_temp.today()));
  if v like 'ERR%' then return v; end if;
  v := pg_temp.run_as(1, format('select public.issue_quote_deposit_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_quote, v::jsonb ->> 'draft_revision', gen_random_uuid()));
  return case when v like 'ERR%' then v else v::jsonb ->> 'invoice_id' end;
end $f$;
-- the quote turned into its invoice: the invoice's id
create function pg_temp.converted(p_quote text) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.prepare_quote_conversion_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_quote, pg_temp.today(), pg_temp.today() + 30));
  if v like 'ERR%' then return v; end if;
  v := pg_temp.run_as(1, format('select public.convert_customer_quote_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_quote, v::jsonb ->> 'draft_revision', gen_random_uuid()));
  return case when v like 'ERR%' then v else v::jsonb ->> 'invoice_id' end;
end $f$;
create function pg_temp.pay(p_invoice text, p_on timestamptz default now()) returns void language sql as $$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status, matched_at)
  select i.workspace_id, i.id, i.total_cents, 'exact', 'confirmed', p_on from public.invoices i where i.id = p_invoice::uuid
$$;
-- the issued invoice again under the number [p_number], issued on [p_day] with its goods delivered then, or on the days [p_days]
-- gives by line; what else it says is as it was issued. [p_lines] stands in for its lines, [p_credits] names the invoice it credits.
create function pg_temp.dated(p_invoice text, p_number text, p_day date, p_days jsonb default '[]', p_lines jsonb default null, p_credits text default null)
returns void language sql as $f$
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, issued_at, vat_totals, legal_snapshot, parties, credit_of_invoice_id)
  select i.workspace_id, i.member_id, i.issuer_member_id, p_number, p_number, x.lines, x.total, i.currency, i.member_name, i.workspace_name,
         i.issuer_name, 's', 'full', p_day + time '10:00', x.totals, i.legal_snapshot, i.parties,
         (select o.id from public.invoices o where o.workspace_id = i.workspace_id and o.number = p_credits)
    from public.invoices i
   cross join lateral (
     select jsonb_agg(jsonb_set(l, '{commercial,tax_facts,tax_point}', to_jsonb(coalesce(p_days ->> (o::int - 1), p_day::text))) order by o) as lines
       from jsonb_array_elements(coalesce(p_lines, i.lines)) with ordinality t(l, o)) d
   cross join lateral (
     select d.lines, sum(g.gross)::int as total, jsonb_agg(jsonb_build_object('percent', g.p, 'category', g.c, 'gross_cents', g.gross,
              'net_cents', g.net, 'vat_cents', g.gross - g.net) order by g.p desc) as totals
       from (select (l ->> 'vat_percent')::numeric as p, l ->> 'vat_category' as c, sum((l ->> 'amount_cents')::int) as gross,
                    sum((l #>> '{commercial,amounts,net_minor}')::int) as net from jsonb_array_elements(d.lines) l group by 1, 2) g) x
   where i.id = p_invoice::uuid
$f$;
create function pg_temp.paid(p_number text, p_day date default '2027-01-08') returns void language sql as $f$
  select pg_temp.pay(i.id::text, p_day + time '10:00') from public.invoices i where i.workspace_id = pg_temp.u(101) and i.number = p_number
$f$;
-- the return: "day tax" for each day an invoice is due on
create function pg_temp.due(p_number text) returns text language sql stable as $f$
  select coalesce(string_agg(x.d || ' ' || x.vat, ', ' order by x.d), '-')
    from (select to_char(a.tax_point, 'YYYY-MM-DD') as d, sum(a.gross_cents - a.net_cents) as vat
            from public.invoices i cross join lateral public.vat_return_amounts(i.workspace_id, '1900-01-01', '9999-12-31') a
           where i.workspace_id = pg_temp.u(101) and i.number = p_number and a.invoice_id = i.id group by 1) x
$f$;
-- the books: the tax that reached vat_output on each day
create function pg_temp.booked(p_number text) returns text language sql stable as $f$
  select coalesce(string_agg(x.d || ' ' || x.vat, ', ' order by x.d), '-')
    from (select p ->> 'date' as d, sum((l ->> 'credit_cents')::int - (l ->> 'debit_cents')::int) as vat
            from jsonb_array_elements(current_setting('t.books')::jsonb -> 'postings') p, jsonb_array_elements(p -> 'lines') l
           where p ->> 'document_id' = (select i.id::text from public.invoices i where i.workspace_id = pg_temp.u(101) and i.number = p_number)
             and l ->> 'role' = 'vat_output' group by 1) x
$f$;
-- the charges of an invoice, a quote's or an order's lines: code:with, - where the line does not say
create function pg_temp.facts(p_lines jsonb, p_path text[] default '{commercial,charge}') returns text language sql immutable as $$
  select coalesce(string_agg((l #> p_path ->> 'code') || ':' || coalesce(l #> p_path ->> 'with', '-'), ' ' order by o), 'none')
    from jsonb_array_elements(p_lines) with ordinality t(l, o) where l #> p_path is not null
$$;
create function pg_temp.lines_of(p_invoice text) returns jsonb language sql stable as $$
  select lines from public.invoices where id = p_invoice::uuid
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the codes ──
select is(pg_temp.code(pg_temp.set_code('PORT', '{"auto": "none"}')), 'ok', 'a code that follows the goods');
select is(pg_temp.code(pg_temp.set_code('OWN', jsonb_build_object('auto', 'none', 'vat_mode', 'own_rate', 'vat_rate_id', pg_temp.u(301)))), 'ok',
  'a code with a rate of its own, saved by an app that does not know the choice');
select is((select string_agg(code || ' ' || vat_with, ', ' order by code) from public.charge_codes where workspace_id = pg_temp.u(101)), 'OWN goods, PORT goods',
  'both belong to the goods');
select is(pg_temp.code(pg_temp.set_code('ALONE', jsonb_build_object('auto', 'none', 'vat_mode', 'own_rate', 'vat_rate_id', pg_temp.u(301), 'vat_with', 'service'))),
  'ok', 'a code that is a service of its own');
select is(pg_temp.set_code('ALONE', jsonb_build_object('auto', 'none', 'vat_mode', 'own_rate', 'vat_rate_id', pg_temp.u(301)))::jsonb ->> 'vat_with', 'service',
  'an older app that saves it again leaves the choice as it stands');
select is((select string_agg((x ->> 'code') || ' ' || (x ->> 'vat_with'), ', ' order by x ->> 'code')
             from jsonb_array_elements(pg_temp.run_as(1, format('select public.charge_codes_v1(%L)::text', pg_temp.u(101)))::jsonb) x),
  'ALONE service, OWN goods, PORT goods', 'the list says the choice');
select is(pg_temp.set_code('PORT', '{"auto": "none", "vat_with": "service"}'), 'ERR DKQ06 vat_with', 'a code that follows the goods is no service of its own');
select is(pg_temp.set_code('OWN', jsonb_build_object('vat_mode', 'own_rate', 'vat_rate_id', pg_temp.u(301), 'vat_with', 'both')), 'ERR DKQ06 vat_with', 'nor is there a third word');
select is(pg_temp.set_code('TURNS', jsonb_build_object('auto', 'none', 'vat_mode', 'own_rate', 'vat_rate_id', pg_temp.u(301), 'vat_with', 'service'))::jsonb ->> 'vat_with', 'service', 'a code turned');
select is(pg_temp.set_code('TURNS', '{"auto": "none"}')::jsonb ->> 'vat_with', 'goods', 'to the rates of the goods by an older app belongs to them again');

-- ── the first example: 100 of goods and 10 of freight at 20 %, delivered 29 December, paid 8 January ──
select set_config('i.port', pg_temp.invoiced(pg_temp.ordered(jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.typed('PORT', '10')))), false);
select set_config('i.own', pg_temp.invoiced(pg_temp.ordered(jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.typed('OWN', '10')))), false);
select set_config('i.alone', pg_temp.invoiced(pg_temp.ordered(jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.typed('ALONE', '10')))), false);
select pg_temp.dated(current_setting('i.port'), 'PORT', '2026-12-29');
select pg_temp.dated(current_setting('i.own'), 'OWN', '2026-12-29');
select pg_temp.dated(current_setting('i.alone'), 'ALONE', '2026-12-29');
-- two rates, the freight shared between them
select set_config('i.two', pg_temp.invoiced(pg_temp.ordered(jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.goods(402, '100'), pg_temp.typed('PORT', '10')))), false);
select pg_temp.dated(current_setting('i.two'), 'TWO', '2026-12-29');
-- the goods of two days: the charge takes the last one, whatever its own line froze
select pg_temp.dated(current_setting('i.two'), 'DAYS', '2026-12-29', '["2026-12-20", "2026-12-23", "2026-12-31", "2026-12-31"]');
-- beside services alone
select set_config('i.advice', pg_temp.invoiced(pg_temp.ordered(jsonb_build_array(pg_temp.service('100'), pg_temp.typed('PORT', '10')))), false);
select pg_temp.dated(current_setting('i.advice'), 'ADVICE', '2026-12-29');
-- one issued before: its lines say nothing about a charge
select pg_temp.dated(current_setting('i.port'), 'BEFORE', '2026-12-29', '[]', (select jsonb_agg(l #- '{commercial,charge}' order by o)
  from jsonb_array_elements(pg_temp.lines_of(current_setting('i.port'))) with ordinality t(l, o)));
-- a credit note over the whole invoice
select set_config('i.credit', pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101),
  current_setting('i.port'), gen_random_uuid(), (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', '1'))
    from jsonb_array_elements(pg_temp.lines_of(current_setting('i.port'))) l)))::jsonb ->> 'invoice_id', false);
select pg_temp.dated(current_setting('i.credit'), 'CREDIT', '2027-02-02', '["2026-12-29", "2026-12-29"]', null, 'PORT');
select pg_temp.paid(n) from unnest(array['PORT', 'OWN', 'ALONE', 'TWO', 'DAYS', 'ADVICE', 'BEFORE']) n;
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default)
select pg_temp.u(21), pg_temp.u(101), 'Main', '30326504500014', 'FR', true
 where not exists (select 1 from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default);
do $map$
declare r record;
begin
  for r in select * from (values ('customers', '411', 'asset'), ('bank', '512', 'asset'), ('revenue', '706', 'income'), ('revenue_goods', '707', 'income'),
                                 ('vat_output', '44571', 'liability'), ('vat_pending', '44574', 'liability')) x(role, code, kind) loop
    perform pg_temp.run_as(1, format('select public.save_book_mapping(%1$L, %2$L, %3$L, (public.save_book_account(%1$L, %2$L, null, %4$L, %4$L, %5$L, true, ''manual'', 0) ->> ''id'')::uuid, ''2020-01-01'', 0)::text',
      pg_temp.u(101), s.id, r.role, r.code, r.kind)) from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default;
  end loop;
end $map$;
do $books$
begin
  perform set_config('t.books', pg_temp.run_as(1, format('select public.compute_postings(%L, %L, ''2026-12-01'', ''2027-02-28'')::text', pg_temp.u(101),
    (select s.id from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default))), false);
end $books$;

select is(pg_temp.due('PORT'), '2026-12-29 2200', 'the freight falls due with the goods: 22.00 in December');
select is(pg_temp.booked('PORT'), '2026-12-29 2200', 'in the books as well');
select is(pg_temp.due('OWN'), '2026-12-29 2200', 'also with a rate of its own');
select is(pg_temp.due('ALONE'), '2026-12-29 2000, 2027-01-08 200', 'a service of its own: its 2.00 in January');
select is(pg_temp.booked('ALONE'), '2026-12-29 2000, 2027-01-08 200', 'in the books as well');
select is(pg_temp.facts(pg_temp.lines_of(current_setting('i.port'))) || ', ' || pg_temp.facts(pg_temp.lines_of(current_setting('i.alone'))),
  'PORT:goods, ALONE:service', 'the invoice says which line is a charge and what it goes with');
select is(pg_temp.facts(pg_temp.lines_of(current_setting('i.two'))) || ' ' || pg_temp.due('TWO'), 'PORT:goods PORT:goods 2026-12-29 2678', 'both parts of a freight over two rates');
select is(pg_temp.booked('TWO'), pg_temp.due('TWO'), 'the same day in the books');
select is((select string_agg(due_on || ' ' || trim_scale(percent) || ' ' || (gross_cents - net_cents), ', ' order by due_on, percent)
             from public.vat_goods_due((select lines from public.invoices where number = 'DAYS' and workspace_id = pg_temp.u(101)), '2026-12-29', false)),
  '2026-12-20 20 2000, 2026-12-23 5.5 578, 2026-12-23 20 100', 'the freight takes the last day of the goods, not its own');
select is(pg_temp.booked('DAYS'), pg_temp.due('DAYS'), 'the books agree on two days');
select is(pg_temp.facts(pg_temp.lines_of(current_setting('i.advice'))) || ' ' || pg_temp.due('ADVICE'), 'PORT:service 2027-01-08 2200', 'beside services alone it waits like them');
select is(pg_temp.due('BEFORE') || ' | ' || pg_temp.booked('BEFORE'), '2026-12-29 2000, 2027-01-08 200 | 2026-12-29 2000, 2027-01-08 200', 'an invoice issued before keeps its days');
select is(pg_temp.facts(pg_temp.lines_of(current_setting('i.credit'))) || ' ' || pg_temp.due('CREDIT'), 'PORT:goods 2027-02-02 -2200', 'a credit note keeps the key and is due when it is issued');
select is(pg_temp.booked('CREDIT'), '2027-02-02 -2200', 'in the books as well');
select is((select string_agg((l ->> 'role') || ' ' || (l ->> 'credit_cents'), ', ' order by l ->> 'role' collate "C") from jsonb_array_elements(current_setting('t.books')::jsonb -> 'postings') p,
             jsonb_array_elements(p -> 'lines') l where p ->> 'document_id' = (select id::text from public.invoices where number = 'PORT' and workspace_id = pg_temp.u(101))
              and l ->> 'role' like 'revenue%'), 'revenue 1000, revenue_goods 10000', 'the revenue of the freight stays on its account');
-- a country with one rule for goods and services
select pg_temp.dated(current_setting('i.port'), 'ONE', '2026-12-29');
do $one$
begin
  alter table public.invoices disable trigger user;
  update public.invoices set legal_snapshot = legal_snapshot - 'vat_exigibility_goods' where number = 'ONE' and workspace_id = pg_temp.u(101);
  alter table public.invoices enable trigger user;
end $one$;
select pg_temp.paid('ONE');
select is(pg_temp.due('ONE'), '2027-01-08 2200', 'where goods and services have one rule nothing changes');

-- ── the line of the order ──
select set_config('o.alone', pg_temp.save(null, jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.typed('ALONE', '10'), pg_temp.typed('OWN', '5'), pg_temp.typed('PORT', '1')))::jsonb ->> 'order_id', false);
select is(pg_temp.facts(pg_temp.lines(current_setting('o.alone')), '{charge}'), 'ALONE:service OWN:goods PORT:-', 'the server writes the choice of a code with a rate of its own');
select is(pg_temp.code(pg_temp.save(current_setting('o.alone'), (select jsonb_agg(case when e ? 'charge' then e #- '{charge,with}' else e end order by i)
  from jsonb_array_elements(pg_temp.lines(current_setting('o.alone'))) with ordinality t(e, i)))), 'ok', 'an older app sends three keys');
select is(pg_temp.facts(pg_temp.lines(current_setting('o.alone')), '{charge}'), 'ALONE:service OWN:goods PORT:-', 'and loses nothing');
select is(pg_temp.save(null, jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.typed('PORT', '1', '{"charge": {"code": "PORT", "with": "both"}}'))), 'ERR DKQ06 line_2_charge', 'another word is refused');

-- ── a deposit ──
select set_config('q.new', pg_temp.quoted(jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.typed('PORT', '10'), pg_temp.typed('ALONE', '10'))), false);
select set_config('i.deposit', pg_temp.deposit(current_setting('q.new'), 30), false);
select is((select string_agg((l #>> '{commercial,deposit,for}') || ' ' || (l #>> '{commercial,deposit,charges}') || ' ' || (l ->> 'amount_cents') || ' ' || coalesce(l #>> '{commercial,sells}', '-'), ', ' order by o)
  from jsonb_array_elements(pg_temp.lines_of(current_setting('i.deposit'))) with ordinality t(l, o)), 'goods goods 3960 goods, service goods 360 -',
  'the part for a charge that belongs to the goods counts as goods, the one for a service of its own does not');
select pg_temp.pay(current_setting('i.deposit'));
select set_config('i.final', pg_temp.converted(current_setting('q.new')), false);
select is(pg_temp.facts(pg_temp.lines_of(current_setting('i.final'))), 'PORT:goods ALONE:service', 'the final invoice reads its charges the same way');
select is((select string_agg((l #>> '{commercial,deposit,for}') || ' ' || (l #>> '{commercial,deposit,charges}'), ', ' order by o)
  from jsonb_array_elements(pg_temp.lines_of(current_setting('i.final'))) with ordinality t(l, o) where l #>> '{commercial,deposit,role}' = 'deducted'),
  'goods goods, service goods', 'and takes off what was asked for');
-- one whose deposit was split before: its lines say nothing about charges
select set_config('q.old', pg_temp.quoted(jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.typed('PORT', '10'))), false);
select set_config('i.old', pg_temp.deposit(current_setting('q.old'), 30), false);
do $old$
begin
  alter table public.invoices disable trigger user;
  update public.invoices i set lines = (
    select jsonb_agg(jsonb_set(l, '{commercial}', (l -> 'commercial') || jsonb_build_object('line_id', gen_random_uuid(), 'deposit', jsonb_build_object('role', 'asked', 'for', k.kind),
             'amounts', (l #> '{commercial,amounts}') || jsonb_build_object('net_minor', k.net::text, 'tax_minor', k.tax::text, 'gross_minor', (k.net + k.tax)::text)))
             || jsonb_build_object('amount_cents', k.net + k.tax) order by k.net desc)
      from jsonb_array_elements(i.lines) l cross join (values ('goods', 3000, 600), ('service', 300, 60)) k(kind, net, tax))
   where i.id = current_setting('i.old')::uuid;
  alter table public.invoices enable trigger user;
end $old$;
select pg_temp.pay(current_setting('i.old'));
select set_config('i.old_final', pg_temp.converted(current_setting('q.old')), false);
select is(pg_temp.facts(pg_temp.lines_of(current_setting('i.old_final'))), 'PORT:service', 'an invoice that takes off an older deposit keeps its charge a service');
select is((select sum(gross_cents - net_cents)::text from public.vat_goods_due(pg_temp.lines_of(current_setting('i.old_final')), pg_temp.today(), false)), '1400',
  'so the goods fall due less the part of the deposit asked for goods');

-- ── the rest of an order ──
create function pg_temp.preview(p_order text, p_revision int default 1, n int default 1) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_order_rest_preview_v1(%L, %L, %s)::text', pg_temp.u(101), p_order, p_revision))
$$;
create function pg_temp.close(p_order text, p_revision int default 1, p_total bigint default null, p_request uuid default gen_random_uuid()) returns text language sql as $$
  select pg_temp.code(pg_temp.run_as(1, format('select public.close_customer_order_rest_v1(%L, %L, %s, ''Sold out'', %L%s)::text', pg_temp.u(101), p_order, p_revision, p_request,
    case when p_total is not null then ', ' || p_total end)))
$$;
select set_config('o.rest', pg_temp.ordered(jsonb_build_array(pg_temp.goods(401, '50', '{"quantity": "2"}'), pg_temp.goods(402, '50', '{"quantity": "2"}'),
  pg_temp.typed('PORT', '10'), pg_temp.typed('ALONE', '7'))), false);
select is(pg_temp.charges(pg_temp.lines(current_setting('o.rest'))), '5@20 5@5.5 7@20', 'the freight over two rates');
select set_config('o.before', (select jsonb_agg(e order by i)::text from jsonb_array_elements(pg_temp.lines(current_setting('o.rest'))) with ordinality t(e, i)), false);
select is(pg_temp.preview(current_setting('o.rest')), 'ERR DKQ16 nothing_delivered', 'nothing left yet');
select is(pg_temp.deliver(current_setting('o.rest'), '{"401": "1"}'), 'ok', 'one piece at 20 % leaves');
select is(pg_temp.preview(current_setting('o.rest'), 7), 'ERR DKQ02', 'the page of an older revision is told so');
select is(left(pg_temp.preview(current_setting('o.rest'), 1, 2), 3), 'ERR', 'who may not write an order is not shown its total');
select set_config('o.shown', pg_temp.preview(current_setting('o.rest')), false);
select is((current_setting('o.shown')::jsonb ->> 'total_before') || ' ' || (current_setting('o.shown')::jsonb ->> 'total_after') || ' ' || (current_setting('o.shown')::jsonb ->> 'currency'),
  '24518 8040 EUR', 'the total before and after');
select is(pg_temp.close(current_setting('o.rest'), 1, 8040), 'ok', 'the rest is closed at the total that was shown');
select is(pg_temp.charges(pg_temp.lines(current_setting('o.rest'))), '10@20 7@20', 'one rate is gone and the whole freight has the other');
select is((select r.frozen #>> '{totals,total_cents}' from public.customer_order_revisions r where r.order_id = current_setting('o.rest')::uuid and r.superseded_at is null),
  current_setting('o.shown')::jsonb ->> 'total_after', 'the total is the one that was shown');
select is((select jsonb_agg(e - 'unit_price' order by i) from jsonb_array_elements(pg_temp.lines(current_setting('o.rest'))) with ordinality t(e, i) where e ? 'charge'),
  (select jsonb_agg(e - 'unit_price' order by i) from jsonb_array_elements(current_setting('o.before')::jsonb) with ordinality t(e, i)
    where e ? 'charge' and (e ->> 'vat_rate_id') = pg_temp.u(301)::text), 'each line that stays keeps its id, number and choice');
select is(pg_temp.close(current_setting('o.rest'), 2), 'ERR DKQ16 closed', 'twice is refused');
-- an amount agreed with VAT in it keeps its basis
select set_config('o.gross', pg_temp.ordered(jsonb_build_array(pg_temp.goods(401, '50', '{"quantity": "2"}'), pg_temp.goods(402, '50'), pg_temp.typed('PORT', '12', '{"basis": "gross"}'))), false);
select is(pg_temp.deliver(current_setting('o.gross'), '{"401": "2"}') || ' ' || pg_temp.close(current_setting('o.gross')), 'ok ok', 'an order with a gross freight');
select is((select string_agg((e ->> 'unit_price') || ' ' || (e ->> 'basis'), ', ') from jsonb_array_elements(pg_temp.lines(current_setting('o.gross'))) e where e ? 'charge'), '12 gross', 'keeps the amount and the basis');

-- goods leave between the page and the confirmation: the revision stays, the total does not
select set_config('o.between', pg_temp.ordered(jsonb_build_array(pg_temp.goods(401, '50', '{"quantity": "3"}'), pg_temp.typed('PORT', '10'))), false);
select is(pg_temp.deliver(current_setting('o.between'), '{"401": "1"}') || ' ' || (pg_temp.preview(current_setting('o.between'))::jsonb ->> 'total_after'), 'ok 7200', 'the page shows 72.00');
select is(pg_temp.deliver(current_setting('o.between'), '{"401": "1"}') || ' ' || pg_temp.close(current_setting('o.between'), 1, 7200), 'ok ERR DKQ02 total', 'another piece left: that total is refused');
select is((select count(*)::text from public.customer_order_revisions where order_id = current_setting('o.between')::uuid)
  || (select coalesce(closed_at::text, ' open') from public.customer_orders where id = current_setting('o.between')::uuid), '1 open', 'and nothing is kept');
select is(pg_temp.close(current_setting('o.between'), 1, 13200, pg_temp.u(951)), 'ok', 'the total read again closes it');
select is(pg_temp.close(current_setting('o.between'), 1, 7200, pg_temp.u(951)), 'ok', 'the same request sent again answers as before, whatever total it carries');
select is((select count(*)::int from pg_proc where proname = 'close_customer_order_rest_v1' and pronamespace = 'public'::regnamespace), 1, 'there is one command');

-- ── materials of work on a building abroad ──
create function pg_temp.frozen(p_supply text, p_place text, p_category text, p_with text default null) returns jsonb language sql as $$
  select jsonb_build_object('vat_category', p_category, 'commercial', jsonb_strip_nulls(jsonb_build_object('supply', p_supply, 'place_country', p_place,
    'charge', case when p_with is not null then jsonb_build_object('code', 'PORT', 'with', p_with) end)))
$$;
select is(pg_temp.facts(public.invoice_charges_settled(jsonb_build_array(pg_temp.frozen('goods', 'BE', 'AE'), pg_temp.frozen('general', null, 'S', 'goods')), '[]')),
  'PORT:service', 'a freight beside nothing but materials of work abroad is no part of the price of goods');
select is(pg_temp.facts(public.invoice_charges_settled(jsonb_build_array(pg_temp.frozen('goods', 'BE', 'AE'), pg_temp.frozen('goods', null, 'S'),
  pg_temp.frozen('general', null, 'S', 'goods')), '[]')), 'PORT:goods', 'beside other goods as well it stays with those');

select * from finish();
rollback;
