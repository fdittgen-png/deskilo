-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A cost rule names a site: its share goes to the offices of the site in equal parts, to the cent, line by line, and
-- stays on the site while it has none. What spreads the rent of a lease is read from the bill of its rent.
begin;
select plan(43);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0053' || lpad(n::text, 8, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'u' || i || '@rule-site.test', '', now(), now(), now()
  from generate_series(1, 5) i;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(9 + n), 'Rule site ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
       '{"moneyTab":true,"invoicing":true,"purchases":true,"purchaseAnalytics":true,"supplyExpenses":true,"inputVat":true,"premisesLease":true,"scheduledExpenses":true,"vatManagement":true,"customRoles":true}'
  from generate_series(1, 2) n;
-- 1 owns both businesses; 2 reads the finances and the analyses; 3 only the finances; 4 only the analyses; 5 is a member
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(20 + i), pg_temp.u(10), pg_temp.u(i), i = 1, i = 1, 'active' from generate_series(1, 5) i;
do $seed$
declare r uuid; x record;
begin
  for x in select * from (values (2, array['viewFinances', 'viewAnalytics']), (3, array['viewFinances']), (4, array['viewAnalytics'])) v(who, rights) loop
    insert into public.workspace_roles (workspace_id, key, permissions) values (pg_temp.u(10), 'reader' || x.who, x.rights) returning id into r;
    insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(10), r, pg_temp.u(20 + x.who));
  end loop;
  if (public.default_site(pg_temp.u(10))).id is null then
    insert into public.sites (workspace_id, name, is_default) values (pg_temp.u(10), 'Main', true);
  end if;
  perform set_config('t.main', (public.default_site(pg_temp.u(10))).id::text, true);
end $seed$;
insert into public.expense_categories (workspace_id, code, label)
select pg_temp.u(10), 'k' || i, 'K' || i from generate_series(1, 9) i;
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values (pg_temp.u(91), pg_temp.u(10), '1', 'Lessor', 'active');
-- Quai has three offices on two floors, Vide none; the floor Loft names no site; 39 is a site of the other business
insert into public.sites (id, workspace_id, name, is_default) values
  (pg_temp.u(31), pg_temp.u(10), 'Quai', false), (pg_temp.u(32), pg_temp.u(10), 'Vide', false), (pg_temp.u(39), pg_temp.u(11), 'Abroad', false);
insert into public.levels (id, workspace_id, name, site_id) values
  (pg_temp.u(41), pg_temp.u(10), 'Ground', pg_temp.u(31)), (pg_temp.u(42), pg_temp.u(10), 'First', pg_temp.u(31)),
  (pg_temp.u(43), pg_temp.u(10), 'Loft', null);
update public.levels set site_id = null where id = pg_temp.u(43);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(51), pg_temp.u(10), pg_temp.u(41), 'A', 0, 0, 5, 5), (pg_temp.u(52), pg_temp.u(10), pg_temp.u(42), 'B', 0, 0, 5, 5),
  (pg_temp.u(53), pg_temp.u(10), pg_temp.u(41), 'C', 5, 0, 5, 5), (pg_temp.u(54), pg_temp.u(10), pg_temp.u(43), 'L', 0, 0, 5, 5);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values (pg_temp.u(61), pg_temp.u(10), pg_temp.u(54), 1, 1, 1, 1);

-- what a person is told, as text; a refusal answers its message
create function pg_temp.ask(p_who int, p_sql text) returns text language plpgsql as $$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
exception when others then
  return 'refused: ' || sqlerrm;
end $$;
-- one approved bill with one operating line for every amount
create function pg_temp.bill(p_category text, p_day date, p_net int[], p_place jsonb default '{}', p_kind text default 'bill')
returns uuid language plpgsql as $$
declare v uuid; v_said text;
begin
  v_said := pg_temp.ask(1, format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.u(10), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.u(91), 'category', p_category, 'original_reference', gen_random_uuid()::text,
      'original_date', p_day, 'due_on', p_day + 30, 'payer_kind', 'unpaid',
      'lines', (select jsonb_agg(jsonb_build_object('description', 'Line', 'gross_cents', n, 'net_cents', n, 'tax_cents', 0,
        'tax_rate_percent', 0, 'recoverable_tax_cents', 0, 'nonrecoverable_tax_cents', 0, 'recognition_kind', 'operating')
        || case when jsonb_typeof(p_place) = 'array' then p_place -> (o::int - 1) else p_place end order by o)
        from unnest(p_net) with ordinality as a(n, o)))));
  if v_said like 'refused%' then raise exception '%', v_said; end if;
  v := (v_said::jsonb ->> 'purchase_id')::uuid;
  update public.purchase_documents set state = 'approved', kind = p_kind, decided_by_member_id = pg_temp.u(21), decided_at = now() where id = v;
  return v;
