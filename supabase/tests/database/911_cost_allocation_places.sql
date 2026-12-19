-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5208 / 1216: the place a purchase line names (0587) is honoured. Under a category rule of 1:1 over two desks, a
-- line of 200.00 that names the second desk is counted whole on it; a line of 300.00 that names only a site and that
-- no rule spreads is counted on that site; a line that names nothing, or only a site, under the rule is spread. The
-- answer's sites list says per site what was placed on it and what its resources received; the two lists are never
-- added. A line that names its desk and is also named by a line rule is a conflict, unallocated, until the line rule
-- is retired.
begin;
select plan(13);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values ('00000000-0000-4000-8000-0000052091a1','00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated','a1@alloc5209.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags) values
 ('00000000-0000-4000-8000-0000052091b1','Alloc places','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000052091a1','dev',
  '{"moneyTab":true,"invoicing":true,"purchases":true,"purchaseAnalytics":true,"supplyExpenses":true,"inputVat":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000052091c1','00000000-0000-4000-8000-0000052091b1','00000000-0000-4000-8000-0000052091a1',true,true,'active');
insert into public.expense_categories (workspace_id, code, label)
select w.id, c, initcap(c) from public.workspaces w cross join unnest(array['cleaning', 'rent']) c
 where w.id in ('00000000-0000-4000-8000-0000052091b1')
   and not exists (select 1 from public.expense_categories e where e.workspace_id = w.id and e.code = c);
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
 ('00000000-0000-4000-8000-0000052091f1','00000000-0000-4000-8000-0000052091b1','1','Nettoyage SA','active');
-- Rue Haute holds the floor and its two desks; Quai Bas holds no resource.
insert into public.sites (id, workspace_id, name, is_default) values
 ('00000000-0000-4000-8000-0000052091e1','00000000-0000-4000-8000-0000052091b1','Rue Haute', false),
 ('00000000-0000-4000-8000-0000052091e2','00000000-0000-4000-8000-0000052091b1','Quai Bas', false);
insert into public.levels (id, workspace_id, name, site_id) values
 ('00000000-0000-4000-8000-000005209110','00000000-0000-4000-8000-0000052091b1','Ground','00000000-0000-4000-8000-0000052091e1');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
 ('00000000-0000-4000-8000-000005209120','00000000-0000-4000-8000-0000052091b1','00000000-0000-4000-8000-000005209110',
  'Open space', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h)
select ('00000000-0000-4000-8000-00000520913' || n)::uuid, '00000000-0000-4000-8000-0000052091b1',
       '00000000-0000-4000-8000-000005209120', n::int, 1, 1, 1
  from unnest(array['1','2']) n;

create function pg_temp.call(p_user uuid, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
end;
$$;
create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000052091' || p)::uuid;
$$;
-- One approved bill of 5 March with one operating line of p_net naming p_place, saved as a draft and approved in place.
create function pg_temp.bill(p_ref text, p_net int, p_place jsonb, p_category text default 'Cleaning') returns uuid language plpgsql as $$
declare v uuid;
begin
  v := (pg_temp.call(pg_temp.u('a1'),
    format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.u('b1'), gen_random_uuid(),
      jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.u('f1'), 'category', p_category,
        'original_reference', p_ref, 'original_date', '2026-03-05', 'due_on', '2026-04-30', 'payer_kind', 'unpaid',
        'lines', jsonb_build_array(jsonb_build_object('description', 'Cleaning ' || p_ref, 'gross_cents', p_net,
          'net_cents', p_net, 'tax_cents', 0, 'tax_rate_percent', 0, 'recoverable_tax_cents', 0,
          'nonrecoverable_tax_cents', 0, 'recognition_kind', 'operating') || p_place))::text)) ->> 'purchase_id')::uuid;
  update public.purchase_documents set state = 'approved', decided_by_member_id = pg_temp.u('c1'), decided_at = now() where id = v;
  return v;
end;
$$;
create function pg_temp.save(p_rule uuid, p_expected int, p_body jsonb) returns jsonb language sql as $$
  select pg_temp.call(pg_temp.u('a1'),
    format('select public.save_cost_allocation_rule_v1(%L, %L, %s, %L::jsonb, %L)', pg_temp.u('b1'), p_rule,
      coalesce(p_expected, 0), p_body, gen_random_uuid()));
$$;
create function pg_temp.march() returns jsonb language sql as $$
  select pg_temp.call(pg_temp.u('a1'),
    format('select public.kpi_cost_allocation(%L, %L, %L)', pg_temp.u('b1'), '2026-03', '2026-03'));
$$;
create function pg_temp.lines(p_kind text, p_id uuid) returns jsonb language sql as $$
  select pg_temp.call(pg_temp.u('a1'),
    format('select public.kpi_cost_allocation_lines(%L, %L, %L, %L, %L)', pg_temp.u('b1'), '2026-03', '2026-03', p_kind, p_id));
$$;
create function pg_temp.resources(p jsonb) returns text language sql as $$
  select string_agg(concat_ws(':', r ->> 'allocated_minor', r ->> 'placed_minor'), '/' order by r ->> 'resource_id')
    from jsonb_array_elements(p -> 'resources') r;
