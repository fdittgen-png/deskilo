-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the hours and sales of projects whose price has the VAT in it come to before VAT, asked once for all days (1596). Each line is
-- compared with what document_charge_base of before says of it day by day, as it was asked until then: with a rate that changes between two days, every kind
-- of customer and place, goods, money without decimals and many odd amounts on one day. The questions are counted, not timed. Rolled back.
begin;
select plan(9);
set local track_functions = 'all';

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00001596' || lpad(n::text, 4, '0'))::uuid $$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'days1596-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 6) n;
-- in the last one the option to tax the building begins on 15 March
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, vat_regime, vat_id, legal_id, street, city, postal_code, address, tax_exemption_reason, invoice_legal)
select pg_temp.u(n), 'Days ' || n, country, currency, zone, pg_temp.u(1), '{"invoicing": true, "standaloneInvoicing": true, "services": true, "stockManagement": true, "vatManagement": true, "supplyClassification": true, "viesVerification": true}',
    regime, vat, 'L' || n, '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas', reason, legal::jsonb
  from (values (101, 'FR', 'EUR', 'Europe/Paris', 'vat_registered', 'FR40303265045', '', '{}'), (102, 'FR', 'JPY', 'Europe/Paris', 'vat_registered', 'FR40303265045', '', '{}'),
    (103, 'FR', 'EUR', 'Europe/Paris', 'not_subject', '', 'TVA non applicable, art. 293 B du CGI', '{}'),
    (104, 'GB', 'GBP', 'Europe/London', 'vat_registered', 'GB123456789', '', '{"option_to_tax": "true", "option_to_tax_date": "2026-03-15"}')) v(n, country, currency, zone, regime, vat, reason, legal);
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(n) from generate_series(101, 104) n);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(100 + n), pg_temp.u(n), pg_temp.u(1), true, true, 'active', '2026-01-01' from generate_series(101, 104) n;
-- the customers: 211 to 214 at home in each business; of 101 also a business in Germany with a number that was checked, a private person there and a business in Switzerland
insert into public.members (id, workspace_id, user_id, status, joined_at, customer_capacity)
select pg_temp.u(110 + n), pg_temp.u(n), pg_temp.u(case n when 104 then 6 else 2 end), 'active', timestamptz '2026-01-01', null from generate_series(101, 104) n
union all select pg_temp.u(220 + n), pg_temp.u(101), pg_temp.u(n), 'active', '2026-01-01', case n when 4 then 'consumer' else 'business' end from generate_series(3, 5) n;
insert into public.profiles (id, display_name, company, street, postal_code, city, country_code, vat_id)
select pg_temp.u(n), 'Customer ' || n, company, '1 rue Haute', '34120', 'Pézenas', country, vat from (values
  (2, '', 'FR', ''), (3, 'Kunde GmbH', 'DE', 'DE123456789'), (4, '', 'DE', ''), (5, 'Käufer AG', 'CH', ''), (6, '', 'GB', '')) v(n, company, country, vat)
  on conflict (id) do update set display_name = excluded.display_name, company = excluded.company, street = excluded.street, postal_code = excluded.postal_code,
    city = excluded.city, country_code = excluded.country_code, vat_id = excluded.vat_id;
select set_config('request.jwt.claims', '{}', true);
do $$ begin perform public.record_vies_check(pg_temp.u(223), 'DE123456789', 'valid', 'C1', ''); end $$;
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true); end $$;
-- of the first business the usual rate goes from 20 to 21 % on 15 March and the reduced one from 10 to 7 % on the 20th
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, true, '2000-01-01'), (pg_temp.u(303), pg_temp.u(101), 'Reduced', 10, 'S', false, true, '2000-01-01'),
  (pg_temp.u(305), pg_temp.u(102), 'Standard', 10, 'S', true, true, '2000-01-01'), (pg_temp.u(306), pg_temp.u(104), 'Standard', 20, 'S', true, true, '2000-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, supersedes_id) values
  (pg_temp.u(302), pg_temp.u(101), 'Standard', 21, 'S', false, true, '2026-03-15', pg_temp.u(301)), (pg_temp.u(304), pg_temp.u(101), 'Reduced', 7, 'S', false, true, '2026-03-20', pg_temp.u(303));
update public.vat_rates set valid_to = case id when pg_temp.u(301) then date '2026-03-15' else '2026-03-20' end where id in (pg_temp.u(301), pg_temp.u(303));
-- goods with a rate of their own and without one
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode, vat_rate_id, stock) values
  (pg_temp.u(401), pg_temp.u(101), 'Book', 2000, true, 'piece', 'none', true, 'none', pg_temp.u(303), 900), (pg_temp.u(402), pg_temp.u(101), 'Mug', 1000, true, 'piece', 'none', true, 'none', null, 900);
