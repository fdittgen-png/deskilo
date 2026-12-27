-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The hours and the margin over all projects of a business. P3 is 25 hours of which 23 are billed for, and materials: its
-- figures are those its own overview shows, its invoice counts in the month it was issued by the calendar of the business,
-- and what was credited later lowers the later month. A cost typed only with VAT is in no sum, is counted, and takes the
-- margin away. Who may not read the costs is refused the margin, and the hours tell them nothing of a cost: the answer is the
-- same whatever the work cost. With the function off, for an assistant and for another business there is no answer. Rolled back.
begin;
select plan(41);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001443' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- a step of the fixture, which has to succeed
create function pg_temp.must(op text, data jsonb) returns jsonb language sql as $f$
  select public.project_work_v1(pg_temp.u(101), op, data)
$f$;
-- an entry of the project p: an hour at 80.00 unless the case says otherwise
create function pg_temp.work(n int, p int, more jsonb default '{}') returns void language sql as $f$
  select pg_temp.must('add', jsonb_build_object('id', pg_temp.u(n), 'project', pg_temp.u(p), 'kind', 'Time', 'label', 'Work ' || n,
    'day', '2026-02-10', 'minutes', 60, 'sell', 80) || more)
$f$;
-- a figure as the person asking gets it, without the moment it was worked out; a refusal is its code
create function pg_temp.fig(p_fn text, p_from text default '2026-01', p_to text default '2026-06', w int default 101)
returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  execute format('select public.%I($1, $2, $3)', p_fn) into v using pg_temp.u(w), p_from, p_to;
  return v - 'computed_at';
exception when others then return jsonb_build_object('refused', sqlstate);
end
$f$;
create function pg_temp.hours(p_from text default '2026-01', p_to text default '2026-06', w int default 101) returns jsonb language sql as $f$
  select pg_temp.fig('kpi_project_hours', p_from, p_to, w)
$f$;
create function pg_temp.margin(p_from text default '2026-01', p_to text default '2026-06', w int default 101) returns jsonb language sql as $f$
  select pg_temp.fig('kpi_project_margin', p_from, p_to, w)
$f$;
-- [sales, cost, margin] of the whole answer, or of one project of it
create function pg_temp.three(j jsonb) returns text language sql immutable as $f$
  select concat_ws(' ', j ->> 'sales_minor', j ->> 'cost_minor', coalesce(j ->> 'margin_minor', 'none'))
$f$;
create function pg_temp.of_project(j jsonb, p int) returns jsonb language sql stable as $f$
  select x from jsonb_array_elements(j -> 'projects') x where x ->> 'project_id' = pg_temp.u(p)::text
$f$;
-- the batch the app reads the figures with: the code of the one figure, or the code the whole batch was refused with
create function pg_temp.batch(p_metric text, p_fn text) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := public.bi_query_batch_v1(pg_temp.u(101), jsonb_build_array(jsonb_build_object('request_key', 'k', 'metric_id', p_metric,
    'function', p_fn, 'metric_version', 1, 'from_month', '2026-01', 'to_month', '2026-06'))) #> '{results,0}';
  return case when (v ->> 'ok')::boolean then concat_ws(' ', 'ok', v ->> 'unit', v ->> 'date_basis') else v ->> 'code' end;
exception when others then return 'refused ' || sqlstate;
end
$f$;
create temporary table made (what text primary key, id uuid, facts jsonb);
create function pg_temp.k(w text) returns uuid language sql stable as $f$ select id from made where what = w $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'metrics1443-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Metrics 1443', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"workspaceOverview": true, "invoicing": true, "standaloneInvoicing": true, "purchases": true, "purchaseOrders": true, "invoiceCreditNotes": true, "salesOrders": true}',
   '{"co_owner": ["issueInvoices", "viewAnalytics", "viewFinances"], "admin": ["viewAnalytics", "viewFinances", "managePurchases"]}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'),
  (pg_temp.u(102), 'Elsewhere 1443', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"standaloneInvoicing": true}', '{}', 'not_subject', '', '', '', '', '', '');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(6), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(102), pg_temp.u(5), true, true, 'none', 'active', '2026-01-01');
insert into public.profiles (id, display_name, street, postal_code, city, country_code) values (pg_temp.u(6), 'Ada Payer', '1 rue Haute', '34120', 'Pézenas', 'FR')
  on conflict (id) do update set display_name = excluded.display_name, street = excluded.street, postal_code = excluded.postal_code,
    city = excluded.city, country_code = excluded.country_code;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, true, '2000-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(601), pg_temp.u(101), '1', 'Studio Nord');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- ── nothing recorded yet ──
