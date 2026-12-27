-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The site of a floor has a first day: a move counts from its day on and what was before stays. The costs of a month, the
-- offices of a site, a booking and the leases read the site of their own day.
begin;
select plan(88);


create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0058' || lpad(n::text, 8, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'u' || i || '@site-days.test', '', now(), now(), now()
  from generate_series(1, 5) i;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(9 + n), 'Site days ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
       '{"moneyTab":true,"invoicing":true,"purchases":true,"purchaseAnalytics":true,"supplyExpenses":true,"inputVat":true,"premisesLease":true,"scheduledExpenses":true,"vatManagement":true,"customRoles":true,"multiSite":true}'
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
    jsonb_build_object('effective_from', '2025-01-01', 'basis', p_basis, 'weights', (
      select jsonb_agg(jsonb_build_object('resource_kind', split_part(w, ':', 1), 'weight', split_part(w, ':', 3)::int,
               'resource_id', case split_part(w, ':', 2) when 'main' then current_setting('t.main') else pg_temp.u(split_part(w, ':', 2)::int)::text end))
        from unnest(p_weights) w)) || p_scope, gen_random_uuid()));
$$;

-- moves a floor and answers '' or the refusal with its detail; without a day the call of an app that knows none
create function pg_temp.move(p_floor int, p_site int, p_day date default null, p_who int default 1) returns text language plpgsql as $$
declare v_detail text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated')::text, true);
  if p_day is null then perform public.set_level_site(pg_temp.u(p_floor), pg_temp.u(p_site));
  else perform public.set_level_site(pg_temp.u(p_floor), pg_temp.u(p_site), p_day); end if;
  return '';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return 'refused ' || coalesce(nullif(v_detail, ''), sqlerrm);
end $$;
-- a site by its number, the default one as main
create function pg_temp.no(p_site uuid) returns text language sql as $$
  select case when p_site is null then 'none' when p_site::text = current_setting('t.main') then 'main' else ltrim(right(p_site::text, 8), '0') end;
$$;
-- the days of a floor: 'since>site day>site'
create function pg_temp.days(p_floor int) returns text language sql as $$
  select string_agg(coalesce(starts_on::text, 'ever') || '>' || pg_temp.no(belongs_to), ' ' order by starts_on nulls first)
    from public.level_sites where floor_id = pg_temp.u(p_floor);
$$;
-- what each site bears in some months: 'site amount', placed on it and on what stands there
create function pg_temp.bears(p_from text, p_to text default null) returns text language sql as $$
  select string_agg(pg_temp.no((s ->> 'site_id')::uuid) || ' ' || (s ->> 'placed_minor')::bigint + (s ->> 'resources_minor')::bigint, ', '
                    order by pg_temp.no((s ->> 'site_id')::uuid) collate "C")
    from jsonb_array_elements(pg_temp.ask(1, format('select public.kpi_cost_allocation(%L, %L, %L)', pg_temp.u(10), p_from, coalesce(p_to, p_from)))::jsonb -> 'sites') s;
$$;
-- the costs of the business less those of all sites and what is not placed: nothing when each cent is somewhere
create function pg_temp.missing(p_from text, p_to text) returns bigint language sql as $$
  select (k ->> 'operating_costs_minor')::bigint - (k ->> 'unallocated_minor')::bigint
         - (select coalesce(sum((s ->> 'placed_minor')::bigint + (s ->> 'resources_minor')::bigint), 0) from jsonb_array_elements(k -> 'sites') s)
    from (select pg_temp.ask(1, format('select public.kpi_cost_allocation(%L, %L, %L)', pg_temp.u(10), p_from, p_to))::jsonb as k) x;
$$;
create function pg_temp.at_office(p_office int) returns jsonb language sql as $$
  select jsonb_build_object('resource_kind', 'office', 'resource_id', pg_temp.u(p_office));
$$;

