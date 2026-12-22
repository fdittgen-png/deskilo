-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Partial delivery allowed or stopped per level (1283): the line, the order, the customer, its group, the business, else
-- the default, and the most specific level that says something wins. A stopped line leaves whole; when the order itself is
-- stopped, one delivery takes every line that does not allow a part of its own. What is left is told per line and across
-- the orders. Another business reads and writes nothing of the policies. Rolled back.
begin;
select plan(64);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00008950' || lpad(n::text, 4, '0'))::uuid;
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
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;
create function pg_temp.loc(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = p_code
$f$;
create function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;
-- what MAIN holds now
create function pg_temp.main() returns text language sql stable as $$
  select trim_scale(coalesce(sum(quantity), 0))::text from public.stock_balances
   where item_id = pg_temp.u(401) and location_id = pg_temp.loc('MAIN')
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'partialdelivery' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 the owner of business 101; 2 a coworker there without any right; 3 an administrator there; 4 the owner of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(100 + n), 'Partial delivery ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 1 then 1 else 4 end),
       '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
         "goodsDelivery": true, "billingCustomers": true, "salesOrders": true, "configurableSettings": true}',
       '{"admin": ["manageStock", "issueInvoices"]}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas' from generate_series(1, 2) n;
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where vat_regime_confirmed_at is null;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true);
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

create function pg_temp.customer(p_company text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
                       'country_code', 'FR', 'vat_id', 'FR12345678901')))
$$;
do $fixture$
begin
  perform pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(901),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '100', 'from', pg_temp.place('supplier'),
                                         'to', pg_temp.loc('MAIN'))), 'receipt'));
  perform set_config('g.id', pg_temp.run_as(1, format('select public.save_customer_group_v1(%L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(902), '{"code": "SHOP", "name": "Shops"}'))::jsonb ->> 'id', false);
  -- c.g is in the group, c.x in none
  perform set_config('c.g', pg_temp.customer('Grouped SARL'), false);
  perform set_config('c.x', pg_temp.customer('Alone SARL'), false);
  perform pg_temp.run_as(1, format('select public.set_customer_group_v1(%L, %L, %L)::text', pg_temp.u(101),
    current_setting('c.g'), current_setting('g.id')));
end $fixture$;
select is(pg_temp.main(), '100', 'fixture: 100 mugs at MAIN');

-- sets the partial delivery of a group or a customer as user n: true, false, or null to inherit
create function pg_temp.policy(n int, p_ws uuid, p_scope text, p_id text, p_allowed boolean, p_policy text default 'partial_delivery',
  p_claims jsonb default '{}'::jsonb) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.set_sales_policy_v1(%L, %L, %L, %L, %L)::text', p_ws, p_scope, p_id, p_policy, p_allowed),
    p_claims)
$$;
-- sets the business's own value; a refusal stops the file, or every case after it would read the default
create function pg_temp.business(p_allowed boolean) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.set_setting(%L, ''sales.partial_delivery'', %L::jsonb, ''partial delivery test'')::text',
    pg_temp.u(101), to_jsonb(p_allowed)));
  if v like 'ERR %' then raise exception 'the business value was refused: %', v; end if;
  return v;
end $f$;
-- what the five levels give for the customer in the group; a level given as null says nothing
create function pg_temp.winner(p_line boolean, p_order boolean, p_customer boolean, p_group boolean, p_business boolean)
returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.policy(1, pg_temp.u(101), 'customer', current_setting('c.g'), p_customer);
  perform pg_temp.policy(1, pg_temp.u(101), 'group', current_setting('g.id'), p_group);
  delete from public.setting_values where workspace_id = pg_temp.u(101) and key = 'sales.partial_delivery';
  if p_business is not null then perform pg_temp.business(p_business); end if;
  select e.allowed || ' ' || e.source into v
    from public.sales_policy_effective(pg_temp.u(101), 'partial_delivery', current_setting('c.g')::uuid,
      jsonb_build_object('partial_delivery', p_order), jsonb_build_object('partial_delivery', p_line)) e;
  return v;
end $f$;