end $$;
create function pg_temp.rule(p_scope jsonb, p_basis text, variadic p_weights text[]) returns text language sql as $$
  -- a weight is kind:number of the place:weight
  select pg_temp.ask(1, format('select public.save_cost_allocation_rule_v1(%L, null, 0, %L::jsonb, %L)', pg_temp.u(10),
    jsonb_build_object('effective_from', '2026-01-01', 'basis', p_basis, 'weights', (
      select jsonb_agg(jsonb_build_object('resource_kind', split_part(w, ':', 1), 'weight', split_part(w, ':', 3)::int,
               'resource_id', case split_part(w, ':', 2) when 'main' then current_setting('t.main') else pg_temp.u(split_part(w, ':', 2)::int)::text end))
        from unnest(p_weights) w)) || p_scope, gen_random_uuid()));
$$;
-- how a category's lines of some days are spread: kind, the last two digits of the place, cents, in the order of the places
create function pg_temp.spread(p_category text, p_from date default '2026-01-01', p_to date default '2026-12-31') returns text language sql as $$
  select string_agg(concat_ws(':', s.resource_kind, case when s.resource_id = current_setting('t.main') then 'main' else right(s.resource_id, 2) end, s.minor),
                    ' ' order by s.dated, s.line_id, s.resource_kind, s.resource_id)
    from public.cost_allocation_line_shares(pg_temp.u(10), p_from, p_to) s
    join public.purchase_documents d on d.id = s.purchase_id where d.category = p_category;
$$;
create function pg_temp.kpi(p_from text, p_to text) returns jsonb language sql as $$
  select pg_temp.ask(1, format('select public.kpi_cost_allocation(%L, %L, %L)', pg_temp.u(10), p_from, p_to))::jsonb;
$$;

-- ── a site and its offices ─────────────────────────────────────────────────────────────────────────────
select is((select string_agg(right(o::text, 2), ' ' order by o) from public.site_offices_on(pg_temp.u(10), pg_temp.u(31), '2026-03-05') o),
  '51 52 53', 'the offices of a site on all its floors');
select is((select string_agg(right(o::text, 2), ' ' order by o) from public.site_offices_on(pg_temp.u(10), current_setting('t.main')::uuid, '2026-03-05') o),
  '54', 'a floor without a site belongs to the default site');
select is((select count(*)::int from public.site_offices_on(pg_temp.u(11), pg_temp.u(31), '2026-03-05')), 0, 'no office for another business');
select ok(not has_function_privilege('authenticated', 'public.site_offices_on(uuid, uuid, date)', 'execute')
      and not has_function_privilege('anon', 'public.site_offices_on(uuid, uuid, date)', 'execute'), 'the app does not call it');

select matches(pg_temp.rule('{"category": "K1"}', 'By site', 'site:31:1'), '"rule_id"', 'a rule may name a site');
do $$ begin perform pg_temp.bill('K1', '2026-01-05', array[10000]); end $$;
select is(pg_temp.spread('K1'), 'office:51:3334 office:52:3333 office:53:3333', '100.00 on a site with three offices: 33.34, 33.33 and 33.33');
select is((select string_agg(distinct s.positive || '/' || s.outcome || '/' || s.basis, ' ') from public.cost_allocation_line_shares(pg_temp.u(10), '2026-01-05', '2026-01-05') s),
  '3/rule/By site', 'one site with three offices is shared by three places, and its rule is named');

do $$ begin
  perform pg_temp.rule('{"category": "K2"}', 'Site and desk', 'site:31:2', 'desk:61:1');
  perform pg_temp.bill('K2', '2026-01-06', array[10000]);
  perform pg_temp.bill('K2', '2026-01-07', array[10001], '{}', 'credit_note');
end $$;
select is(pg_temp.spread('K2', '2026-01-06', '2026-01-06'), 'desk:61:3333 office:51:2223 office:52:2222 office:53:2222', 'a site beside a desk, 2 to 1');
select is(pg_temp.spread('K2', '2026-01-07', '2026-01-07'), 'desk:61:-3334 office:51:-2223 office:52:-2222 office:53:-2222',
  'a credit note gives back by its absolute value: 100.01, 2 to 1');