select is((select count(*)::int from public.level_sites where workspace_id = pg_temp.u(10)), 3, 'a new floor has its site from the start');
select is(pg_temp.days(41) || ', ' || pg_temp.days(43), 'ever>31, ever>main', 'a floor that names no site is recorded at the default one');

-- ----- a business that never moved a floor: every answer as before
do $bills$
begin
  perform pg_temp.bill('K1', '2025-05-20', array[1000], pg_temp.at_office(51));
  perform pg_temp.bill('K1', '2025-05-21', array[70], pg_temp.at_office(54));
  perform pg_temp.bill('K1', '2025-05-22', array[33], '{}');
  perform pg_temp.bill('K1', '2025-06-10', array[100], pg_temp.at_office(51));
  perform pg_temp.bill('K1', '2025-06-15', array[10], pg_temp.at_office(51));
  perform pg_temp.bill('K1', '2025-07-20', array[5], pg_temp.at_office(51));
  -- a rule gives each month's amount to the two sites; the odd cent goes to one of them, and to one of its offices
  if pg_temp.rule('{"category": "K2"}', 'Halves', 'site:31:1', 'site:32:1') like 'refused%' then raise exception 'no rule'; end if;
  perform pg_temp.bill('K2', '2025-05-03', array[1001]);
  perform pg_temp.bill('K2', '2025-06-20', array[1001]);
  perform pg_temp.bill('K2', '2025-07-03', array[1001]);
  perform pg_temp.bill('K2', '2025-07-25', array[1001]);
end $bills$;
create function pg_temp.old_resource_site(p_workspace_id uuid, p_kind text, p_id uuid) returns uuid language sql as $$
  select coalesce(l.site_id, (public.default_site(p_workspace_id)).id) from public.place_chain(p_kind, p_id) c
    join public.levels l on l.id = c.id and l.workspace_id = p_workspace_id where c.kind = 'level';
$$;
create function pg_temp.old_offices(p_workspace_id uuid, p_site_id uuid) returns uuid[] language sql as $$
  select array_agg(o.id order by o.id) from public.levels l
    join public.offices o on o.level_id = l.id and o.workspace_id = l.workspace_id
   where l.workspace_id = p_workspace_id and coalesce(l.site_id, (public.default_site(p_workspace_id)).id) = p_site_id;
$$;
select is(pg_temp.bears('2025-05', '2025-07'),
          (select string_agg(pg_temp.no(x.site) || ' ' || x.minor, ', ' order by pg_temp.no(x.site) collate "C")
             from (select case when s.resource_kind = 'site' then s.resource_id::uuid
                               else pg_temp.old_resource_site(pg_temp.u(10), s.resource_kind, s.resource_id::uuid) end as site, sum(s.minor) as minor
                     from public.cost_allocation_line_shares(pg_temp.u(10), '2025-05-01', '2025-07-31') s
                    where s.minor <> 0 and s.outcome in ('rule', 'placed', 'site') group by 1) x),
          'the costs of the sites are those the former text gives');
select is((select count(*)::int from public.sites t cross join (values (null::date), ('1999-01-01'), ('2025-06-15'), ('2090-01-01')) d(day)
            where t.workspace_id = pg_temp.u(10)
              and (select array_agg(o) from public.site_offices_on(t.workspace_id, t.id, d.day) o)
                  is distinct from pg_temp.old_offices(t.workspace_id, t.id)), 0, 'the offices of every site are those the former text gives, whatever the day');
select is(pg_temp.bears('2025-05'), '31 1501, 32 500, main 70', 'May before any move');
select is(pg_temp.missing('2025-05', '2025-07'), 0::bigint, 'the sum over all sites and what is not placed is the sum of the business');

