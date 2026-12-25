-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Delivery charges on a quote and an order: a charge is a line that takes the rate of the goods it goes with or the rate
-- of its code, is worked out by the server when the draft is saved, stays away where it was declined or stopped, and is
-- the same on the quote, the order and the invoice. Rolled back.
begin;
select plan(102);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00008970' || lpad(n::text, 4, '0'))::uuid;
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

-- BEGIN DELIVERY CHARGES FEATURE (the feature's own row; nothing to add once the registry has it)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries)
values ('deliveryCharges', 'salesOrders', false, false, null)
on conflict (feature_key) do nothing;
-- END DELIVERY CHARGES FEATURE

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'ordercharges' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 the owner of business 101; 2 a coworker there without any right; 3 an administrator there who issues invoices only;
-- 4 the owner of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(100 + n), 'Order charges ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 1 then 1 else 4 end),
       '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
         "goodsDelivery": true, "billingCustomers": true, "salesOrders": true, "configurableSettings": true,
         "deliveryCharges": true}',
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
-- sets the policy of the charges of a customer or a group, or the business's own; null inherits
create function pg_temp.policy(p_scope text, p_allowed boolean) returns void language plpgsql as $f$
begin
  if p_scope = 'workspace' then
    delete from public.setting_values where workspace_id = pg_temp.u(101) and key = 'sales.delivery_charges';
    if p_allowed is not null then
      perform pg_temp.run_as(1, format('select public.set_setting(%L, ''sales.delivery_charges'', %L::jsonb, ''charges test'')::text',
        pg_temp.u(101), to_jsonb(p_allowed)));
    end if;
  else
    perform pg_temp.run_as(1, format('select public.set_sales_policy_v1(%L, %L, %L, ''delivery_charges'', %L)::text', pg_temp.u(101),
      p_scope, current_setting(case p_scope when 'group' then 'g.id' else 'c.a' end), p_allowed));
  end if;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── a charge code ──
select is(pg_temp.code(pg_temp.set_code('FRT')), 'ok', 'a code is saved');
select is((select concat_ws('|', code, label, vat_mode, auto, amount_minor, active, revision) from public.charge_codes
            where workspace_id = pg_temp.u(101)), 'FRT|Freight FRT|follow|per_order|1000|t|1', 'and kept as it was sent');

-- ── the first case: goods 100.00 at 20 %, freight 10.00 ──
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100'))), '+10@20', 'the freight comes by itself, at the rate of the goods');
select is(pg_temp.code(pg_temp.confirm(current_setting('o.last'))), 'ok', 'the order with its freight is confirmed');
select is(pg_temp.frozen_sums(current_setting('o.last')), '11000/2200/13200', 'net 110.00, VAT 22.00, gross 132.00');
do $k$ begin perform set_config('o.first', current_setting('o.last'), false); end $k$;
select is((select concat_ws('|', e ->> 'quantity', e ->> 'supply', e ->> 'description', e ->> 'price_source', e ->> 'line_no',
             e #>> '{unit,un_ece_code}', e ->> 'basis', e ? 'item_id', e ? 'service_id')
             from jsonb_array_elements(pg_temp.lines(current_setting('o.first'))) e where e ? 'charge'),
  '1|general|Freight FRT|none|0020|LS|net|f|f', 'a charge is one unit of a general supply after the goods, of no item, never priced from a list');

-- ── the split ──
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '60'), pg_temp.goods(402, '40'))), '+6@20 +4@5.5',
  '60.00 at 20 % and 40.00 at 5.5 %: 6.00 and 4.00');
select is((select count(distinct e #>> '{charge,group}')::int from jsonb_array_elements(pg_temp.lines(current_setting('o.last'))) e
            where e ? 'charge'), 1, 'both in one group');
do $k$ begin perform pg_temp.set_code('FRT', '{"amount_minor": 100}'); end $k$;
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '33.33'), pg_temp.goods(402, '33.33'), pg_temp.goods(403, '33.34'))),
  '+0.33@20 +0.33@5.5 +0.34@10', 'the unit left goes to the largest share');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '50'), pg_temp.goods(402, '50'), pg_temp.goods(403, '50'))),
  '+0.34@20 +0.33@5.5 +0.33@10', 'a tie goes to the lowest line');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '50', '{"line_no": "0030"}'), pg_temp.goods(402, '50', '{"line_no": "0010"}'),
  pg_temp.goods(403, '50', '{"line_no": "0020"}'))), '+0.34@5.5 +0.33@10 +0.33@20', 'the lowest line by its number, not by its place');