-- months read one by one and as one range
do $$ begin
  perform pg_temp.bill('K1', '2026-02-05', array[1, 10001]);
  perform pg_temp.bill('K1', '2026-03-05', array[9999, 200]);
end $$;
create function pg_temp.received(variadic p_kpis jsonb[]) returns text language sql as $$
  select string_agg(x.rid || ':' || x.minor, ' ' order by x.rid) from (
    select right(r ->> 'resource_id', 2) as rid, sum((r ->> 'allocated_minor')::bigint) as minor
      from unnest(p_kpis) k cross join lateral jsonb_array_elements(k -> 'resources') r group by 1) x;
$$;
select is(pg_temp.received(pg_temp.kpi('2026-01', '2026-01'), pg_temp.kpi('2026-02', '2026-02'), pg_temp.kpi('2026-03', '2026-03')),
  pg_temp.received(pg_temp.kpi('2026-01', '2026-03')), 'three months one by one and as one range: the same cents');
select is((select sum((r ->> 'allocated_minor')::bigint) from jsonb_array_elements(pg_temp.kpi('2026-01', '2026-03') -> 'resources') r)::int, 30200,
  'they add up to the lines');

-- a site without an office
do $$ begin
  perform pg_temp.rule('{"category": "K3"}', 'Empty site', 'site:32:1');
  perform pg_temp.rule('{"category": "K4"}', 'Empty site and desk', 'site:32:1', 'desk:61:1');
  perform pg_temp.bill('K3', '2026-04-05', array[5000]);
  perform pg_temp.bill('K4', '2026-04-06', array[2001]);
  perform pg_temp.bill('K9', '2026-04-07', array[700], jsonb_build_object('cost_site_id', pg_temp.u(32)));
end $$;
select is(pg_temp.spread('K3') || ' ' || pg_temp.spread('K4'), 'site:32:5000 desk:61:1001 site:32:1000', 'a site without an office keeps its part');
select is((select concat_ws('/', s.outcome, s.basis, s.revision, s.positive) from public.cost_allocation_line_shares(pg_temp.u(10), '2026-04-05', '2026-04-05') s),
  'rule/Empty site/1/1', 'with its rule and its revision, as one place');
select set_config('t.k', pg_temp.kpi('2026-04', '2026-04')::text, true);
select is((select string_agg(concat_ws(':', s ->> 'name', s ->> 'placed_minor', s ->> 'resources_minor'), ' ' order by s ->> 'name')
             from jsonb_array_elements(current_setting('t.k')::jsonb -> 'sites') s where s ->> 'site_id' = pg_temp.u(32)::text),
  'Vide:6700:0', 'the figures: what the rules left on the site and what a bill placed there');
select is(pg_temp.received(current_setting('t.k')::jsonb), '61:1001', 'a site is never one of the resources');
select is((select concat_ws('/', k ->> 'operating_costs_minor', k ->> 'direct_minor', k ->> 'shared_minor', k ->> 'placed_minor', k ->> 'unallocated_minor')
             from (select current_setting('t.k')::jsonb as k) x), '7701/5700/2001/700/0',
  'direct and shared add up to the costs; placed stays what the lines name themselves');
select is((select string_agg(concat_ws(':', l ->> 'outcome', l ->> 'share_minor', coalesce(l ->> 'basis', '-')), ' ' order by l ->> 'dated')
             from jsonb_array_elements(pg_temp.ask(1, format('select public.kpi_cost_allocation_lines(%L, %L, %L, %L, %L)',
               pg_temp.u(10), '2026-04', '2026-04', 'site', pg_temp.u(32)))::jsonb -> 'lines') l),
  'rule:5000:Empty site rule:1000:Empty site and desk site:700:-', 'the lines behind the site name the rule that left them there');

-- the default site
do $$ begin
  perform pg_temp.rule('{"category": "K5"}', 'Main site', 'site:main:1');
  perform pg_temp.bill('K5', '2026-05-05', array[900]);
end $$;
select is(pg_temp.spread('K5'), 'office:54:900', 'the office of a floor without a site takes the part of the default site');
select is((select s ->> 'resources_minor' from jsonb_array_elements(pg_temp.kpi('2026-05', '2026-05') -> 'sites') s where s ->> 'site_id' = current_setting('t.main')),
  '900', 'and the default site shows it');
select is((select l ->> 'share_minor' from jsonb_array_elements(pg_temp.ask(1, format('select public.kpi_cost_allocation_lines(%L, %L, %L, %L, %L)',
               pg_temp.u(10), '2026-05', '2026-05', 'site', current_setting('t.main')))::jsonb -> 'lines') l), '900', 'with the line behind it');