-- ----- a floor to another site on 15 June, and back in July
select is(pg_temp.move(41, 32, '2025-06-15'), '', 'the floor moves on 15 June');
select is(pg_temp.days(41), 'ever>31 2025-06-15>32', 'its past stays with the old site');
select is((select site_id from public.levels where id = pg_temp.u(41)), pg_temp.u(32), 'the plan shows the site of now');
select is(pg_temp.bears('2025-05'), '31 1501, 32 500, main 70', 'a floor moved in June leaves the costs of May where they were');
select is(pg_temp.missing('2025-05', '2025-05'), 0::bigint, 'and the sum over all sites is the sum of the business');
select is(pg_temp.bears('2025-06'), '31 601, 32 510', 'the day before the move is the old site, the day of the move the new one');
select is(pg_temp.move(41, 31, '2025-07-10'), '', 'and back on 10 July');
select is(pg_temp.days(41), 'ever>31 2025-06-15>32 2025-07-10>31', 'the three stretches');
select is(pg_temp.bears('2025-05'), '31 1501, 32 500, main 70', 'May asked again after July is unchanged');
select is(pg_temp.bears('2025-06'), '31 601, 32 510', 'and so is June');
select is(pg_temp.bears('2025-05', '2025-07'),
  (select string_agg(x.site || ' ' || x.minor, ', ' order by x.site collate "C")
     from (select split_part(p, ' ', 1) as site, sum(split_part(p, ' ', 2)::bigint) as minor
             from unnest(array['2025-05', '2025-06', '2025-07']) m cross join lateral unnest(string_to_array(pg_temp.bears(m), ', ')) p group by 1) x),
  'the three months in one request are the three months one by one');
select is(pg_temp.missing('2025-05', '2025-07'), 0::bigint, 'with every cent of the business');
select is((select string_agg(right(o::text, 2), ' ') from public.site_offices_on(pg_temp.u(10), pg_temp.u(31), '2025-06-14') o), '51 52 53', 'the offices of the site on the day before');
select is((select string_agg(right(o::text, 2), ' ') from public.site_offices_on(pg_temp.u(10), pg_temp.u(31), '2025-06-15') o), '52', 'and on the day of the move');
select is((select name from public.place_path(pg_temp.u(10), 'office', pg_temp.u(51), '2025-07-09') where depth = 0), 'Vide', 'the way up on a day');
select is((select name from public.place_path(pg_temp.u(10), 'office', pg_temp.u(51), null) where depth = 0), 'Quai', 'and now');
select is((select jsonb_array_length(pg_temp.ask(1, format('select public.kpi_cost_allocation_lines(%L, ''2025-05'', ''2025-07'', ''site'', %L)', pg_temp.u(10), pg_temp.u(32)))::jsonb -> 'lines')),
  7, 'the lines behind the amount of a site are those of its own days');
select is((select string_agg((public.reservation_site(jsonb_populate_record(null::public.reservations, jsonb_build_object('office_id', pg_temp.u(51), 'starts_at', t)))).name, ' ' order by t)
             from unnest(array['2025-06-14 21:59+00', '2025-06-14 22:01+00']::timestamptz[]) t), 'Quai Vide',
  'a booking names the site of its day, in the time zone of the business');

-- a line of a bill is judged by the day of the bill
select ok(pg_temp.bill('K3', '2025-06-20', array[1], pg_temp.at_office(51) || jsonb_build_object('cost_site_id', pg_temp.u(32))) is not null, 'a bill of June names the office with the site it had');
select throws_like($$select pg_temp.bill('K3', '2025-05-20', array[1], pg_temp.at_office(51) || jsonb_build_object('cost_site_id', pg_temp.u(32)))$$,
  '%lies on another site%', 'a bill of May does not');