do $k$ begin perform pg_temp.set_code('FRT'); end $k$;
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '72', '{"basis": "gross"}'), pg_temp.goods(402, '40'))), '+6@20 +4@5.5',
  'a price with VAT in it counts with its net');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '30', '{"quantity": "20", "base_quantity": "10"}'), pg_temp.goods(402, '40'))),
  '+6@20 +4@5.5', 'a price for ten units counts for what it comes to');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.service('900', jsonb_build_object('vat_rate_id', pg_temp.u(302))))),
  '+10@20', 'a service beside the goods takes no part');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100', jsonb_build_object('vat_rate_id', pg_temp.u(303))))), '+10@10',
  'the rate of the line goes before the rate of its item');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(402, '40') - 'unit_price' - 'price_source' || '{"price_source": "manual"}')), '+10@5.5',
  'goods still without a price: the charge is there, at their rate');

-- ── a rate of its own ──
do $k$ begin perform pg_temp.set_code('FRT', jsonb_build_object('vat_mode', 'own_rate', 'vat_rate_id', pg_temp.u(301))); end $k$;
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(402, '100'))), '+10@20', 'own rate 20 % on goods at 5.5 %: the charge at 20 %');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '50'), pg_temp.goods(402, '50'))), '+10@20', 'and never split');
do $k$ begin perform pg_temp.set_code('FRT'); end $k$;

-- ── when it comes ──
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100')), '{"delivery_mode": "pickup", "addresses": null}'), 'none',
  'picked up: no charge');
select is(pg_temp.made(jsonb_build_array(pg_temp.service('100'))), 'none', 'without goods there is no automatic charge');
do $k$ begin perform pg_temp.set_code('FRT', '{"active": false}'); end $k$;
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100'))), 'none', 'a code that is not active adds nothing');
do $k$ begin perform pg_temp.set_code('FRT', '{"free_from_minor": 5000}'); end $k$;
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '49.99'))), '+10@20', 'free from 50.00: 49.99 is charged');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '50'))), 'none', 'free from 50.00: 50.00 is not');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '49.99'), pg_temp.service('100'))), '+10@20', 'a service does not make it free');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '49.99'),
  pg_temp.goods(402, '100', '{"policies": {"delivery_charges": false}}'))), '+10@20',
  'goods stopped on their own line are left out of the free amount and of the split');
do $k$ begin
  perform pg_temp.made(jsonb_build_array(pg_temp.goods(401, '49.99')));
  perform pg_temp.save(current_setting('o.last'), jsonb_set(pg_temp.lines(current_setting('o.last')), '{0,unit_price}', '"50"'));
end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))), 'none', 'a draft that reaches the free amount loses its charge');
do $k$ begin perform pg_temp.set_code('FRT'); end $k$;

-- ── the stop, level by level ──
create function pg_temp.stopped(p_line boolean, p_order boolean, p_customer boolean, p_group boolean, p_business boolean, p_typed boolean)
returns text language plpgsql as $f$
begin
  perform pg_temp.policy('customer', p_customer);
  perform pg_temp.policy('group', p_group);
  perform pg_temp.policy('workspace', p_business);
  return pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100', case when p_line is null then '{}'::jsonb
             else jsonb_build_object('policies', jsonb_build_object('delivery_charges', p_line)) end))
           || case when p_typed then jsonb_build_array(pg_temp.typed('FRT', '7')) else '[]'::jsonb end,
         case when p_order is null then '{}'::jsonb
              else jsonb_build_object('policies', jsonb_build_object('delivery_charges', p_order)) end);
