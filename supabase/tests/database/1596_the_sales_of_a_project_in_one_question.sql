-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the prices with the VAT in them on a project come to before VAT is asked once for all days: the customer is read once, and each
-- line still has the rate of its own day. The questions are counted, not timed. Rolled back.
begin;
select plan(9);
set local track_functions = 'all';

create function pg_temp.u1596(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001596' || lpad(n::text, 4, '0'))::uuid $$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u1596(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'days1596-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u1596(101), 'Many days', 'FR', 'EUR', 'Europe/Paris', pg_temp.u1596(1),
  '{"invoicing": true, "standaloneInvoicing": true, "purchases": true, "services": true, "stockManagement": true, "vatManagement": true, "supplyClassification": true}',
  'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u1596(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u1596(201), pg_temp.u1596(101), pg_temp.u1596(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u1596(211), pg_temp.u1596(101), pg_temp.u1596(2), false, false, 'active', '2026-01-01');
insert into public.profiles (id, display_name, street, postal_code, city, country_code)
values (pg_temp.u1596(2), 'Customer', '1 rue Haute', '34120', 'Pézenas', 'FR')
  on conflict (id) do update set country_code = excluded.country_code, street = excluded.street, postal_code = excluded.postal_code, city = excluded.city;
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u1596(1), 'role', 'authenticated', 'aal', 'aal2')::text, true); end $$;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u1596(301), pg_temp.u1596(101), 'Standard', 20, 'S', true, true, '2000-01-01'),
  (pg_temp.u1596(302), pg_temp.u1596(101), 'Reduced', 10, 'S', false, true, '2000-01-01');
-- the reduced rate is 10 % until 15 March and 5.5 % from then on
update public.vat_rates set valid_to = '2026-03-16' where id = pg_temp.u1596(302);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, supersedes_id)
values (pg_temp.u1596(303), pg_temp.u1596(101), 'Reduced', 5.5, 'S', false, true, '2026-03-16', pg_temp.u1596(302));
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, vat_rate_id, stock) values
  (pg_temp.u1596(401), pg_temp.u1596(101), 'Book', 2000, true, 'piece', 'none', true, 'none', pg_temp.u1596(302), 900);
insert into public.freelance_projects (id, workspace_id, customer, title, starts, supply)
select pg_temp.u1596(n), pg_temp.u1596(101), pg_temp.u1596(211), 'P', '2026-01-05', 'general' from generate_series(501, 502) n;

create function pg_temp.added1596(data jsonb) returns boolean language sql as $f$
  select public.project_work_v1(pg_temp.u1596(101), 'add', data) = '{}'::jsonb $f$;
select is((select count(*) from generate_series(1, 28) n where pg_temp.added1596(jsonb_build_object('id', pg_temp.u1596(600 + n), 'project', pg_temp.u1596(501),
  'kind', 'Time', 'label', 'W' || n, 'day', date '2026-02-28' + n, 'minutes', 30 + n * 7, 'sell', 40 + n * 0.37, 'sell_gross', true))), 28::bigint, 'an hour on each of 28 days');
select is((select count(*) from generate_series(1, 28) n where pg_temp.added1596(jsonb_build_object('id', pg_temp.u1596(700 + n), 'project', pg_temp.u1596(501),
  'kind', 'Sale', 'label', 'B' || n, 'day', date '2026-02-28' + n, 'minutes', 1, 'quantity', n, 'sell', 7.77 + n * 0.13, 'item', pg_temp.u1596(401), 'sell_gross', true))),
  28::bigint, 'and a sale of an item on each of them');
select is((select count(*) from generate_series(1, 2) n where pg_temp.added1596(jsonb_build_object('id', pg_temp.u1596(800 + n), 'project', pg_temp.u1596(502),
  'kind', 'Time', 'label', 'O' || n, 'day', date '2026-03-10', 'minutes', 60, 'sell', 60, 'sell_gross', true))), 2::bigint, 'on another project two hours of one day');

-- how often the customer was read while [what] was asked
create function pg_temp.asked1596(p int) returns bigint language plpgsql volatile as $f$
declare before bigint; begin
  before := coalesce(pg_stat_get_xact_function_calls('public.standalone_invoice_buyer(uuid,uuid)'::regprocedure), 0);
  perform public.project_work_v1(pg_temp.u1596(101), 'entries', jsonb_build_object('project', pg_temp.u1596(p)));
  return coalesce(pg_stat_get_xact_function_calls('public.standalone_invoice_buyer(uuid,uuid)'::regprocedure), 0) - before;
end $f$;
create temp table asked on commit drop as select pg_temp.asked1596(501) many, pg_temp.asked1596(502) one;
select cmp_ok((select one from asked), '>', 0::bigint, 'the questions for the customer are counted');
select is((select many from asked), (select one from asked), 'the hours of 28 days read the customer as often as those of one day');

-- what each line comes to when its day is asked for alone
create temp table net on commit drop as select n.* from public.project_sales_net(pg_temp.u1596(101),
  array(select e from public.project_entries e where e.workspace_id = pg_temp.u1596(101))) n;
create temp table alone on commit drop as select e.id, c.percent, c.net from public.project_entries e cross join lateral public.document_charge_base(e.workspace_id, pg_temp.u1596(211),
    jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', (case when e.kind = 'Time' then round(e.minutes / 60.0, 6) else e.quantity end)::text, 'unit_price', e.sell::text,
      'basis', 'gross', 'line_id', e.id, 'sells', 'service', 'supply', case when e.item is null then 'general' else 'goods' end, 'item_id', e.item)), 'EUR', e.day) c
  where e.workspace_id = pg_temp.u1596(101);
select is((select count(*) from alone join net on net.entry = alone.id and net.net = alone.net), 58::bigint, 'each line comes to what it does on its day alone');
select is((select string_agg(distinct a.percent::numeric(4,1)::text, ' ') from alone a join public.project_entries e on e.id = a.id where e.item is not null and e.day < '2026-03-16'), '10.0',
  'until 15 March the item has its old rate');
select is((select string_agg(distinct a.percent::numeric(4,1)::text, ' ') from alone a join public.project_entries e on e.id = a.id where e.item is not null and e.day >= '2026-03-16'), '5.5',
  'from then on the new one');
select is((select string_agg(c.line_no || ' ' || c.net, ', ' order by c.line_no) from public.document_charge_base(pg_temp.u1596(101), pg_temp.u1596(211),
    jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', '1', 'unit_price', '110', 'basis', 'gross', 'line_id', pg_temp.u1596(901), 'sells', 'service', 'supply', 'goods',
        'item_id', pg_temp.u1596(401), 'on', '2026-03-20'),
      jsonb_build_object('line_no', 2, 'quantity', '1', 'unit_price', '110', 'basis', 'gross', 'line_id', pg_temp.u1596(902), 'sells', 'service', 'supply', 'goods',
        'item_id', pg_temp.u1596(401))), 'EUR', '2026-03-10') c), '1 10000, 2 10000', 'the lines of one document all have the day of the document, whatever they say');

select * from finish();
rollback;