-- ----- the day of a move
select is(pg_temp.move(41, 31, '2025-07-10'), '', 'the same move once more is accepted');
select is(pg_temp.days(41), 'ever>31 2025-06-15>32 2025-07-10>31', 'and changes nothing');
select is(pg_temp.move(41, 32, '2025-07-10'), '', 'another site on the same day');
select is(pg_temp.days(41), 'ever>31 2025-06-15>32', 'the last one counts, and two stretches at one site are one');
select is(pg_temp.move(41, 31, '2025-07-10'), '', 'the first person again');
select is(pg_temp.move(41, 32, '2025-06-01'), '', 'a move dated back');
select is(pg_temp.days(41), 'ever>31 2025-06-01>32', 'takes the place of what was recorded from its day on');
select is(pg_temp.move(41, 31), '', 'an app that sends no day');
select is(pg_temp.days(41), 'ever>31 2025-06-01>32 ' || public.workspace_today(pg_temp.u(10)) || '>31', 'means today');
select is(pg_temp.move(41, 32), '', 'and once more on the same day');
select is(pg_temp.days(41), 'ever>31 2025-06-01>32', 'leaves the last one');
select is(pg_temp.move(41, 31, public.workspace_today(pg_temp.u(10)) + 1)::text, 'refused {"field": "day", "reason": "ahead"}', 'a day ahead is refused');
insert into public.book_periods (workspace_id, period_from, period_to, reason, closed_by_member_id)
values (pg_temp.u(10), '2025-04-01', '2025-05-31', 'owner', pg_temp.u(21));
select is(pg_temp.move(41, 31, '2025-05-10'), 'refused {"field": "day", "reason": "closed", "open_from": "2025-06-01"}', 'a day in a closed period is refused with the first open day');
select is(pg_temp.move(41, 31, '2025-03-10'), 'refused {"field": "day", "reason": "closed", "open_from": "2025-06-01"}', 'and so is a day before it, whose move would change it');
select is(pg_temp.bears('2025-05'), '31 1501, 32 500, main 70', 'the closed month is as it was');
select is(pg_temp.move(41, 31, '2025-06-01'), '', 'the first open day is accepted');
select is(pg_temp.days(41), 'ever>31', 'and undoes the move');
select is(pg_temp.move(41, 39), 'refused {"reason": "site_unknown"}', 'a site of another business is refused');
select is(pg_temp.move(41, 32, '2025-06-01', 5), 'refused admins only', 'a member without the right moves nothing');

-- ----- the reader of the days
select is(pg_temp.move(41, 32, '2025-06-15'), '', 'the floor moves again');
select is((select f -> 'spans' from jsonb_array_elements(pg_temp.ask(1, format('select public.level_sites_v1(%L)', pg_temp.u(10)))::jsonb -> 'floors') f where f ->> 'level_id' = pg_temp.u(41)::text),
  jsonb_build_array(jsonb_build_object('site_id', pg_temp.u(31), 'name', 'Quai', 'from', null, 'to', '2025-06-14', 'taken_over_on', null),
                    jsonb_build_object('site_id', pg_temp.u(32), 'name', 'Vide', 'from', '2025-06-15', 'to', null, 'taken_over_on', null)),
  'the sites of a floor with their days');
select is(pg_temp.ask(1, format('select public.level_sites_v1(%L) ->> ''open_from''', pg_temp.u(10))), '2025-06-01', 'and the first open day');
select alike(pg_temp.ask(5, format('select public.level_sites_v1(%L)', pg_temp.u(10))), 'refused%', 'a member without the right reads none');
select alike(pg_temp.ask(1, format('select public.level_sites_v1(%L)', pg_temp.u(11))), 'refused%', 'nor anybody of another business');
select ok(not has_table_privilege('authenticated', 'public.level_sites', 'select, insert, update, delete')
      and not has_table_privilege('anon', 'public.level_sites', 'select, insert, update, delete'), 'the app does not touch the table');
select is((select h.created_by_user from public.level_sites h where h.floor_id = pg_temp.u(41) and h.starts_on = '2025-06-15'), pg_temp.u(1), 'the row says who recorded it');

-- ----- another default site, a deleted site, a direct write
do $$ begin
  update public.sites set is_default = false where id = current_setting('t.main')::uuid;
  update public.sites set is_default = true where id = pg_temp.u(31);