-- ── the winner and its source ──
select is(pg_temp.winner(c.line, c.ord, c.customer, c.grp, c.business), c.expected, 'the winner is ' || c.expected || ': ' || c.why)
  from (values
    (1, null, null, null, null, null, 'true default', 'nobody says anything'),
    (2, null, null, null, null, false, 'false workspace', 'the business stops'),
    (3, null, null, null, null, true, 'true workspace', 'the business allows in so many words'),
    (4, null, null, null, false, null, 'false group', 'a group stops'),
    (5, null, null, null, true, false, 'true group', 'a group allows over the business'),
    (6, null, null, false, true, null, 'false customer', 'a customer stops over its group'),
    (7, null, null, true, false, false, 'true customer', 'a customer allows over its group and the business'),
    (8, null, true, false, null, null, 'true order', 'an order allows over its customer'),
    (9, null, false, true, true, true, 'false order', 'an order stops over every level above it'),
    (10, true, false, false, false, false, 'true line', 'a line allows over all four'),
    (11, false, true, true, true, true, 'false line', 'a line stops over all four'),
    (12, false, null, null, null, null, 'false line', 'a line alone stops'),
    (13, true, null, null, null, false, 'true line', 'a line allows over the business'),
    (14, null, false, null, false, null, 'false order', 'an order stops, as its group does')
  ) as c(n, line, ord, customer, grp, business, expected, why)
 order by c.n;
-- the levels are left as the default again
do $reset$ begin perform pg_temp.winner(null, null, null, null, null); end $reset$;
select is((select e.allowed || ' ' || e.source from public.sales_policy_effective(pg_temp.u(101), 'delivery_charges',
    current_setting('c.g')::uuid, null, '{"partial_delivery": false}'::jsonb) e), 'true default',
  'the charges policy is on, and is not the partial one');

