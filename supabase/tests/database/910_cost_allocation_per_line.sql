-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5208 / 1216: the cost allocation spreads each cost line once, so a month and the range holding it give the same
-- cents. A rule of 1:1:1 over three desks and a bill of 1.00 in January and one in February: January answers
-- 34/33/33, February 34/33/33, January to February 68/66/66 (before 1216 the range summed the two bills and spread
-- 2.00 once: 67/67/66). Then 0.01 over three, a credit note of -1.00, and a rule revised between two bills. The
-- lines behind one desk's amount name their document, rule and revision; a reader without the finance right and
-- months out of order are refused, a kind that is no resource names no line; two line rules on one line leave it unallocated
-- until one is retired.
begin;
select plan(23);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000052089'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@alloc5208.test','',now(),now(),now()
  from unnest(array['a1','a2']) suffix;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags) values
 ('00000000-0000-4000-8000-0000052089b1','Alloc per line','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000052089a1','dev',
  '{"moneyTab":true,"invoicing":true,"purchases":true,"purchaseAnalytics":true,"supplyExpenses":true,"inputVat":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000052089c1','00000000-0000-4000-8000-0000052089b1','00000000-0000-4000-8000-0000052089a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000052089c2','00000000-0000-4000-8000-0000052089b1','00000000-0000-4000-8000-0000052089a2',false,false,'active');
insert into public.expense_categories (workspace_id, code, label)
select w.id, c, initcap(c) from public.workspaces w cross join unnest(array['cleaning']) c
 where w.id in ('00000000-0000-4000-8000-0000052089b1')
   and not exists (select 1 from public.expense_categories e where e.workspace_id = w.id and e.code = c);
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
 ('00000000-0000-4000-8000-0000052089f1','00000000-0000-4000-8000-0000052089b1','1','Nettoyage SA','active');
insert into public.levels (id, workspace_id, name) values
 ('00000000-0000-4000-8000-000005208910','00000000-0000-4000-8000-0000052089b1','Ground');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
 ('00000000-0000-4000-8000-000005208920','00000000-0000-4000-8000-0000052089b1','00000000-0000-4000-8000-000005208910',
  'Open space', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h)
select ('00000000-0000-4000-8000-00000520893' || n)::uuid, '00000000-0000-4000-8000-0000052089b1',
       '00000000-0000-4000-8000-000005208920', n::int, 1, 1, 1
  from unnest(array['1','2','3']) n;

create function pg_temp.call(p_user uuid, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
end;
$$;
create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000052089' || p)::uuid;
$$;
-- One approved document of p_kind dated p_date with one operating line of p_net, untaxed: saved as a draft by the
-- owner, then approved in place (the figure reads approved documents; the approval workflow is not under test).
create function pg_temp.doc(p_kind text, p_ref text, p_date date, p_net int) returns uuid language plpgsql as $$
declare v uuid;
begin
  v := (pg_temp.call(pg_temp.u('a1'),
    format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.u('b1'), gen_random_uuid(),
      jsonb_build_object('kind', p_kind, 'supplier_id', pg_temp.u('f1'), 'category', 'Cleaning',
        'original_reference', p_ref, 'original_date', p_date, 'due_on', p_date + 30, 'payer_kind', 'unpaid',
        'lines', jsonb_build_array(jsonb_build_object('description', 'Cleaning ' || p_ref, 'gross_cents', p_net,
          'net_cents', p_net, 'tax_cents', 0, 'tax_rate_percent', 0, 'recoverable_tax_cents', 0,
          'nonrecoverable_tax_cents', 0, 'recognition_kind', 'operating')))::text)) ->> 'purchase_id')::uuid;
  update public.purchase_documents set state = 'approved', decided_by_member_id = pg_temp.u('c1'), decided_at = now() where id = v;
  return v;
end;
$$;
create function pg_temp.save(p_rule uuid, p_expected int, p_body jsonb) returns jsonb language sql as $$
  select pg_temp.call(pg_temp.u('a1'),
    format('select public.save_cost_allocation_rule_v1(%L, %L, %s, %L::jsonb, %L)', pg_temp.u('b1'), p_rule,
      coalesce(p_expected, 0), p_body, gen_random_uuid()));