end $$;
select is(pg_temp.days(43), 'ever>main ' || public.workspace_today(pg_temp.u(10)) || '>31', 'another default site takes the floors that name none from today on');
select is(pg_temp.bears('2025-05'), '31 1501, 32 500, main 70', 'and leaves May alone');
select is(pg_temp.ask(1, format('select public.delete_site(%L)', current_setting('t.main'))), '', 'a former default site is deleted');
select is(pg_temp.bears('2025-05'), '31 1501, 32 500, main 70', 'its past days stay its own');
select is((select s ->> 'name' from jsonb_array_elements(pg_temp.ask(1, format('select public.kpi_cost_allocation(%L, ''2025-05'', ''2025-05'')', pg_temp.u(10)))::jsonb -> 'sites') s
            where s ->> 'site_id' = current_setting('t.main')), 'Main', 'with the name it had');
insert into public.sites (id, workspace_id, name, is_default) values (pg_temp.u(33), pg_temp.u(10), 'Pier', false);
update public.levels set site_id = pg_temp.u(33) where id = pg_temp.u(42);
select is(pg_temp.days(42), 'ever>31 ' || public.workspace_today(pg_temp.u(10)) || '>33', 'a direct write is recorded');
select is(pg_temp.move(42, 33, '2025-08-01'), '', 'the floor is there since August');
select is(pg_temp.ask(1, format('select public.delete_site(%L)', pg_temp.u(33))), '', 'the site is deleted');
select is(pg_temp.days(42), 'ever>31 2025-08-01>33 ' || public.workspace_today(pg_temp.u(10)) || '>31', 'from today on the floor is at the default site');
select is((select (public.reservation_site(jsonb_populate_record(null::public.reservations, jsonb_build_object('office_id', pg_temp.u(52), 'starts_at', '2025-09-01 10:00+00')))).name),
  'Pier', 'a booking of its days names it still');
select ok(pg_temp.bill('K3', '2025-09-01', array[1], pg_temp.at_office(52)) is not null, 'a bill of its days is accepted');

-- ----- a floor under two leases on any day from the move on
insert into public.premises_leases (id, workspace_id, supplier_id, responsible_member_id, premises, starts_on, status, effective_end, notice_given_on)
values (pg_temp.u(81), pg_temp.u(10), pg_temp.u(91), pg_temp.u(21), 'All of Vide', '2025-06-01', 'notice_given', '2025-09-30', '2025-06-02'),
       (pg_temp.u(82), pg_temp.u(10), pg_temp.u(91), pg_temp.u(21), 'The loft', '2025-01-01', 'active', null, null);
insert into public.lease_places (workspace_id, lease_id, kind, place_id, covered_from)
values (pg_temp.u(10), pg_temp.u(81), 'site', pg_temp.u(32), '2025-06-01'), (pg_temp.u(10), pg_temp.u(82), 'level', pg_temp.u(43), '2025-01-01');
select is(pg_temp.move(43, 32), '', 'a lease that is over by the day of the move does not refuse it');
select is(pg_temp.move(43, 31), '', 'and back');
select alike(pg_temp.move(43, 32, '2025-09-30'), 'refused%"to": "2025-09-30"%"covered"%', 'a move dated back into its last day is refused');
update public.premises_leases set status = 'ended' where id = pg_temp.u(81);
select alike(pg_temp.move(43, 32, '2025-09-30'), 'refused%"covered"%', 'also once that lease has ended');
select is(pg_temp.days(43), 'ever>' || pg_temp.no(current_setting('t.main')::uuid) || ' ' || public.workspace_today(pg_temp.u(10)) || '>31', 'a refused move leaves nothing behind');

-- ----- a business without a site gets its first one: it counts for the past as well
do $$ begin
  delete from public.sites where workspace_id = pg_temp.u(11);
  insert into public.levels (id, workspace_id, name) values (pg_temp.u(49), pg_temp.u(11), 'Only');