-- ── the policies of a group and of a customer ──
create function pg_temp.told(p_answer text) returns text language sql immutable as $$
  select case when p_answer like '{%' then coalesce(p_answer::jsonb #>> '{partial_delivery,own}', 'inherit') || '|'
                || (p_answer::jsonb #>> '{partial_delivery,allowed}') || '|' || (p_answer::jsonb #>> '{partial_delivery,source}')
              else p_answer end
$$;
create function pg_temp.policies(n int, p_ws uuid, p_scope text, p_id text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.sales_policies_v1(%L, %L, %L)::text', p_ws, p_scope, p_id))
$$;
select is(pg_temp.told(pg_temp.policy(1, pg_temp.u(101), 'group', current_setting('g.id'), false)), 'false|false|group',
  'a group is stopped');
select is(pg_temp.told(pg_temp.policies(1, pg_temp.u(101), 'customer', current_setting('c.g'))), 'inherit|false|group',
  'its customer inherits the stop, and is told from where');
select is(pg_temp.told(pg_temp.policies(1, pg_temp.u(101), 'customer', current_setting('c.x'))), 'inherit|true|default',
  'a customer of no group does not');
select is(pg_temp.told(pg_temp.policies(1, pg_temp.u(101), 'workspace', null)), 'inherit|true|default',
  'the business inherits the default');
select is(pg_temp.told(pg_temp.policy(1, pg_temp.u(101), 'group', current_setting('g.id'), null)), 'inherit|true|default',
  'the group inherits again');
select is((select count(*)::int from public.sales_policy_overrides), 0, 'and nothing is kept of it');
select is(pg_temp.code(pg_temp.policy(1, pg_temp.u(101), 'customer', pg_temp.u(202)::text, false)), 'DKU04',
  'a member who is no customer has no policy');
select is(pg_temp.code(pg_temp.policy(1, pg_temp.u(101), 'group', pg_temp.u(999)::text, false)), 'DKU12', 'nor an unknown group');
select is(pg_temp.code(pg_temp.policy(1, pg_temp.u(101), 'group', current_setting('g.id'), false, 'free_lunch')), 'DKQ06',
  'there is no third policy');
select is(pg_temp.code(pg_temp.policy(3, pg_temp.u(101), 'group', current_setting('g.id'), false)), 'DKN01',
  'who may issue but not manage customers sets none');
select is(pg_temp.code(pg_temp.policies(2, pg_temp.u(101), 'workspace', null)), 'DKN01', 'who reads neither customers nor orders reads none');
select is(pg_temp.code(pg_temp.policy(1, pg_temp.u(101), 'group', current_setting('g.id'), false, 'partial_delivery',
  '{"client_id": "an-assistant"}')), 'DKU02', 'an assistant sets none');

-- ── another business, and the table itself ──
select is(pg_temp.code(pg_temp.policy(4, pg_temp.u(101), 'group', current_setting('g.id'), false)) || '|'
  || pg_temp.code(pg_temp.policy(4, pg_temp.u(102), 'group', current_setting('g.id'), false)) || '|'
  || pg_temp.code(pg_temp.policy(4, pg_temp.u(102), 'customer', current_setting('c.g'), false)) || '|'
  || pg_temp.code(pg_temp.policies(4, pg_temp.u(101), 'group', current_setting('g.id'))) || '|'
  || pg_temp.code(pg_temp.policies(4, pg_temp.u(102), 'group', current_setting('g.id'))) || '|'
  || pg_temp.code(pg_temp.policies(4, pg_temp.u(102), 'customer', current_setting('c.g'))),
  'DKN01|DKU12|DKU04|DKN01|DKU12|DKU04', 'the owner of another business reads and writes no policy of this one');
do $row$ begin perform pg_temp.policy(1, pg_temp.u(101), 'customer', current_setting('c.x'), true); end $row$;
select is(pg_temp.run_as(1, 'select count(*)::text from public.sales_policy_overrides') || '|'
  || pg_temp.run_as(4, 'select count(*)::text from public.sales_policy_overrides'), '0|0',
  'a direct read of the table gives no row, not even to the owner');
select is(pg_temp.code(pg_temp.run_as(1, format(
  $s$insert into public.sales_policy_overrides (workspace_id, scope, customer_group_id, policy, allowed)
     values (%L, 'group', %L, 'partial_delivery', false) returning id::text$s$, pg_temp.u(101), current_setting('g.id')))),
  '42501', 'nor is it written directly');
select ok(exists (select 1 from public.export_tables where table_name = 'sales_policy_overrides'),
  'the policies are in the export of the business');
do $row$ begin perform pg_temp.policy(1, pg_temp.u(101), 'customer', current_setting('c.x'), null); end $row$;

-- ── orders ──
-- one line of mugs called [p_name]; [p_allowed] is its own policy, null for none
create function pg_temp.goods(p_name text, p_quantity text, p_allowed boolean default null) returns jsonb language sql as $$
  select jsonb_build_object('description', p_name, 'quantity', p_quantity, 'unit_price', '10',
    'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(401), 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
    || case when p_allowed is null then '{}'::jsonb
            else jsonb_build_object('policies', jsonb_build_object('partial_delivery', p_allowed)) end
$$;
-- saves a draft of [p_order] (null: a new one) for the customer named by the setting [p_customer]; the server's answer
create function pg_temp.save(p_order text, p_customer text, p_lines jsonb, p_header jsonb default null) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '', '', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_order,
    (select r.draft_version from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'),
    current_setting(p_customer), p_lines, p_header))
$$;
create function pg_temp.confirm(p_order text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101), p_order,
      r.revision, r.draft_version))
    from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'
$$;
-- a confirmed order; its id, or the refusal
create function pg_temp.order_of(p_customer text, p_lines jsonb, p_header jsonb default null) returns text language plpgsql as $f$
declare v text := pg_temp.save(null, p_customer, p_lines, p_header);
begin
  if v not like '{%' then return v; end if;
  v := v::jsonb ->> 'order_id';
  perform pg_temp.confirm(v);
  return v;
end $f$;
create function pg_temp.line(p_order text, p_name text) returns text language sql stable as $$
  select e ->> 'line_id' from public.customer_order_revisions r, jsonb_array_elements(r.lines) e
   where r.order_id = p_order::uuid and e ->> 'description' = p_name order by r.revision desc limit 1
$$;
-- delivers from [p_order] the quantities [p_parts] names by line ({"A": "3"}), as request r
create function pg_temp.deliver(p_order text, p_parts jsonb, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), p_order,
    (select jsonb_agg(jsonb_build_object('line_id', pg_temp.line(p_order, p.key), 'quantity', p.value)) from jsonb_each_text(p_parts) p),
    pg_temp.u(r)))