$$;
create function pg_temp.desks(p_w1 int, p_w2 int, p_w3 int) returns jsonb language sql as $$
  select jsonb_build_array(
    jsonb_build_object('resource_kind', 'desk', 'resource_id', pg_temp.u('31'), 'weight', p_w1),
    jsonb_build_object('resource_kind', 'desk', 'resource_id', pg_temp.u('32'), 'weight', p_w2),
    jsonb_build_object('resource_kind', 'desk', 'resource_id', pg_temp.u('33'), 'weight', p_w3));
$$;
create function pg_temp.kpi(p_from text, p_to text, p_user text default 'a1') returns jsonb language sql as $$
  select pg_temp.call(pg_temp.u(p_user),
    format('select public.kpi_cost_allocation(%L, %L, %L)', pg_temp.u('b1'), p_from, p_to));
$$;
create function pg_temp.lines(p_from text, p_to text, p_kind text, p_id uuid, p_user text default 'a1')
returns jsonb language sql as $$
  select pg_temp.call(pg_temp.u(p_user),
    format('select public.kpi_cost_allocation_lines(%L, %L, %L, %L, %L)', pg_temp.u('b1'), p_from, p_to, p_kind, p_id));
$$;
create function pg_temp.shares(p jsonb) returns text language sql as $$
  select string_agg(r ->> 'allocated_minor', '/' order by r ->> 'resource_id')
    from jsonb_array_elements(p -> 'resources') r;
$$;

-- The shared cleaning, 1:1:1 over the three desks from January; a bill of 1.00 in January and one in February.
select set_config('t.rule', pg_temp.save(null, 0, jsonb_build_object(
  'category', 'Cleaning', 'effective_from', '2026-01-01', 'basis', 'Equal desks',
  'weights', pg_temp.desks(1, 1, 1))) ->> 'rule_id', true);
select set_config('t.jan', pg_temp.doc('bill', 'J-1', date '2026-01-15', 100)::text, true);
select set_config('t.feb', pg_temp.doc('bill', 'F-1', date '2026-02-15', 100)::text, true);

select is(pg_temp.shares(pg_temp.kpi('2026-01', '2026-01')), '34/33/33', 'January: 1.00 over 1:1:1 is 0.34 / 0.33 / 0.33');
select is(pg_temp.shares(pg_temp.kpi('2026-02', '2026-02')), '34/33/33', 'February: the same');
select is(pg_temp.shares(pg_temp.kpi('2026-01', '2026-02')), '68/66/66',
  'reproduction: January to February is the sum of its months, 0.68 / 0.66 / 0.66, never 0.67 / 0.67 / 0.66');