end $$;
select is(pg_temp.days(49), 'ever>none', 'without a site a floor belongs to none');
select is((select count(*)::int from public.place_path(pg_temp.u(11), 'level', pg_temp.u(49), '2025-06-01')), 1, 'and its way up begins with the floor');
insert into public.sites (id, workspace_id, name, is_default) values (pg_temp.u(38), pg_temp.u(11), 'First', true);
select is(pg_temp.days(49), 'ever>38', 'the first site has the floor since always');

-- ----- a floor belongs to a site of its own business, however it is written
-- 39 is the site of the other business until here, 38 its only one now
create function pg_temp.wrote(p_who int, p_sql text) returns text language plpgsql as $$
begin
  if p_who is not null then
    perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated')::text, true);
    set local role authenticated;
  end if;
  execute p_sql;
  reset role;
  return 'written';
exception when others then
  reset role;
  return 'refused ' || sqlstate;
end $$;
select is(pg_temp.wrote(1, format('insert into public.levels (workspace_id, name, site_id) values (%L, ''Far'', %L)', pg_temp.u(10), pg_temp.u(38))), 'refused 23503', 'a new floor with the site of another business is refused to its owner');
select is(pg_temp.wrote(1, format('update public.levels set site_id = %L where id = %L', pg_temp.u(38), pg_temp.u(41))), 'refused 23503', 'and so is a floor that is changed');
select is(pg_temp.wrote(null, format('insert into public.levels (workspace_id, name, site_id) values (%L, ''Far'', %L)', pg_temp.u(10), pg_temp.u(38))), 'refused 23503', 'also when the server itself writes it');
select is(pg_temp.wrote(null, format('update public.levels set site_id = %L where id = %L', pg_temp.u(38), pg_temp.u(41))), 'refused 23503', 'or changes it');
select is(pg_temp.move(41, 38), 'refused {"reason": "site_unknown"}', 'a move there is refused');
select is(pg_temp.wrote(null, format('insert into public.level_sites (workspace_id, floor_id, starts_on, belongs_to, named) values (%L, %L, ''2025-12-01'', %L, true)', pg_temp.u(10), pg_temp.u(41), pg_temp.u(38))), 'refused DKN04', 'and no day of a floor names it');
select is(pg_temp.wrote(null, format('update public.level_sites set belongs_to = %L where floor_id = %L', pg_temp.u(38), pg_temp.u(41))), 'refused DKN04', 'nor is changed to it');
select is(pg_temp.wrote(null, format('insert into public.level_sites (workspace_id, floor_id, starts_on, belongs_to, named) values (%L, %L, ''2025-12-01'', %L, true)', pg_temp.u(11), pg_temp.u(41), pg_temp.u(38))), 'refused 23503', 'nor does a day of one business name the floor of another');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(11), pg_temp.u(1), true, true, 'active' where not exists (select 1 from public.members where workspace_id = pg_temp.u(11) and user_id = pg_temp.u(1));
do $$ begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform public.import_floor_plan_v3(pg_temp.u(11), '[{"name": "Only", "sort_order": 0, "site": "Vide", "offices": []}]', '[]');
end $$;
select is((select string_agg(l.name || '>' || pg_temp.no(h.belongs_to), ' ') from public.levels l join public.level_sites h on h.floor_id = l.id where l.workspace_id = pg_temp.u(11)),
  'Only>38', 'an imported plan that says the name of a site elsewhere puts its floor to the default site of its own business');
select is((select count(*)::int
             from public.workspaces w join public.levels l on l.workspace_id = w.id
             cross join (values (null::date), ('2025-05-01'), ('2025-06-20'), ('2025-09-01'), ('2090-01-01')) d(day)
             left join lateral public.floor_site_on(w.id, l.id, d.day) f on true
             left join lateral public.place_path(w.id, 'level', l.id, d.day) p on p.depth = 0
             left join lateral public.purchase_resource_site(w.id, 'level', l.id, d.day) r on true
             left join lateral (select (public.reservation_site(jsonb_populate_record(null::public.reservations,
               jsonb_build_object('level_id', l.id, 'starts_at', coalesce(d.day, '2026-01-01'))))).*) b on true
             join public.sites other on other.workspace_id <> w.id and (other.id in (f.site_id, p.id, r.site_id, b.id) or other.name in (f.name, p.name, b.name))
            where w.id in (pg_temp.u(10), pg_temp.u(11))), 0, 'no floor answers with a site of another business on any day');