end $f$;
select is(pg_temp.stopped(c.line, c.ord, c.customer, c.grp, c.business, c.typed), c.expected, c.why)
  from (values
    (1, null, null, null, null, false, false, 'none', 'the business stops: no charge'),
    (2, null, null, null, false, null, false, 'none', 'the group stops'),
    (3, null, null, false, null, null, false, 'none', 'the customer stops'),
    (4, null, false, null, null, null, false, 'none', 'the order stops'),
    (5, false, null, null, null, null, false, 'none', 'the only goods line stops'),
    (6, null, true, false, null, null, false, '+10@20', 'the order allows under a stop of the customer: charged'),
    (7, null, null, true, false, false, false, '+10@20', 'the customer allows under its group and the business'),
    (8, true, false, null, null, null, false, 'none', 'a line does not bring back what the order stops'),
    (9, null, null, null, null, false, true, 'ERR DKQ17 line_2_charge:workspace', 'a typed charge under the stop of the business is refused'),
    (10, null, null, null, false, null, true, 'ERR DKQ17 line_2_charge:group', 'and says the group'),
    (11, null, null, false, null, null, true, 'ERR DKQ17 line_2_charge:customer', 'the customer'),
    (12, null, false, null, null, null, true, 'ERR DKQ17 line_2_charge:order', 'the order'),
    (13, false, null, null, null, null, true, 'ERR DKQ17 line_2_charge:line', 'or the line'),
    (14, null, true, false, null, null, true, '7@20 +10@20', 'the order allows: the typed one stands beside the automatic one')
  ) as c(n, line, ord, customer, grp, business, typed, expected, why)
 order by c.n;
do $reset$ begin perform pg_temp.stopped(null, null, null, null, null, false); end $reset$;

-- ── typed charges ──
do $k$ begin
  perform pg_temp.set_code('PACK', '{"auto": "none", "amount_minor": null}');
  perform pg_temp.set_code('HAND', jsonb_build_object('auto', 'none', 'vat_mode', 'own_rate', 'vat_rate_id', pg_temp.u(303)));
  perform pg_temp.set_code('FRT', '{"auto": "none"}');
end $k$;
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '60'), pg_temp.goods(402, '40'), pg_temp.typed('PACK', '10'))), '6@20 4@5.5',
  'a typed charge that follows is split like an automatic one');
do $k$ begin
  perform set_config('t.before', pg_temp.lines(current_setting('o.last'))::text, false);
  perform pg_temp.save(current_setting('o.last'), pg_temp.lines(current_setting('o.last')));
end $k$;
select is(pg_temp.lines(current_setting('o.last')), current_setting('t.before')::jsonb, 'saved again as it is, nothing moves');
do $k$ begin
  perform pg_temp.save(current_setting('o.last'), (select jsonb_agg(case when e ->> 'unit_price' = '4' then e || '{"unit_price": "14"}' else e end order by i)
    from jsonb_array_elements(pg_temp.lines(current_setting('o.last'))) with ordinality t(e, i)));
end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))), '12@20 8@5.5', 'an amount typed on one part changes the charge as a whole');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(402, '40'), pg_temp.typed('HAND', '3.50'))), '3.5@10', 'a typed charge takes the rate of its code');
select is(pg_temp.made(jsonb_build_array(pg_temp.service('40', jsonb_build_object('vat_rate_id', pg_temp.u(303))), pg_temp.typed('PACK', '5'))),
  '5@10', 'without goods a typed charge follows the other lines');
select is(pg_temp.made(jsonb_build_array(pg_temp.typed('PACK', '5'))), '5@-', 'alone it takes the rate every line without one takes');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '60'), pg_temp.goods(402, '40'), pg_temp.typed('PACK', '1') - 'unit_price')), '?@20',
  'a typed charge without its amount is one line that still misses it');