do $$ begin perform pg_temp.act_as(1, '{"aal": "aal2"}'); end $$;
select is(jsonb_build_array(j -> 'minutes', j -> 'billable_minutes', j -> 'projects', j -> 'people'), '[0, 0, [], []]',
  'a business without projects has no hours, and no line') from pg_temp.hours() j;
select is(pg_temp.three(j) || ' ' || (j ->> 'projects'), '0 0 0 []', 'nor sales, cost or margin') from pg_temp.margin() j;

-- ── P3: 25 hours, 23 of them billed for, materials, and an hour planned for much later ──
do $$ begin
  perform pg_temp.must('create', jsonb_build_object('id', pg_temp.u(n), 'title', 'P' || n - 400, 'customer', pg_temp.u(205), 'starts', '2026-01-01'))
    from generate_series(403, 405) n;
  perform pg_temp.work(501, 403, '{"day": "2026-02-02", "minutes": 600, "sell": 90}');
  perform pg_temp.work(502, 403, jsonb_build_object('day', '2026-02-03', 'minutes', 730, 'sell', 95, 'supplier', pg_temp.u(601), 'cost_net', 40));
  perform pg_temp.work(503, 403, jsonb_build_object('day', '2026-02-04', 'minutes', 50, 'sell', 85.55, 'worker', pg_temp.u(204)));
  perform pg_temp.work(504, 403, '{"day": "2026-02-05", "minutes": 120, "sell": 95}');
  perform pg_temp.work(505, 403, '{"day": "2026-02-05", "kind": "Sale", "sell": 540}');
  perform pg_temp.work(506, 403, jsonb_build_object('day', '2026-03-02', 'kind', 'Purchase', 'sell', null, 'supplier', pg_temp.u(601), 'cost_net', 310));
  perform pg_temp.work(509, 403, '{"day": "2099-01-01", "sell": 95}');
  perform pg_temp.must('set_billable', jsonb_build_object('id', pg_temp.u(504), 'project', pg_temp.u(403), 'billable', false));
end $$;
select is(jsonb_build_array(j -> 'minutes', j -> 'billable_minutes'), '[1500, 1380]', '25 hours posted, 23 of them billed for') from pg_temp.hours() j;
select is(pg_temp.hours() -> 'minutes', pg_temp.must('overview', jsonb_build_object('project', pg_temp.u(403))) -> 'minutes_posted',
  'as many as the page of the project says');
select is(j -> 'projects', jsonb_build_array(jsonb_build_object('project_id', pg_temp.u(403), 'title', 'P3', 'minutes', 1500, 'billable_minutes', 1380)),
  'the project with its title') from pg_temp.hours() j;
select is(j -> 'people', jsonb_build_array(
    jsonb_build_object('member_id', null, 'external', true, 'minutes', 730, 'billable_minutes', 730),
    jsonb_build_object('member_id', pg_temp.u(201), 'external', false, 'minutes', 720, 'billable_minutes', 600),
    jsonb_build_object('member_id', pg_temp.u(204), 'external', false, 'minutes', 50, 'billable_minutes', 50)),
  'who worked, and the work of a supplier without a name') from pg_temp.hours() j;
select is(pg_temp.hours('2026-03', '2026-06') -> 'minutes', '0', 'the hours are those of the day of the work: none in March, a purchase is no time');
select is(pg_temp.hours('2099-01', '2099-01') -> 'minutes', '0', 'an hour of a day to come is not posted');
select is(pg_temp.three(j), '0 79667 -79667', 'before an invoice there is only the cost: 486.67 for hours, 310.00 for goods') from pg_temp.margin() j;
select is(pg_temp.margin() ->> 'cost_minor', pg_temp.must('overview', jsonb_build_object('project', pg_temp.u(403))) ->> 'cost',
  'the cost the page of the project says');