select is((select count(*)::int from public.sites other join (values (10), (11)) w(n) on other.workspace_id <> pg_temp.u(w.n)
            where other.workspace_id in (pg_temp.u(10), pg_temp.u(11))
              and (exists (select 1 from public.floor_site_spans(pg_temp.u(w.n)) s where s.site_id = other.id or s.name = other.name)
                or exists (select 1 from public.site_offices_on(pg_temp.u(w.n), other.id, '2025-06-20'))
                or position(other.id::text in pg_temp.ask(1, format('select public.level_sites_v1(%L)', pg_temp.u(w.n)))) > 0
                or position(other.id::text in pg_temp.ask(1, format('select public.kpi_cost_allocation(%L, ''2025-05'', ''2025-12'')', pg_temp.u(w.n)))) > 0)),
  0, 'nor do the days, the offices, the reader and the costs');

-- ----- the floors that were there before the days were kept
alter table public.levels drop constraint levels_site_id_fkey;
set local session_replication_role = replica;
update public.levels set site_id = pg_temp.u(38) where id = pg_temp.u(43);
set local session_replication_role = origin;
delete from public.level_sites;
-- BEGIN UPGRADE 1460_floor_site_history.sql
-- A floor belongs to a site of its own business, or names none and is at the default site. Without the triggers, so that the
-- upgrade asks no lease.
alter table public.levels disable trigger user;
update public.levels l set site_id = null
 where l.site_id is not null and not exists (select 1 from public.sites s where s.id = l.site_id and s.workspace_id = l.workspace_id);
alter table public.levels enable trigger user;
alter table public.levels drop constraint if exists levels_site_id_fkey;
alter table public.levels add constraint levels_site_id_fkey
  foreign key (workspace_id, site_id) references public.sites (workspace_id, id) on delete set null (site_id);
-- END UPGRADE
-- BEGIN UPGRADE 1460_floor_site_history.sql
insert into public.level_sites (workspace_id, floor_id, belongs_to, named, taken_over)
select l.workspace_id, l.id, coalesce(l.site_id, d.id), l.site_id is not null, true
  from public.levels l
  left join public.sites d on d.workspace_id = l.workspace_id and d.is_default;
-- END UPGRADE
select is((select count(*)::int from public.levels l where not exists (select 1 from public.level_sites h where h.floor_id = l.id and h.starts_on is null and h.taken_over)),
  0, 'every floor is taken over with its present site');
select is(pg_temp.days(41) || ', ' || pg_temp.days(42), 'ever>32, ever>31', 'one that names a site at it, one that names none at the default site');
select is((select site_id from public.levels where id = pg_temp.u(43)), null, 'a floor that names no site of its own business names none');
select is(pg_temp.days(43), 'ever>31', 'and is taken over at the default site of its own');
select is(pg_temp.ask(1, format('select public.level_sites_v1(%L) -> ''floors'' -> 0 -> ''spans'' -> 0 ->> ''taken_over_on''', pg_temp.u(10))),
  public.workspace_today(pg_temp.u(10))::text, 'and the reader says from which day on it is known');

insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment) values (pg_temp.u(12), 'Leaves', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev');
insert into public.levels (workspace_id, name) values (pg_temp.u(12), 'Its floor');
delete from public.workspaces where id = pg_temp.u(12);
select is((select count(*)::int from public.level_sites where workspace_id = pg_temp.u(12)), 0, 'the days leave with the business');

select * from finish();
rollback;