select is(pg_temp.kpi('2026-01', '2026-02') ->> 'shared_minor', '200', 'all of the two bills is shared');
select is((pg_temp.kpi('2026-01', '2026-02') ->> 'version')::int, 2, 'the answer is version 2');
select is((public.kpi_registry() #>> '{finance.cost_allocation,version}')::int, 2, 'and the registry says so');

-- 0.01 over three: one cent, to the desk that sorts first.
select pg_temp.doc('bill', 'M-1', date '2026-03-10', 1);
select is(pg_temp.shares(pg_temp.kpi('2026-03', '2026-03')), '1', '0.01 over 1:1:1 goes whole to the first desk');
select is(pg_temp.kpi('2026-03', '2026-03') ->> 'unallocated_minor', '0', 'and nothing is left unallocated');

-- A credit note of -1.00, spread by its own rule and date, with its sign.
select pg_temp.doc('credit_note', 'A-1', date '2026-04-10', 100);
select is(pg_temp.shares(pg_temp.kpi('2026-04', '2026-04')), '-34/-33/-33', 'a credit note of -1.00 is -0.34 / -0.33 / -0.33');
select is(pg_temp.shares(pg_temp.kpi('2026-01', '2026-04')), '35/33/33',
  'January to April: 0.68 + 0.01 - 0.34 on the first desk, the sum of the four months');

-- A rule revised between two bills: May on revision 1, June on revision 2 (2:1:1).
select pg_temp.doc('bill', 'Y-1', date '2026-05-10', 100);
select pg_temp.doc('bill', 'U-1', date '2026-06-10', 100);
select pg_temp.save(current_setting('t.rule')::uuid, 1, jsonb_build_object(
  'category', 'Cleaning', 'effective_from', '2026-06-01', 'basis', 'The first desk is twice as large',
  'weights', pg_temp.desks(2, 1, 1)));
select is(pg_temp.shares(pg_temp.kpi('2026-06', '2026-06')), '50/25/25', 'June: 1.00 over 2:1:1 on revision 2');
select is(pg_temp.shares(pg_temp.kpi('2026-05', '2026-06')), '84/58/58', 'May to June: May''s 34/33/33 plus June''s 50/25/25');
select is((select string_agg(r ->> 'revision', ',' order by (r ->> 'revision')::int)
             from jsonb_array_elements(pg_temp.kpi('2026-05', '2026-06') -> 'rules') r), '1,2',
  'and the range states both revisions');
select is((select sum((pg_temp.kpi('2026-01', '2026-06') ->> k)::bigint) from unnest(array['direct_minor', 'shared_minor', 'unallocated_minor']) k),
          (pg_temp.kpi('2026-01', '2026-06') ->> 'operating_costs_minor')::numeric,
  'direct + shared + unallocated = the operating costs');

-- The lines behind an amount.
select set_config('t.l', pg_temp.lines('2026-01', '2026-01', 'desk', pg_temp.u('31'))::text, true);
select is(current_setting('t.l')::jsonb ->> 'line_count', '1', 'the first desk''s January amount is one line');
select is((select concat_ws('/', l ->> 'share_minor', (l ->> 'purchase_id' = current_setting('t.jan'))::text, (l ->> 'rule_id' = current_setting('t.rule'))::text,
                            l ->> 'revision', l ->> 'reference', l ->> 'outcome')
             from jsonb_array_elements(current_setting('t.l')::jsonb -> 'lines') l),
  '34/true/true/1/J-1/rule', 'with 0.34, its document, its rule and revision');
select is((select sum((l ->> 'share_minor')::bigint)
             from jsonb_array_elements(pg_temp.lines('2026-01', '2026-06', 'desk', pg_temp.u('31')) -> 'lines') l)::text,
          (select r ->> 'allocated_minor' from jsonb_array_elements(pg_temp.kpi('2026-01', '2026-06') -> 'resources') r
            where r ->> 'resource_id' = pg_temp.u('31')::text),
  'the lines add up to the desk''s amount over any range');

-- Refused.
select throws_ok($q$select pg_temp.kpi('2026-01', '2026-01', 'a2')$q$, '42501', null,
  'a member without the finance right does not read the figure');
select throws_ok($q$select pg_temp.lines('2026-01', '2026-01', 'desk', pg_temp.u('31'), 'a2')$q$, '42501', null,
  'nor the lines behind it');
select is(pg_temp.lines('2026-01', '2026-01', 'room', pg_temp.u('31')) ->> 'line_count', '0',
  'a kind that is no level, office, desk, seat or site names no line');
select throws_ok($q$select pg_temp.lines('2026-02', '2026-01', 'desk', pg_temp.u('31'))$q$, '22023', null,
  'months out of order are refused');

-- Two line rules on one line: a conflict, unallocated; retiring one allocates the line again.
select set_config('t.line', (select id from public.purchase_lines where purchase_id = current_setting('t.jan')::uuid)::text, true);
select set_config('t.r1', pg_temp.save(null, 0, jsonb_build_object('purchase_line_id', current_setting('t.line'),
  'effective_from', '2026-01-01', 'basis', 'First desk only', 'weights', pg_temp.desks(1, 0, 0))) ->> 'rule_id', true);
select pg_temp.save(null, 0, jsonb_build_object('purchase_line_id', current_setting('t.line'),
  'effective_from', '2026-01-01', 'basis', 'Second desk only', 'weights', pg_temp.desks(0, 1, 0)));
select is(concat_ws('/', pg_temp.kpi('2026-01', '2026-01') ->> 'conflicting_lines', pg_temp.kpi('2026-01', '2026-01') ->> 'unallocated_minor'),
  '1/100', 'two line rules on one line: a conflict, the line unallocated');
select pg_temp.save(current_setting('t.r1')::uuid, 1, jsonb_build_object('purchase_line_id', current_setting('t.line'),
  'effective_from', '2026-01-01', 'basis', 'Stopped', 'retired', true, 'weights', '[]'::jsonb));
select is(pg_temp.shares(pg_temp.kpi('2026-01', '2026-01')), '100',
  'recovery: with one rule retired, the other places the whole line on the second desk');

select * from finish();
rollback;