$$;
-- the order's delivery as user n reads it: the state, then each line as ordered/delivered/left allowed source together
create function pg_temp.delivery(p_order text, n int default 1) returns text language sql as $$
  select coalesce((d ->> 'state') || (select string_agg(' ' || (l ->> 'ordered') || '/' || (l ->> 'delivered') || '/' || (l ->> 'left')
           || ' ' || (l ->> 'allowed') || ' ' || (l ->> 'source') || ' ' || (l ->> 'together'), ',' order by x.i)
           from jsonb_array_elements(d -> 'lines') with ordinality x(l, i)), 'no delivery')
    from (select pg_temp.run_as(n, format('select (public.customer_order_v1(%L, %L) -> ''delivery'')::text', pg_temp.u(101), p_order))::jsonb d) x
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- the business stops: the order leaves in one delivery
do $stop$ begin perform pg_temp.business(false); end $stop$;
select set_config('o.a', pg_temp.order_of('c.x', jsonb_build_array(pg_temp.goods('A', '5'), pg_temp.goods('B', '3'))), false);
select is(pg_temp.delivery(current_setting('o.a')), 'none 5/0/5 false workspace true, 3/0/3 false workspace true',
  'a stopped order says that nothing left yet and that its lines go together');
select is(pg_temp.deliver(current_setting('o.a'), '{"A": "3"}', 910), 'ERR DKJ05 ' || pg_temp.line(current_setting('o.a'), 'A') || ':5',
  'a part of a stopped line is refused, with the line and what is left of it');
select is(pg_temp.deliver(current_setting('o.a'), '{"A": "5"}', 911), 'ERR DKJ06 ' || pg_temp.line(current_setting('o.a'), 'B') || ':3',
  'one line alone is refused, with the line that is missing');
select is(pg_temp.code(pg_temp.deliver(current_setting('o.a'), '{"A": "6", "B": "3"}', 912)), 'DKJ03', 'more than is left is told as such');
select is(pg_temp.main(), '100', 'and nothing has moved');
select is(pg_temp.code(pg_temp.deliver(current_setting('o.a'), '{"A": "5", "B": "3"}', 913)), 'ok', 'both lines whole are accepted');
select is(pg_temp.delivery(current_setting('o.a')), 'complete 5/5/0 false workspace true, 3/3/0 false workspace true',
  'and the order is delivered whole');

-- the same, line A allows
select set_config('o.b', pg_temp.order_of('c.x', jsonb_build_array(pg_temp.goods('A', '5', true), pg_temp.goods('B', '3'))), false);
select is(pg_temp.code(pg_temp.deliver(current_setting('o.b'), '{"A": "2", "B": "3"}', 920)), 'ok',
  'a line that allows it leaves in part beside the stopped one');
select set_config('o.c', pg_temp.order_of('c.x', jsonb_build_array(pg_temp.goods('A', '5', true), pg_temp.goods('B', '3'))), false);
select is(pg_temp.code(pg_temp.deliver(current_setting('o.c'), '{"B": "2"}', 921)), 'DKJ05', 'a part of B is refused');
select is(pg_temp.code(pg_temp.deliver(current_setting('o.c'), '{"B": "3"}', 922)), 'ok', 'B whole leaves without A');
select is(pg_temp.delivery(current_setting('o.c')), 'partial 5/0/5 true line false, 3/3/0 false workspace true',
  'and A is still to deliver, by its own word');
select is(pg_temp.code(pg_temp.deliver(current_setting('o.c'), '{"A": "2"}', 923)), 'ok', 'a part of A leaves once B is gone');
do $allow$ begin perform pg_temp.business(true); end $allow$;

-- the business allows, line B stops
select set_config('o.d', pg_temp.order_of('c.x', jsonb_build_array(pg_temp.goods('A', '5'), pg_temp.goods('B', '3', false))), false);
select is(pg_temp.code(pg_temp.deliver(current_setting('o.d'), '{"B": "2"}', 930)) || '|'
  || pg_temp.code(pg_temp.deliver(current_setting('o.d'), '{"A": "2"}', 931)), 'DKJ05|ok',
  'a part of the stopped line is refused, a part of the other leaves without it');