-- an office weighed by itself, by its floor and by its site
do $$ begin
  perform pg_temp.rule('{"category": "K6"}', 'Twice', 'site:31:3', 'office:52:1', 'level:41:1', 'office:54:0');
  perform pg_temp.bill('K6', '2026-06-05', array[10000]);
end $$;
select is(pg_temp.spread('K6'), 'level:41:2000 office:51:2000 office:52:4000 office:53:2000 office:54:0', 'an office weighed twice is one row with the sum');
select is((select distinct s.positive from public.cost_allocation_line_shares(pg_temp.u(10), '2026-06-05', '2026-06-05') s), 4,
  'four places receive something: a weight of 0 is none');
select is((select count(*)::int from (select s.line_id from public.cost_allocation_line_shares(pg_temp.u(10), '2026-01-01', '2026-12-31') s
             group by s.line_id having sum(s.minor) <> min(s.cost) or count(*) filter (where s.line_first) <> 1
                                    or count(*) <> count(distinct s.resource_kind || s.resource_id)) x), 0,
  'the shares of every line add up to it to the cent, one of them is its first and no place comes twice');

-- what a rule may name
select is(pg_temp.rule('{"category": "K7"}', 'Foreign', 'site:39:1'), 'refused: unknown resource site:' || pg_temp.u(39), 'a site of another business is refused');
select is(pg_temp.rule('{"category": "K7"}', 'Nothing', 'house:31:1'),
  'refused: a weight names a site, level, office, desk or seat and a whole number from 0', 'the refusal names the site among the kinds');
select is(pg_temp.rule('{"category": "K7"}', 'Twice the site', 'site:31:1', 'site:31:2'), 'refused: a resource is named twice', 'a site is named once');

-- a floor that moves
update public.levels set site_id = pg_temp.u(32) where id = pg_temp.u(42);
select is(pg_temp.spread('K1', '2026-01-05', '2026-01-05') || ' ' || pg_temp.spread('K3'), 'office:51:3334 office:52:3333 office:53:3333 site:32:5000',
  'after a floor moved to another site its offices keep their share of the days before');
update public.levels set site_id = pg_temp.u(31) where id = pg_temp.u(42);

-- ── what spreads the rent of a lease ───────────────────────────────────────────────────────────────────
select set_config('t.lease', pg_temp.ask(1, format('select public.save_premises_lease_v1(%L, null, 0, %L::jsonb, %L)', pg_temp.u(10),
  jsonb_build_object('supplier_id', pg_temp.u(91), 'premises', 'Quai', 'starts_on', '2026-01-01', 'places', jsonb_build_array(jsonb_build_object('kind', 'site', 'id', pg_temp.u(31)))), pg_temp.u(5001))), true);
select ok(current_setting('t.lease') like '{%', 'the owner keeps a lease of the site');
create function pg_temp.lease() returns uuid language sql as $$ select (current_setting('t.lease')::jsonb ->> 'id')::uuid $$;
create function pg_temp.told(p_who int, p_lease uuid default null) returns text language sql as $$
  select pg_temp.ask(p_who, format('select public.lease_rent_spread_v1(%L, %L)', pg_temp.u(10), coalesce(p_lease, pg_temp.lease())));
$$;
create function pg_temp.short(p text) returns text language sql as $$
  select concat_ws('/', j ->> 'state', j ->> 'billed_on', j ->> 'category', j ->> 'basis', j ->> 'revision') from (select p::jsonb as j) x;
$$;
select is(pg_temp.short(pg_temp.told(1)), 'no_bill', 'a draft has no bill of its rent');
do $$ begin
  perform pg_temp.ask(1, format('select public.add_lease_term_v1(%L, %L, %s, %L, %L, 100000, 1, %L, %L)', pg_temp.u(10), pg_temp.lease(),
    current_setting('t.lease')::jsonb ->> 'revision', 'rent', '', '2026-01-01', pg_temp.u(5002)));
  -- the periods this file links bills to: one for every bill, of the rent and of a second amount of the lease
  insert into public.expense_occurrences (id, schedule_id, workspace_id, member_id, due_on, amount_cents)
  select pg_temp.u(700 + i), t.schedule_id, pg_temp.u(10), pg_temp.u(21), date '2036-01-01' + i, 100000
    from public.lease_terms t cross join generate_series(1, 9) i where t.lease_id = pg_temp.lease();