insert into public.freelance_projects (id, workspace_id, customer, title, starts, supply, vat_rate_id, place_country)
select pg_temp.u(n), pg_temp.u(w), pg_temp.u(c), t, '2026-01-05', s, pg_temp.u(r), place from (values
  (501, 101, 211, 'home', 'general', null, null), (502, 101, 211, 'home, reduced', 'general', 303, null), (503, 101, 211, 'a building at home', 'property', null, 'FR'),
  (504, 101, 211, 'a building abroad', 'property', null, 'DE'), (505, 101, 223, 'business abroad', 'general', null, null), (506, 101, 224, 'person abroad', 'general', null, null),
  (507, 101, 225, 'outside the union', 'general', null, null), (508, 102, 212, 'yen', 'general', null, null), (509, 103, 213, 'without VAT', 'general', null, null),
  (510, 104, 214, 'a British building', 'property', null, 'GB'), (511, 101, 223, 'building of a business abroad', 'property', null, 'FR')) v(n, w, c, t, s, r, place);
-- an hour at 50 with the VAT in it on each project on the 14th and the 16th, before and after the change
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell, sell_gross)
select pg_temp.u(p * 2 + d), x.workspace_id, x.id, 'Time', 'hour', date '2026-03-14' + 2 * d, 60, 50, true from generate_series(501, 511) p join public.freelance_projects x on x.id = pg_temp.u(p), generate_series(0, 1) d;
-- on each of 28 days and one still to come five odd times, one of them before VAT, and in the first business a sale of each kind of goods and one without
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell, sell_gross)
select gen_random_uuid(), x.workspace_id, x.id, 'Time', 'time', case d when 29 then public.workspace_today(x.workspace_id) + 30 else date '2026-02-28' + d end, 7 + d * 11 + k * 13, round(33.33 + k * 0.07 + d * 1.01, case x.workspace_id when pg_temp.u(102) then 0 else 2 end), k < 5
  from public.freelance_projects x, generate_series(1, 29) d, generate_series(1, 5) k where x.workspace_id in (select pg_temp.u(n) from generate_series(101, 104) n);
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, sell, sell_gross, quantity, unit, item)
select gen_random_uuid(), x.workspace_id, x.id, 'Sale', 'sale', date '2026-02-28' + d, 1, 7.77 + d * 0.13, true, round(1 + d / 7.0, 3), 'piece', i
  from public.freelance_projects x, generate_series(1, 28) d, unnest(array[pg_temp.u(401), pg_temp.u(402), null]) i where x.workspace_id = pg_temp.u(101);