select ok(pg_temp.save(current_setting('o.last'), pg_temp.lines(current_setting('o.last')))::jsonb -> 'missing' ? 'line_3_unit_price',
  'and the draft names what is missing');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '60'), pg_temp.typed('PACK', '5', c.more))), c.expected, c.why)
  from (values
    (1, '{"quantity": "2"}'::jsonb, 'ERR DKQ06 line_2_quantity', 'a charge is one unit'),
    (2, '{"base_quantity": "10"}', 'ERR DKQ06 line_2_base_quantity', 'priced for one unit'),
    (3, '{"supply": "property"}', 'ERR DKQ06 line_2_supply', 'of a general supply'),
    (4, '{"item_id": "00000000-0000-4000-8000-000089700401"}', 'ERR DKQ06 line_2_item', 'of no item'),
    (5, '{"service_id": "00000000-0000-4000-8000-000089700401"}', 'ERR DKQ06 line_2_service', 'of no service'),
    (6, '{"charge": {"code": "PACK", "auto": false, "weight": 3}}', 'ERR DKQ06 line_2_charge', 'a key the charge does not know is refused'),
    (7, '{"charge": {"auto": false}}', 'ERR DKQ06 line_2_charge', 'a charge has a code'),
    (8, '{"charge": {"code": "PACK", "auto": "no"}}', 'ERR DKQ06 line_2_charge', 'automatic is yes or no'),
    (9, '{"charge": {"code": "PACK", "group": "x"}}', 'ERR DKQ06 line_2_charge', 'a group is an identity'),
    (10, '{"charge": {"code": "NONE"}}', 'ERR DKQ06 line_2_charge', 'a code the business does not have is refused')
  ) as c(n, more, expected, why) order by c.n;

-- ── what was declined, and what comes back ──
do $k$ begin
  perform pg_temp.set_code('FRT');
  perform pg_temp.made(jsonb_build_array(pg_temp.goods(401, '60'), pg_temp.goods(402, '40')));
  perform set_config('t.before', pg_temp.lines(current_setting('o.last'))::text, false);
  perform pg_temp.save(current_setting('o.last'), pg_temp.lines(current_setting('o.last')));
end $k$;
select is(pg_temp.lines(current_setting('o.last')), current_setting('t.before')::jsonb,
  'a refreshed charge keeps its identity, its number and its group');
do $k$ begin perform pg_temp.save(current_setting('o.last'), jsonb_build_array(pg_temp.goods(401, '100')), '{"charges_declined": ["FRT"]}'); end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))), 'none', 'a charge that was deleted is declined');
do $k$ begin perform pg_temp.save(current_setting('o.last'), pg_temp.lines(current_setting('o.last'))); end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))), 'none', 'saved again it stays away');
do $k$ begin perform pg_temp.save(current_setting('o.last'), pg_temp.lines(current_setting('o.last')), '{"charges_declined": null}'); end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))), '+10@20', 'asked for again it is back');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100')), '{"charges_declined": "FRT"}'), 'ERR DKQ06 charges_declined',
  'what is declined is a list of codes');
-- an app that knows no charges sends the lines without the key, and may leave the charge out
do $k$ begin perform pg_temp.save(current_setting('o.last'), pg_temp.without(pg_temp.lines(current_setting('o.last')), 'charge')); end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))) || ' ' || jsonb_array_length(pg_temp.lines(current_setting('o.last'))), '+10@20 2',
  'an app that knows no charges sends the line back as an ordinary one: it is still the one charge');
do $k$ begin perform pg_temp.save(current_setting('o.last'), jsonb_build_array(pg_temp.lines(current_setting('o.last')) -> 0)); end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))), '+10@20', 'and leaving it out does not lose it for good');
-- an app that knows them says so: the line is no charge any more, and the charge beside it is a line of its own
do $k$ begin
  perform pg_temp.save(current_setting('o.last'), jsonb_set(pg_temp.lines(current_setting('o.last')), '{1,charge}', 'null'));
end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))) || ' ' || (select count(distinct e ->> 'line_id') from
  jsonb_array_elements(pg_temp.lines(current_setting('o.last'))) e), '+10@20 3', 'a line said to be no charge is an ordinary one');
do $k$ begin
  perform pg_temp.save(current_setting('o.last'), pg_temp.lines(current_setting('o.last')) - 1);
end $k$;
-- an automatic amount is the code's
do $k$ begin
  perform pg_temp.save(current_setting('o.last'), jsonb_set(pg_temp.lines(current_setting('o.last')), '{1,unit_price}', '"1"'));
end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))), '+10@20', 'an amount sent for an automatic charge is not taken');