end $$;
create function pg_temp.link(p_bill uuid, p_period int, p_kind text default 'match', p_original uuid default null) returns uuid language sql as $$
  insert into public.purchase_commitment_matches (workspace_id, occurrence_id, purchase_id, purchase_line_id, kind, allocated_cents, currency,
    original_match_id, request_id, actor_member_id)
  select pg_temp.u(10), pg_temp.u(700 + p_period), p_bill, (select l.id from public.purchase_lines l where l.purchase_id = p_bill order by l.line_no limit 1),
         p_kind, case p_kind when 'reversal' then -100 else 100 end, 'EUR', p_original, gen_random_uuid(), pg_temp.u(21)
  returning id;
$$;
select is(pg_temp.short(pg_temp.told(1)), 'no_bill', 'a running lease whose rent has no bill yet');
do $$ begin perform pg_temp.link(pg_temp.bill('K8', '2026-07-01', array[100000]), 1); end $$;
select is(pg_temp.short(pg_temp.told(1)), 'none/2026-07-01/K8', 'no rule and no place: the rent is not spread');
do $$ begin perform pg_temp.link(pg_temp.bill('K1', '2026-07-02', array[100000]), 2); end $$;
select is(pg_temp.short(pg_temp.told(1)), 'rule/2026-07-02/K1/By site/1', 'the newest bill, and the rule that spreads it');
select is(pg_temp.told(1)::jsonb ->> 'rule_id', (select r.rule_id::text from public.bi_cost_allocation_rules r where r.basis = 'By site'), 'the rule is named to be opened');
do $$ begin perform pg_temp.link(pg_temp.bill('K8', '2026-07-03', array[100000], jsonb_build_object('resource_kind', 'office', 'resource_id', pg_temp.u(51))), 3); end $$;
select is(pg_temp.short(pg_temp.told(1)), 'placed/2026-07-03/K8', 'the bill names a place');
do $$ begin perform pg_temp.link(pg_temp.bill('K8', '2026-07-04', array[100000], jsonb_build_object('cost_site_id', pg_temp.u(31))), 4); end $$;
select is(pg_temp.short(pg_temp.told(1)), 'site/2026-07-04/K8', 'the bill names a site');
do $$ begin
  perform pg_temp.rule('{"category": "K7"}', 'One', 'site:31:1');
  perform pg_temp.rule('{"category": "K7"}', 'Two', 'desk:61:1');
  perform pg_temp.link(pg_temp.bill('K7', '2026-07-05', array[100000]), 5);
end $$;
select is(pg_temp.short(pg_temp.told(1)), 'conflict/2026-07-05/K7', 'two rules claim it');
do $$ begin perform pg_temp.link(pg_temp.bill('K8', '2026-07-06', array[90000, 10000],
  jsonb_build_array('{}'::jsonb, jsonb_build_object('cost_site_id', pg_temp.u(31)))), 6); end $$;
select is(pg_temp.short(pg_temp.told(1)), 'mixed/2026-07-06/K8', 'its lines are spread in different ways');
do $$ begin
  perform pg_temp.rule('{"category": "K9"}', 'Nothing weighs', 'site:31:0');
  perform pg_temp.link(pg_temp.bill('K9', '2026-07-07', array[100000]), 7);
end $$;
select is(pg_temp.short(pg_temp.told(1)), 'none/2026-07-07/K9', 'a rule whose weights are all 0 spreads nothing');
do $$ declare v uuid := pg_temp.bill('K1', '2026-07-08', array[100000]); begin
  perform pg_temp.link(v, 8, 'reversal', pg_temp.link(v, 8));
end $$;
select is(pg_temp.short(pg_temp.told(1)), 'none/2026-07-07/K9', 'a bill whose link was taken back does not count');

select is(pg_temp.short(pg_temp.told(2)), 'none/2026-07-07/K9', 'who reads the finances and the analyses reads it');
select is(pg_temp.told(3) || ' | ' || pg_temp.told(4) || ' | ' || pg_temp.told(5),
  'refused: not allowed to read what spreads the rent | refused: you may not read the lease | refused: you may not read the lease',
  'one of the two rights is not enough, and a member without them reads nothing');
select is(pg_temp.told(1, pg_temp.u(99)), 'refused: unknown lease', 'a lease of nobody here');
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"purchaseAnalytics": false}' where id = pg_temp.u(10); end $$;
select is(pg_temp.told(1), 'refused: the purchase figures are not enabled for this workspace', 'the figures switched off');
select * from finish();
rollback;