-- the question as it was asked until 1596: document_charge_base once for each project and day
-- document_charge_base as it was before
create function pg_temp.charge_base_before(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_currency text, p_on date)
 RETURNS TABLE(line_no integer, goods boolean, stopped boolean, vat_rate_id uuid, percent numeric, net bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_regime text;
  v_buyer jsonb := public.standalone_invoice_buyer(p_workspace_id, p_member_id);
  v_day date := least(p_on, public.workspace_today(p_workspace_id));
  v_default uuid;
  v_line jsonb;
  v_item uuid;
  v_general text;
  v_property text;
begin
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(v_ws.vat_regime, 'not_subject');
  -- a category the customer or the place gives leaves no percentage; goods are asked for as a general supply, as the
  -- issuer asks for them
  select max(c.category) filter (where c.supply = 'general'), max(c.category) filter (where c.supply = 'property')
    into v_general, v_property
    from (select s.supply, public.supply_vat_category_for(p_workspace_id, v_day, coalesce(v_buyer ->> 'vat_treatment', 'auto'),
                   s.supply, v_regime, public.member_issuer_country(p_workspace_id, p_member_id),
                   coalesce(nullif(v_buyer ->> 'country', ''), v_ws.country_code),
                   coalesce(public.invoice_legal_snapshot(p_workspace_id, p_member_id, '{}'::jsonb) ->> 'buyer_capacity', 'unknown'),
                   coalesce((v_ws.invoice_legal ->> 'reverse_charge')::boolean, true)) as category
            from (values ('general'), ('property')) s (supply)) c;
  select r.id into v_default from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.is_default and r.active order by r.valid_from desc limit 1;
  for v_line in select e from jsonb_array_elements(p_lines) e where not e ? 'charge' loop
    line_no := (v_line ->> 'line_no')::integer;
    goods := v_line ->> 'supply' = 'goods';
    stopped := coalesce((v_line #>> '{policies,delivery_charges}')::boolean, true) is false;
    vat_rate_id := null;
    if v_regime <> 'not_subject' then
      -- goods without a rate of their own are issued with their item's, anything else with the business's default
      v_item := case when goods then (v_line ->> 'item_id')::uuid end;
      select r.id into vat_rate_id from public.vat_rates r
       where r.workspace_id = p_workspace_id
         and r.id = coalesce((v_line ->> 'vat_rate_id')::uuid,
                             (select s.vat_rate_id from public.services s where s.id = v_item and s.workspace_id = p_workspace_id),
                             case when v_item is not null then public.item_rate_in_force(p_workspace_id, v_item, 'vat_rate_id') end,
                             v_default);
    end if;
    percent := coalesce(public.vat_rate_percent_at(vat_rate_id, v_day), 0);
    -- the words and the unit of a line change nothing about its amount, so a draft without them still has a net
    net := coalesce((public.standalone_invoice_line_v1(
             v_line || '{"description": "-", "supply": "general", "unit": {"code": "-", "label": "-"}}'::jsonb, 1, p_currency,
             case when case when v_line ->> 'supply' = 'property' then v_property else v_general end <> '' then 0
                  else percent end, '', v_day)
             #>> '{line,commercial,amounts,net_minor}')::bigint, 0);
    return next;
  end loop;
end;
$function$;
create function pg_temp.day_by_day(w uuid, entries public.project_entries[]) returns table(entry uuid, net bigint) language sql stable set search_path to 'public' as $function$
 with line as (
  select x.id,x.project,x.day,row_number() over (order by x.id)::int line_no,
    jsonb_build_object('quantity',(case when x.kind='Time' then round(x.minutes/60.0,6) else coalesce(x.quantity,1) end)::text,'unit_price',x.sell::text,
     'basis',case when x.item is null and p.supply='property' and b.vat_regime='vat_registered'
       and public.eu_country_code(p.place_country)<>public.eu_country_code(public.member_issuer_country(w,p.customer)) and p.place_country<>'' then 'net' else 'gross' end,
     'line_id',x.id,'sells','service','supply',case when x.item is null then coalesce(p.supply,'general') else 'goods' end,'item_id',x.item,
     'vat_rate_id',coalesce(i.vat_rate_id,public.item_rate_in_force(w,i.id,'vat_rate_id'),p.vat_rate_id)) said
   from unnest(entries) x join public.workspaces b on b.id=w join public.freelance_projects p on p.workspace_id=w and p.id=x.project
    left join public.services i on i.workspace_id=w and i.id=x.item
   where x.workspace_id=w and x.sell_gross
 ), day as (
  select l.project,l.day,jsonb_agg(l.said||jsonb_build_object('line_no',l.line_no)) lines from line l group by 1,2
 )
 select l.id,c.net from day d join public.freelance_projects p on p.id=d.project join public.workspaces b on b.id=w
  cross join lateral pg_temp.charge_base_before(w,p.customer,d.lines,b.currency_code,d.day) c join line l on l.line_no=c.line_no
$function$;
create temp table before_it as select b.* from generate_series(101, 104) w cross join lateral pg_temp.day_by_day(pg_temp.u(w), array(select e from public.project_entries e)) b;
create temp table now_it as select b.* from generate_series(101, 104) w cross join lateral public.project_sales_net(pg_temp.u(w), array(select e from public.project_entries e)) b;

select is((select string_agg(p.title || ' ' || a.net || ' ' || b.net, ', ' order by p.id) from generate_series(501, 511) n join public.freelance_projects p on p.id = pg_temp.u(n)
    left join now_it a on a.entry = pg_temp.u(n * 2) left join now_it b on b.entry = pg_temp.u(n * 2 + 1)),
  'home 4167 4132, home, reduced 4545 4545, a building at home 4167 4132, a building abroad 5000 5000, business abroad 5000 5000, person abroad 4167 4132, outside the union 5000 5000, yen 45 45, without VAT 5000 5000, '
  || 'a British building 5000 4167, building of a business abroad 4167 4132', 'an hour at 50 on the day before and the day after a change comes to what the rate and the rules of its own day say');
select is((select count(*) from now_it), (select count(*) from public.project_entries where sell_gross), 'every price with the VAT in it has an answer');
select is((select count(*) from now_it) - (select count(distinct entry) from now_it), 0::bigint, 'and one only');
select is((select string_agg(x.project || ' ' || x.day || ' ' || coalesce(b.net::text, '-') || ' ' || coalesce(n.net::text, '-'), '; ' order by x.project, x.day)
    from before_it b full join now_it n using (entry) join public.project_entries x on x.id = entry where b.net is distinct from n.net), null, 'each of them comes to the same, to the cent, as asked day by day');
select is((select count(*) from public.project_sales_net(pg_temp.u(101), '{}')) + (select count(*) from public.project_sales_net(pg_temp.u(101), array(select e from public.project_entries e where e.workspace_id = pg_temp.u(103)))),
  0::bigint, 'nothing is said of no entries, nor of those of another business');

-- how often a question was asked for the entries of project 501 on the first so many days
create function pg_temp.asked(p_days int, p_projects int[], p_functions regprocedure[]) returns bigint language plpgsql volatile as $f$
declare before_all bigint; entries public.project_entries[]; begin
  entries := array(select e from public.project_entries e where e.project = any (select pg_temp.u(p) from unnest(p_projects) p) and e.day between '2026-03-01' and date '2026-02-28' + p_days);
  select coalesce(sum(pg_stat_get_xact_function_calls(f)), 0) into before_all from unnest(p_functions) f;
  perform count(*) from public.project_sales_net(pg_temp.u(101), entries);
  return (select coalesce(sum(pg_stat_get_xact_function_calls(f)), 0) from unnest(p_functions) f) - before_all;
end $f$;
create function pg_temp.reads(p_days int, p_projects int[]) returns text language sql volatile as $f$
  select pg_temp.asked(p_days, p_projects, '{"public.standalone_invoice_buyer(uuid,uuid)"}') || ' ' || pg_temp.asked(p_days, p_projects, '{"public.invoice_legal_snapshot(uuid,uuid,jsonb)"}')
$f$;
select is(pg_temp.reads(1, '{501}') || ' / ' || pg_temp.reads(28, '{501}'), '1 1 / 1 1', 'the customer and their legal facts are read once, for one day and for 28');
select is(pg_temp.reads(28, '{501,502,503,504}'), '1 1', 'and once for four projects of one customer');
select is(pg_temp.asked(28, '{501}', '{"public.supply_vat_category_for(uuid,date,text,text,text,text,text,text,boolean)"}') <= 2 * 28, true, 'the rules between two countries are asked at most once for each day and kind of supply');
-- the usual rate on 28 days and the reduced one of the books
select is(pg_temp.asked(28, '{501}', '{"public.vat_rate_percent_at(uuid,date)"}') <= 2 * 28, true, 'and the percentage once for each day and rate');
select * from finish();
rollback;