-- a customer over its group, an order over its customer
do $levels$
begin
  perform pg_temp.policy(1, pg_temp.u(101), 'group', current_setting('g.id'), true);
  perform pg_temp.policy(1, pg_temp.u(101), 'customer', current_setting('c.g'), false);
end $levels$;
select set_config('o.e', pg_temp.order_of('c.g', jsonb_build_array(pg_temp.goods('A', '5'))), false);
select set_config('o.f', pg_temp.order_of('c.g', jsonb_build_array(pg_temp.goods('A', '5')), '{"policies": {"partial_delivery": true}}'), false);
select is(pg_temp.code(pg_temp.deliver(current_setting('o.e'), '{"A": "2"}', 940)) || '|'
  || pg_temp.code(pg_temp.deliver(current_setting('o.f'), '{"A": "2"}', 941)), 'DKJ05|ok',
  'the customer''s stop holds over its group, the order''s word over its customer');
do $levels$
begin
  perform pg_temp.policy(1, pg_temp.u(101), 'group', current_setting('g.id'), null);
  perform pg_temp.policy(1, pg_temp.u(101), 'customer', current_setting('c.g'), null);
end $levels$;

-- 6 of 12, the same request again, then 7; the next part after a stop
select set_config('o.g', pg_temp.order_of('c.g', jsonb_build_array(pg_temp.goods('A', '12'))), false);
select set_config('m.before', pg_temp.main(), false);
select set_config('d.g', pg_temp.deliver(current_setting('o.g'), '{"A": "6"}', 950), false);
select is(current_setting('d.g')::jsonb #>> '{lines,0,left}', '6', '6 of 12 leave 6');
select is(pg_temp.deliver(current_setting('o.g'), '{"A": "6"}', 950)::jsonb ->> 'delivery_id', current_setting('d.g')::jsonb ->> 'delivery_id',
  'the same request answers the first delivery');
select is(current_setting('m.before')::int - pg_temp.main()::int, 6, 'and the stock moved once');
select is(pg_temp.deliver(current_setting('o.g'), '{"A": "7"}', 951), 'ERR DKJ03 ' || pg_temp.line(current_setting('o.g'), 'A') || ':6',
  '7 more are refused');
do $later$ begin perform pg_temp.policy(1, pg_temp.u(101), 'customer', current_setting('c.g'), false); end $later$;
select is(pg_temp.delivery(current_setting('o.g'), 3), 'partial 12/6/6 false customer true',
  'another person sees 6 left, and whose stop holds');
select is(pg_temp.code(pg_temp.deliver(current_setting('o.g'), '{"A": "2"}', 952)), 'DKJ05', 'the stop set later refuses the next part');

-- ── the backlog ──
create function pg_temp.backlog(n int, p_ws uuid) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.order_backlog_v1(%L)::text', p_ws))
$$;
select is((select string_agg(b ->> 'description' || ' ' || (b ->> 'delivered') || '/' || (b ->> 'ordered') || ' ' || (b ->> 'left')
                             || ' ' || (b ->> 'allowed') || ' ' || (b ->> 'source'), ',')
             from jsonb_array_elements(pg_temp.backlog(1, pg_temp.u(101))::jsonb) b where b ->> 'order_id' = current_setting('o.g')),
  'A 6/12 6 false customer', 'the backlog has the line with what is left of it');
select is((select count(*)::int from jsonb_array_elements(pg_temp.backlog(1, pg_temp.u(101))::jsonb) b
            where b ->> 'order_id' = current_setting('o.a')), 0, 'and no line of an order delivered whole');
select is(pg_temp.code(pg_temp.backlog(2, pg_temp.u(101))) || '|' || pg_temp.code(pg_temp.backlog(4, pg_temp.u(101))), 'DKN01|DKN01',
  'a coworker and another business read no backlog');

-- ── an order invoiced before deliveries were switched on ──
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
do $off$
declare v_p jsonb;
begin
  perform set_config('o.h', pg_temp.order_of('c.x', jsonb_build_array(pg_temp.goods('A', '4'))), false);
  v_p := pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), current_setting('o.h'), pg_temp.today(), pg_temp.today() + 30))::jsonb;
  perform set_config('i.h', pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text',
    pg_temp.u(101), current_setting('o.h'), v_p ->> 'draft_revision', pg_temp.u(960))), false);