-- ── its invoice of the night to the first of April, and a credit note in June ──
do $$ declare d uuid; begin
  d := (pg_temp.must('invoice', jsonb_build_object('project', pg_temp.u(403), 'request_id', gen_random_uuid(),
    'entries', jsonb_build_array(pg_temp.u(501), pg_temp.u(502), pg_temp.u(503), pg_temp.u(505)))) ->> 'draft_id')::uuid;
  update public.standalone_invoice_drafts set due_on = public.workspace_today(workspace_id) + 30 where id = d;
  insert into made (what, id) select 'invoice', (public.issue_standalone_invoice_v1(pg_temp.u(101), d, x.revision, gen_random_uuid()) ->> 'invoice_id')::uuid
    from public.standalone_invoice_drafts x where x.id = d;
  insert into made (what, id) select 'credit', (public.issue_invoice_credit_note_v1(pg_temp.u(101), i.id, gen_random_uuid(),
      jsonb_build_array(jsonb_build_object('line_id', i.lines -> 0 #>> '{commercial,line_id}', 'quantity', '2'))) ->> 'invoice_id')::uuid
    from public.invoices i where i.id = pg_temp.k('invoice');
end $$;
-- an issued invoice never changes its day: only a fixture can say that it was issued in another month
set local session_replication_role = replica;
update public.invoices set issued_at = '2026-03-31T23:30:00Z' where id = pg_temp.k('invoice');
update public.invoices set issued_at = '2026-06-10T10:00:00Z' where id = pg_temp.k('credit');
set local session_replication_role = origin;
select is(pg_temp.three(pg_temp.margin('2026-03', '2026-03')), '0 31000 -31000', 'March: the goods, and no sale, for by the calendar here it was April');
select is(pg_temp.three(pg_temp.margin('2026-04', '2026-04')), '266712 0 266712', 'April: the net sales of the invoice, no VAT in them');
select is(pg_temp.three(pg_temp.margin('2026-06', '2026-06')), '-18000 0 -18000', 'June: the two hours credited lower June, and April stays');
select is(pg_temp.three(j) || ' | ' || pg_temp.three(pg_temp.of_project(j, 403)), '248712 79667 169045 | 248712 79667 169045',
  'the half year is the sum of its months, in all and for the project') from pg_temp.margin() j;
select is(jsonb_build_array(j -> 'quality', j -> 'reasons', j -> 'currency'), '[[], [], "EUR"]', 'months that are over are whole') from pg_temp.margin() j;

-- ── a cost typed only with VAT ──
insert into made (what, facts) values ('hours before', pg_temp.hours());
do $$ begin perform pg_temp.work(511, 404, jsonb_build_object('supplier', pg_temp.u(601), 'cost', 60)); end $$;
select is(pg_temp.three(j) || ' ' || (j ->> 'costs_with_vat'), '248712 79667 none 1', 'it is in no sum, is counted, and there is no margin that would be too high') from pg_temp.margin() j;
select is(j -> 'reasons', '["costs_with_vat"]', 'and the answer says why') from pg_temp.margin() j;
select is(pg_temp.three(pg_temp.of_project(j, 403)) || ' | ' || pg_temp.three(pg_temp.of_project(j, 404)), '248712 79667 169045 | 0 0 none',
  'a project whose costs are all known keeps its margin') from pg_temp.margin() j;

-- ── a bill of a purchase order of the project, by its date ──
do $$ declare o uuid; d uuid; begin
  o := (public.save_purchase_order_v1(pg_temp.u(101), gen_random_uuid(), 0, jsonb_build_object('supplier_id', pg_temp.u(601), 'project_id', pg_temp.u(405),
    'lines', '[{"description": "Oak boards", "quantity": 2.5, "unit_price_cents": 1000}]'::jsonb)) ->> 'id')::uuid;
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind, purchase_order_id)
  values (pg_temp.u(101), 'bill', 'EUR', pg_temp.u(601), 'B-1', '2026-05-02', pg_temp.u(201), 'unpaid', o) returning id into d;
  perform public.purchase_write_lines(pg_temp.u(101), d, '[{"net_cents": 2500, "tax_cents": 500, "gross_cents": 3000, "recognition_kind": "operating"}]');
  update public.purchase_documents set state = 'pending' where id = d;
end $$;
select is(pg_temp.three(pg_temp.margin('2026-05', '2026-05')), '0 2500 -2500', 'a supplier''s bill costs in the month of its date, before VAT');
select is(pg_temp.three(pg_temp.margin('2026-04', '2026-04')), '266712 0 266712', 'and in no other');

-- ── who may read what ──
do $$ begin
  insert into made (what, facts) values ('hours', pg_temp.hours());
  perform pg_temp.act_as(2);
end $$;
select ok(public.has_permission(pg_temp.u(101), 'issueInvoices') and not public.has_permission(pg_temp.u(101), 'managePurchases'),
  'a colleague has the project book and not the costs');
select is(pg_temp.hours(), (select facts from made where what = 'hours'), 'they read the hours the owner reads');
select is(pg_temp.margin(), '{"refused": "42501"}', 'and are refused the margin, not answered with zeros');
select is(pg_temp.batch('projects.margin', 'kpi_project_margin'), 'refused 42501', 'also through the batch of the app');
select is(pg_temp.batch('projects.margin', 'kpi_project_hours'), '0A000', 'the hours answer no margin under another name');
select ok(not exists (select from jsonb_path_query(pg_temp.hours(), '$.** ? (@.type() == "object").keyvalue().key') q(name) where name #>> '{}' ~ 'cost|minor|margin|sales|supplier|currency'),
  'no key of the hours, in all or by group, speaks of money or names a supplier');
create function pg_temp.hours_at_cost(p_cost numeric) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  update public.project_entries set cost_net = p_cost where id = pg_temp.u(502);
  v := pg_temp.hours();
  return v;
end
$f$;
select is(pg_temp.hours_at_cost(9999), (select facts from made where what = 'hours'), 'whatever the work cost, the answer is the same: it tells nothing of a cost');
do $$ begin perform pg_temp.act_as(3); end $$;
select is(pg_temp.hours(), '{"refused": "42501"}', 'who sees finances and costs and has no project book is refused the hours');
select is(pg_temp.margin(), '{"refused": "42501"}', 'and the margin');
do $$ begin perform pg_temp.act_as(4); end $$;
select is(jsonb_build_array(pg_temp.hours(), pg_temp.margin()), '[{"refused": "42501"}, {"refused": "42501"}]', 'a member is refused both, also with hours of their own in them');
do $$ begin perform pg_temp.act_as(5); end $$;
select is(jsonb_build_array(pg_temp.hours(), pg_temp.margin()), '[{"refused": "42501"}, {"refused": "42501"}]', 'another business is refused both');
do $$ begin perform pg_temp.act_as(1, '{"aal": "aal2", "client_id": "assistant"}'); end $$;
select is(jsonb_build_array(pg_temp.hours(), pg_temp.margin()), '[{"refused": "42501"}, {"refused": "42501"}]', 'an assistant is refused both');

-- ── months, the batch, the function off ──
do $$ begin perform pg_temp.act_as(1, '{"aal": "aal2"}'); end $$;
-- time that waits for a decision, or was returned
insert into made (what, facts) values ('without', pg_temp.hours());
do $$ begin perform pg_temp.work(512, 403); end $$;
select isnt(pg_temp.hours(), (select facts from made where what = 'without'), 'an hour of a member counts');
update public.project_entries set review = 'awaiting' where id = pg_temp.u(512);
select is(pg_temp.hours(), (select facts from made where what = 'without'), 'while it waits for a decision it is in no figure');
update public.project_entries set review = 'returned' where id = pg_temp.u(512);
select is(pg_temp.hours(), (select facts from made where what = 'without'), 'nor once it was returned');
select is(array[pg_temp.hours('2026-05', '2026-04') ->> 'refused', pg_temp.margin('2026-13', '2026-13') ->> 'refused', pg_temp.margin('2020-01', '2026-01') ->> 'refused'],
  array['22023', '22023', 'DKB02'], 'months the wrong way round, no month, and too many of them');
select is(array[pg_temp.batch('projects.hours', 'kpi_project_hours'), pg_temp.batch('projects.margin', 'kpi_project_margin')],
  array['ok minutes work_day', 'ok currency_minor invoice_month_and_work_day'], 'the batch answers both and says by which date');
select is((select jsonb_agg(public.kpi_registry() -> k -> 'permissions') from unnest(array['projects.hours', 'projects.margin']) k),
  '[["viewAnalytics", "issueInvoices"], ["viewAnalytics", "viewFinances", "issueInvoices", "managePurchases"]]', 'the registry names the rights');
select ok((select bool_and(not has_function_privilege('anon', f, 'execute')) and not has_function_privilege('authenticated', 'public.kpi_project_scope(uuid, jsonb, text, text)', 'execute')
  from unnest(array['public.kpi_project_hours(uuid, text, text)', 'public.kpi_project_margin(uuid, text, text)']) f), 'nobody signed out asks, and nobody the helper');
update public.workspaces set feature_flags = feature_flags || '{"standaloneInvoicing": false}' where id = pg_temp.u(101);
select is(jsonb_build_array(pg_temp.hours(), pg_temp.margin()), '[{"refused": "DKN01"}, {"refused": "DKN01"}]', 'with the projects switched off neither is answered');
select is(pg_temp.batch('projects.hours', 'kpi_project_hours'), 'DKN01', 'and the other figures of a batch still are');

select * from finish();
rollback;