$$;
create function pg_temp.sites(p jsonb) returns text language sql as $$
  select string_agg(concat_ws(':', s ->> 'name', s ->> 'placed_minor', s ->> 'resources_minor'), '/' order by s ->> 'name')
    from jsonb_array_elements(p -> 'sites') s;
$$;

select pg_temp.save(null, 0, jsonb_build_object('category', 'Cleaning', 'effective_from', '2026-01-01',
  'basis', 'Equal desks', 'weights', jsonb_build_array(
    jsonb_build_object('resource_kind', 'desk', 'resource_id', pg_temp.u('31'), 'weight', 1),
    jsonb_build_object('resource_kind', 'desk', 'resource_id', pg_temp.u('32'), 'weight', 1))));
select set_config('t.desk', pg_temp.bill('P-1', 20000,
  jsonb_build_object('resource_kind', 'desk', 'resource_id', pg_temp.u('32')))::text, true);
select pg_temp.bill('P-2', 30000, jsonb_build_object('cost_site_id', pg_temp.u('e2')), 'Rent');
select pg_temp.bill('P-3', 100, '{}'::jsonb);
select pg_temp.bill('P-4', 1000, jsonb_build_object('cost_site_id', pg_temp.u('e1')));

select set_config('t.m', pg_temp.march()::text, true);
select is(pg_temp.resources(current_setting('t.m')::jsonb), '550:0/20550:20000',
  'the line naming the second desk is counted whole on it before the category rule; the others under the rule are spread 1:1');
select is(concat_ws('/', current_setting('t.m')::jsonb ->> 'direct_minor', current_setting('t.m')::jsonb ->> 'placed_minor',
                    current_setting('t.m')::jsonb ->> 'shared_minor', current_setting('t.m')::jsonb ->> 'unallocated_minor'),
  '50000/50000/1100/0', 'the placed lines are direct, the spread lines shared, nothing unallocated');
select is(pg_temp.sites(current_setting('t.m')::jsonb), 'Quai Bas:30000:0/Rue Haute:0:21100',
  'per site: the rent naming only Quai Bas, under no rule, is placed there; Rue Haute''s desks received 211.00');
select ok(not exists (select 1 from jsonb_array_elements(current_setting('t.m')::jsonb -> 'resources') r
                       where r ->> 'resource_kind' = 'site'), 'a site is never one of the resources: the two lists are not added');
select is((current_setting('t.m')::jsonb ->> 'operating_costs_minor')::bigint,
          (current_setting('t.m')::jsonb ->> 'direct_minor')::bigint + (current_setting('t.m')::jsonb ->> 'shared_minor')::bigint,
  'direct + shared = the operating costs');

-- The lines behind a site's and a desk's amount.
select is((select string_agg(concat_ws(':', l ->> 'outcome', l ->> 'share_minor', l ->> 'reference'), ',')
             from jsonb_array_elements(pg_temp.lines('site', pg_temp.u('e2')) -> 'lines') l),
  'site:30000:P-2', 'Quai Bas: the one line placed on it');
select is((select string_agg(concat_ws(':', l ->> 'outcome', l ->> 'share_minor', l ->> 'reference'), ',' order by l ->> 'reference', l ->> 'resource_id')
             from jsonb_array_elements(pg_temp.lines('site', pg_temp.u('e1')) -> 'lines') l),
  'placed:20000:P-1,rule:50:P-3,rule:50:P-3,rule:500:P-4,rule:500:P-4', 'Rue Haute: what its desks received, line by line');
select is((select concat_ws(':', l ->> 'outcome', l ->> 'share_minor', coalesce(l ->> 'rule_id', 'no rule'))
             from jsonb_array_elements(pg_temp.lines('desk', pg_temp.u('32')) -> 'lines') l
            where l ->> 'reference' = 'P-1'),
  'placed:20000:no rule', 'the second desk: the placed line, with no rule');

-- A line rule on the placed line: a conflict, unallocated.
select set_config('t.lr', pg_temp.save(null, 0, jsonb_build_object(
  'purchase_line_id', (select id from public.purchase_lines where purchase_id = current_setting('t.desk')::uuid),
  'effective_from', '2026-01-01', 'basis', 'First desk after all', 'weights', jsonb_build_array(
    jsonb_build_object('resource_kind', 'desk', 'resource_id', pg_temp.u('31'), 'weight', 1)))) ->> 'rule_id', true);
select is(concat_ws('/', pg_temp.march() ->> 'conflicting_lines', pg_temp.march() ->> 'unallocated_minor'), '1/20000',
  'a placed line that a line rule also names is a conflict and stays unallocated');
select ok(pg_temp.march() -> 'reasons' ? 'rule_conflict', 'and the answer says why');
select is(pg_temp.resources(pg_temp.march()), '550:0/550:0', 'neither desk receives it');

-- Recovery: the line rule retired, the line is placed on its desk again.
select pg_temp.save(current_setting('t.lr')::uuid, 1, jsonb_build_object(
  'purchase_line_id', (select id from public.purchase_lines where purchase_id = current_setting('t.desk')::uuid),
  'effective_from', '2026-01-01', 'basis', 'Stopped', 'retired', true, 'weights', '[]'::jsonb));
select is(pg_temp.resources(pg_temp.march()), '550:0/20550:20000', 'recovery: the retired line rule gives the line back to its desk');
select is(pg_temp.march() ->> 'conflicting_lines', '0', 'and no conflict is left');

select * from finish();
rollback;