-- ── goods delivered, the order complete ──
create function pg_temp.deliver(p_order text, p_quantity text, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), p_order,
    (select jsonb_agg(jsonb_build_object('line_id', e ->> 'line_id', 'quantity', p_quantity))
       from jsonb_array_elements(pg_temp.lines(p_order)) e where e ->> 'supply' = 'goods'), pg_temp.u(r)))
$$;
create function pg_temp.state(p_order text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L) #>> ''{delivery,state}''', pg_temp.u(101), p_order))
$$;
select is(pg_temp.code(pg_temp.deliver(current_setting('o.first'), '1', 910)), 'ok', 'the goods are delivered');
select is(pg_temp.state(current_setting('o.first')), 'complete', 'and the order is complete: a charge is never delivered');
do $k$ begin
  perform pg_temp.made(jsonb_build_array(pg_temp.goods(401, '50', '{"quantity": "2"}')));
  perform set_config('o.parts', current_setting('o.last'), false);
  perform pg_temp.confirm(current_setting('o.parts'));
  perform pg_temp.deliver(current_setting('o.parts'), '1', 911);
end $k$;
select is(pg_temp.state(current_setting('o.parts')), 'partial', 'a first part leaves');
do $k$ begin perform pg_temp.deliver(current_setting('o.parts'), '1', 912); end $k$;
select is(pg_temp.state(current_setting('o.parts')), 'complete', 'then the second');

-- ── the invoice ──
create function pg_temp.invoice(p_order text, r int) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text', pg_temp.u(101), p_order));
  if v not like '{%' then return v; end if;
  v := pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), p_order,
         v::jsonb ->> 'draft_revision', pg_temp.u(r)));
  if v not like '{%' then return v; end if;
  return (select pg_temp.sums(jsonb_build_object('vat_totals', i.vat_totals, 'total_cents', i.total_cents)) || ' '
             || (select count(*) from jsonb_array_elements(i.lines) l where l ->> 'label' like '%Freight FRT%')
            from public.invoices i where i.id = (v::jsonb ->> 'invoice_id')::uuid);
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.invoice(current_setting('o.parts'), 920), '11000/2200/13200 1', 'delivered in two parts, the charge is invoiced once');

-- ── quote, order, amendment, invoice ──
create function pg_temp.save_quote(p_quote text, p_lines jsonb, p_header jsonb default '{}'::jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, %L, %L, %L, null, null, '', '', '', %L::jsonb, %L::jsonb)::text$s$, pg_temp.u(101), p_quote,
    (select r.draft_version from public.customer_quote_revisions r where r.quote_id = p_quote::uuid and r.status = 'draft'),
    current_setting('c.a'), p_lines, '{"delivery_mode": "delivered", "addresses": {"delivery": {"source": "customer"}}}'::jsonb || p_header))
$$;
create function pg_temp.quote_lines(p_quote text) returns jsonb language sql stable as $$
  select r.lines from public.customer_quote_revisions r where r.quote_id = p_quote::uuid order by r.revision desc limit 1