end $off$;
select is(pg_temp.delivery(current_setting('o.h')) || '|' || pg_temp.code(pg_temp.backlog(1, pg_temp.u(101))), 'no delivery|DKJ01',
  'with deliveries off an order says nothing of one, and there is no backlog');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
select is(pg_temp.delivery(current_setting('o.h')) || '|' || (
    select count(*)::text from jsonb_array_elements(pg_temp.backlog(1, pg_temp.u(101))::jsonb) b where b ->> 'order_id' = current_setting('o.h')),
  'complete 4/4/0 true workspace false|0', 'switched on later, the goods that left with the invoice are delivered and not in the backlog');

-- ── what a save keeps, and an amendment ──
select is(pg_temp.save(null, 'c.x', jsonb_build_array(pg_temp.goods('A', '5')), '{"policies": {"partial_delivery": "no"}}') || '|'
  || pg_temp.save(null, 'c.x', jsonb_build_array(pg_temp.goods('A', '5')), '{"policies": {"free_lunch": true}}'),
  'ERR DKQ06 policies|ERR DKQ06 policies', 'an order''s policies are the two known ones, on or off');
select is(pg_temp.save(null, 'c.x', jsonb_build_array(pg_temp.goods('A', '5') || '{"policies": [1]}'::jsonb)), 'ERR DKQ06 line_1_policies',
  'and so are a line''s');
select set_config('o.i', pg_temp.save(null, 'c.x', jsonb_build_array(pg_temp.goods('A', '5', false)),
  '{"policies": {"partial_delivery": false, "delivery_charges": null}}')::jsonb ->> 'order_id', false);
-- the policies stored in the newest revision: the order's, then the line's
create function pg_temp.stored(p_order text) returns text language sql stable as $$
  select coalesce((r.header -> 'policies')::text, 'none') || '|' || coalesce((r.lines #> '{0,policies}')::text, 'none')
    from public.customer_order_revisions r where r.order_id = p_order::uuid order by r.revision desc limit 1
$$;
select is(pg_temp.stored(current_setting('o.i')), '{"partial_delivery": false}|{"partial_delivery": false}',
  'a policy given as null is none, the others are kept');
do $old$ begin perform pg_temp.save(current_setting('o.i'), 'c.x', jsonb_build_array(
  pg_temp.goods('A', '5') || jsonb_build_object('line_id', pg_temp.line(current_setting('o.i'), 'A'))), '{}'); end $old$;
select is(pg_temp.stored(current_setting('o.i')), '{"partial_delivery": false}|{"partial_delivery": false}',
  'an app that knows no policy loses none');
do $clear$ begin perform pg_temp.save(current_setting('o.i'), 'c.x', jsonb_build_array(pg_temp.goods('A', '5')
  || jsonb_build_object('line_id', pg_temp.line(current_setting('o.i'), 'A'), 'policies', null)), '{"policies": {}}'); end $clear$;
select is(pg_temp.stored(current_setting('o.i')), 'none|none', 'and named as nothing they are removed');
-- a stop only in an open amendment does not hold yet
do $amend$
begin
  perform pg_temp.confirm(current_setting('o.i'));
  perform pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.i')));
  perform pg_temp.save(current_setting('o.i'), 'c.x', jsonb_build_array(pg_temp.goods('A', '5')
    || jsonb_build_object('line_id', pg_temp.line(current_setting('o.i'), 'A'))), '{"policies": {"partial_delivery": false}}');
end $amend$;
select is(pg_temp.code(pg_temp.deliver(current_setting('o.i'), '{"A": "1"}', 970)), 'ok', 'a stop in an open amendment does not hold yet');
do $amended$ begin perform pg_temp.confirm(current_setting('o.i')); end $amended$;
select is(pg_temp.code(pg_temp.deliver(current_setting('o.i'), '{"A": "1"}', 971)), 'DKJ05', 'confirmed, it does');

select * from finish();
rollback;