$$;
-- sends the quote, has it accepted and makes the order of it; the order's id, or the refusal
create function pg_temp.ordered(p_quote text) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, r.revision, r.draft_version)::text from public.customer_quote_revisions r
    where r.quote_id = %L and r.status = ''draft''', pg_temp.u(101), p_quote, p_quote));
  if v like 'ERR%' or v = 'null' then return 'send ' || v; end if;
  v := pg_temp.run_as(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', pg_temp.today(), ''email'', ''mail'')::text',
    pg_temp.u(101), p_quote));
  if v like 'ERR%' then return 'decision ' || v; end if;
  v := pg_temp.run_as(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), p_quote));
  return case when v like '{%' then v::jsonb ->> 'order_id' else v end;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $k$ begin
  perform set_config('q.a', pg_temp.save_quote(null, jsonb_build_array(pg_temp.goods(401, '60'), pg_temp.goods(402, '40')))::jsonb ->> 'quote_id', false);
  perform pg_temp.save_quote(current_setting('q.a'), pg_temp.quote_lines(current_setting('q.a')));
end $k$;
select is(pg_temp.charges(pg_temp.quote_lines(current_setting('q.a'))), '+6@20 +4@5.5', 'a quote has the same charges');
do $k$ begin perform set_config('o.q', pg_temp.ordered(current_setting('q.a')), false); end $k$;
select is((select jsonb_agg(e - 'origin' order by i) from jsonb_array_elements(pg_temp.lines(current_setting('o.q'))) with ordinality t(e, i)),
  pg_temp.quote_lines(current_setting('q.a')), 'the order has the lines of its quote, charges included');
do $k$ begin
  perform set_config('t.before', pg_temp.lines(current_setting('o.q'))::text, false);
  perform pg_temp.save(current_setting('o.q'), pg_temp.lines(current_setting('o.q')));
end $k$;
select is(pg_temp.lines(current_setting('o.q')), current_setting('t.before')::jsonb, 'saved, its charges still name the lines of the quote');
do $k$ begin perform pg_temp.confirm(current_setting('o.q')); end $k$;
select is(pg_temp.frozen_sums(current_setting('o.q')),
  (select pg_temp.sums(r.frozen -> 'totals') from public.customer_quote_revisions r where r.quote_id = current_setting('q.a')::uuid and r.status = 'sent'),
  'quote and order come to the same');
select is(pg_temp.frozen_sums(current_setting('o.q')), '11000/1562/12562', 'net 110.00, VAT 15.62');
do $k$ begin
  perform set_config('t.frozen', (select md5(r.frozen::text) from public.customer_order_revisions r where r.order_id = current_setting('o.q')::uuid), false);
  perform pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.q')));
  perform pg_temp.save(current_setting('o.q'), pg_temp.lines(current_setting('o.q')));
end $k$;
select is(pg_temp.lines(current_setting('o.q')), current_setting('t.before')::jsonb, 'an amendment knows its charges');
select is((select md5(r.frozen::text) from public.customer_order_revisions r where r.order_id = current_setting('o.q')::uuid and r.revision = 1),
  current_setting('t.frozen'), 'and the confirmed revision is not rewritten');
do $k$ begin perform pg_temp.confirm(current_setting('o.q')); end $k$;
select is(pg_temp.invoice(current_setting('o.q'), 921), '11000/1562/12562 2', 'the invoice has the same charges and the same totals, without a review');
do $k$ begin
  perform set_config('q.b', pg_temp.save_quote(null, jsonb_build_array(pg_temp.goods(401, '60')), '{"charges_declined": ["FRT"]}')::jsonb ->> 'quote_id', false);
  perform set_config('o.b', pg_temp.ordered(current_setting('q.b')), false);
  perform pg_temp.save(current_setting('o.b'), pg_temp.lines(current_setting('o.b')));
end $k$;
select is(pg_temp.charges(pg_temp.quote_lines(current_setting('q.b'))) || ' ' || pg_temp.charges(pg_temp.lines(current_setting('o.b'))), 'none none',
  'what the quote declined stays away from its order');

-- ── a business customer in another state of the EU ──
-- its VAT number was checked, or the issuer would not issue the reverse charge
do $k$ begin
  update public.workspaces set feature_flags = feature_flags || '{"vatManagement": true, "supplyClassification": true, "viesVerification": true}' where id = pg_temp.u(101);
  perform set_config('request.jwt.claims', '', true);
  perform public.record_vies_check(current_setting('c.de')::uuid, 'DE123456789', 'valid', 'CHECKED', '');
end $k$;
-- the category of each line the issuer makes of [p_lines] for the customer abroad, or what it misses
create function pg_temp.abroad(p_lines jsonb) returns text language plpgsql as $f$
declare v jsonb; m public.members;
begin
  select * into m from public.members where id = pg_temp.u(201);
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  v := public.customer_quote_dry_run(pg_temp.u(101), m, current_setting('c.de')::uuid, p_lines, pg_temp.today());
  return coalesce((select string_agg(distinct l ->> 'vat_category', ',') || ' ' || count(*) from jsonb_array_elements(v #> '{result,lines}') l
                   having count(*) > 0), v ->> 'missing');
end $f$;
do $k$ begin perform pg_temp.made(jsonb_build_array(pg_temp.service('100'), pg_temp.typed('PACK', '10')), '{}', 'c.de'); end $k$;
select is(pg_temp.abroad(pg_temp.lines(current_setting('o.last'))), 'AE 2', 'the charge and what it goes with come out in the same category');
select is(public.supply_vat_category_for(pg_temp.u(101), pg_temp.today(), 'auto', 'general', 'vat_registered', 'FR', 'DE', 'business', true), 'AE',
  'goods are handed to the category as a general supply, like the charge');
do $k$ begin perform pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100')), '{}', 'c.de'); end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))), '+10@20', 'a draft of goods for a customer abroad has its charge');
select is(pg_temp.abroad(pg_temp.lines(current_setting('o.last'))), '["line_1_goods_cross_border"]',
  'and the issuer still refuses the goods, never the charge');

-- ── a full document ──
select is(pg_temp.made((select jsonb_agg(pg_temp.goods(401, '1')) from generate_series(1, 100))), 'ERR DKQ06 lines_too_many',
  'a charge that would be line 101 is refused like any line 101');

-- ── the codes: who may ──
select is(pg_temp.code(pg_temp.set_code('NEW', '{}', 2)), 'ERR DKN01', 'without the right no code is saved');
select is(pg_temp.code(pg_temp.set_code('NEW', '{}', 4)), 'ERR DKN01', 'nor from another business');
select is(pg_temp.run_as(4, format('select public.charge_codes_v1(%L)::text', pg_temp.u(101))), 'ERR DKN01', 'another business reads no code');
select is(pg_temp.run_as(4, 'select count(*)::text from public.charge_codes'), '0', 'not from the table either');
select is(pg_temp.run_as(3, format('select jsonb_array_length(public.charge_codes_v1(%L))::text', pg_temp.u(101))), '3',
  'whoever issues invoices reads the codes');
select is(pg_temp.code(pg_temp.set_code('FRT', '{"revision": 1}')) like 'ERR DKQ02%', true, 'a code that changed since it was read is refused');
select is(pg_temp.code(pg_temp.set_code('frt')), 'ERR DKQ06 code_taken', 'a code is there once, whatever its capitals');
select is(pg_temp.code(pg_temp.set_code('BAD', c.more)), c.expected, c.why)
  from (values
    (1, '{"vat_mode": "own_rate"}'::jsonb, 'ERR DKQ06 vat_rate_id', 'a rate of its own is named'),
    (2, '{"vat_mode": "own_rate", "vat_rate_id": "00000000-0000-4000-8000-000089700304"}', 'ERR DKQ06 vat_rate_id', 'and is of the business'),
    (3, '{"amount_minor": null}', 'ERR DKQ06 amount_minor', 'an automatic charge has an amount'),
    (4, '{"weight": 3}', 'ERR DKQ06 weight', 'a field a code does not have is refused')
  ) as c(n, more, expected, why) order by c.n;
select ok(exists (select 1 from public.export_tables where table_name = 'charge_codes'), 'the codes are in the export of the business');
select is(pg_temp.run_as(4, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', '', %L::jsonb)::text$s$, pg_temp.u(102),
  current_setting('c.b'), jsonb_build_array(pg_temp.typed('PACK', '5')))), 'ERR DKQ06 line_1_charge', 'a code of another business is unknown');

-- ── switched off ──
do $k$ begin
  perform pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100')));
  update public.workspaces set feature_flags = feature_flags || '{"deliveryCharges": false}' where id = pg_temp.u(101);
end $k$;
select is(pg_temp.run_as(1, format('select public.charge_codes_v1(%L)::text', pg_temp.u(101))), 'ERR DKN01', 'switched off: no code is read');
do $k$ begin perform pg_temp.save(current_setting('o.last'), pg_temp.lines(current_setting('o.last'))); end $k$;
select is(pg_temp.charges(pg_temp.lines(current_setting('o.last'))), 'none', 'the automatic charge of a draft goes at its next save');
select is(pg_temp.made(jsonb_build_array(pg_temp.goods(401, '100'), pg_temp.typed('PACK', '5'))), 'ERR DKQ17 line_2_charge:feature',
  'a typed charge is refused');

select * from finish();
rollback;
