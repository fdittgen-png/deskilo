-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions; a rule may name one more kind of place, and an app of the last release shows such a rule with its other
-- places. The figures keep their keys, and a rule that names no site spreads as before)
--
-- A cost rule may name a site.
--
--   * site_offices_on, internal: the offices of a site on a day.
--   * cost_allocation_line_shares spreads the part of a site over its offices in equal parts, line by line. A site without an
--     office keeps its part: resource_kind is site then, the outcome stays rule, with the rule that left it there. positive
--     counts the places that receive something in the end, so a site with several offices is a shared cost.
--   * save_cost_allocation_rule_v1 takes the kind site; a site of another business is refused as an unknown place.
--   * kpi_cost_allocation shows what a rule leaves on a site among the sites, under placed_minor, and never among the
--     resources. Its own placed_minor stays what the lines name themselves. An office of a floor without a site counts for the
--     default site, there and in kpi_cost_allocation_lines.
--   * lease_rent_spread_v1 answers what spreads the rent of a lease, read from the newest approved bill of its rent.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- The offices of a site on a day. A floor without a site belongs to the default site, as in lease_place_spot. The plan keeps
-- no history of the site of a floor yet: the function answers with the plan as it is now, whatever the day.
create function public.site_offices_on(p_workspace_id uuid, p_site_id uuid, p_on date)
returns setof uuid language sql stable security definer set search_path = '' as $fn$
  select o.id
    from public.levels l
    join public.offices o on o.level_id = l.id and o.workspace_id = l.workspace_id
   where l.workspace_id = p_workspace_id
     and coalesce(l.site_id, (public.default_site(p_workspace_id)).id) = p_site_id
   order by o.id;
$fn$;
revoke execute on function public.site_offices_on(uuid, uuid, date) from public, anon, authenticated;

-- restates 1216: 26 of 112 lines change
CREATE OR REPLACE FUNCTION public.cost_allocation_line_shares(p_workspace_id uuid, p_start date, p_cut date)
 RETURNS TABLE(line_id uuid, purchase_id uuid, dated date, currency text, cost bigint, line_first boolean, outcome text, rule_row uuid, rule_id uuid, revision integer, basis text, positive integer, total_weight bigint, resource_kind text, resource_id text, minor bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with lines as (
    -- 0529's cost of an operating line, by the document's date, and the place the line names.
    select l.id, l.purchase_id, d.category, d.currency, coalesce(d.original_date, d.received_on) as dated,
           l.cost_site_id, l.resource_kind as place_kind, l.resource_id as place_id,
           ((case when d.kind = 'credit_note' then -1 else 1 end)
           * (case when l.net_cents is null then l.gross_cents
                   when l.nonrecoverable_tax_cents is null then l.net_cents + l.tax_cents
                   else l.net_cents + l.nonrecoverable_tax_cents end))::bigint as cost
      from public.purchase_lines l
      join public.purchase_documents d on d.id = l.purchase_id and d.workspace_id = l.workspace_id
     where l.workspace_id = p_workspace_id and d.state = 'approved'
       and d.kind in ('bill', 'credit_note', 'member_receipt')
       and l.recognition_kind = 'operating'
       and coalesce(d.original_date, d.received_on) between p_start and p_cut
    union all
    select b.entry_id, null, b.category, b.currency, b.dated, null, null, null, b.cost
      from public.bank_line_costs(p_workspace_id, p_start, p_cut) b
  ), governing as (
    -- For each line and rule: the rule's highest revision in force that day.
    select distinct on (ln.id, r.rule_id) ln.id as line_id, r.id, r.rule_id, r.purchase_line_id, r.retired
      from lines ln
      join public.bi_cost_allocation_rules r
        on r.workspace_id = p_workspace_id
       and ln.dated >= r.effective_from and (r.effective_to is null or ln.dated <= r.effective_to)
       and (r.purchase_line_id = ln.id or (r.purchase_line_id is null and r.category = ln.category))
     order by ln.id, r.rule_id, r.revision desc
  ), live as (
    select * from governing g where not g.retired
  ), chosen as (
    -- A line rule beats a category rule; two rules of the same reach conflict.
    select ln.*,
           exists (select 1 from live g where g.line_id = ln.id and g.purchase_line_id is not null) as line_ruled,
           (select count(*) from live g where g.line_id = ln.id
             and (g.purchase_line_id is not null) = exists (
               select 1 from live g2 where g2.line_id = ln.id and g2.purchase_line_id is not null)) as claims,
           (select g.id from live g where g.line_id = ln.id
             order by (g.purchase_line_id is null), g.rule_id limit 1) as rule_row
      from lines ln
  ), decided as (
    -- A resource the line names comes before a category rule, and a line rule on it is a conflict; a site alone
    -- holds what no rule spreads.
    select c.*,
           case when c.place_kind is not null and c.line_ruled then 'conflict'
                when c.place_kind is not null then 'placed'
                when c.claims > 1 then 'conflict'
                when c.claims = 1 then 'rule'
                when c.cost_site_id is not null then 'site'
                else 'none' end as outcome
      from chosen c
  ), weights as (
    select dc.id as line_id, dc.cost,
           w ->> 'resource_kind' as kind, w ->> 'resource_id' as rid, (w ->> 'weight')::bigint as weight,
           (sum((w ->> 'weight')::bigint) over (partition by dc.id))::bigint as weight_sum
      from decided dc
      join public.bi_cost_allocation_rules r on r.id = dc.rule_row
      cross join lateral jsonb_array_elements(r.weights) w
     where dc.outcome = 'rule'
  ), parts as (
    select wt.*, abs(wt.cost) * wt.weight / wt.weight_sum as floor_part,
           abs(wt.cost) * wt.weight % wt.weight_sum as remainder
      from weights wt where wt.weight_sum > 0
  ), ranked as (
    -- Each line spread once: the units left go to the largest remainders, a tie to the resource that sorts first.
    select p.*, row_number() over (partition by p.line_id order by p.remainder desc, p.kind, p.rid) as rank,
           abs(p.cost) - (sum(p.floor_part) over (partition by p.line_id))::bigint as units_left
      from parts p
  ), weighed as (
    select rk.line_id, rk.kind, rk.rid, rk.weight, rk.cost < 0 as negative,
           (rk.floor_part + case when rk.rank <= rk.units_left then 1 else 0 end)::bigint as part
      from ranked rk
  ), site_offices as materialized (
    -- The offices of each weighed site on each day of a line, numbered by their id.
    select x.rid, x.dated, o.id as office_id, row_number() over (partition by x.rid, x.dated order by o.id) as n,
           count(*) over (partition by x.rid, x.dated) as offices
      from (select distinct wd.rid, ln.dated from weighed wd join lines ln on ln.id = wd.line_id where wd.kind = 'site') x
     cross join lateral public.site_offices_on(p_workspace_id, x.rid::uuid, x.dated) as o(id)
  ), landed as (
    -- The part of a site goes to its offices in equal parts, the units left one by one from the first office on. A site
    -- without an office keeps its part.
    select wd.line_id, wd.weight, wd.negative,
           case when so.office_id is null then wd.kind else 'office' end as kind, coalesce(so.office_id::text, wd.rid) as rid,
           case when so.office_id is null then wd.part
                else wd.part / so.offices + case when so.n <= wd.part % so.offices then 1 else 0 end end as part
      from weighed wd
      join lines ln on ln.id = wd.line_id
      left join site_offices so on wd.kind = 'site' and so.rid = wd.rid and so.dated = ln.dated
  ), shares as (
    -- An office weighed by itself and by its site is one place with the sum.
    select ld.line_id, ld.kind, ld.rid, bool_or(ld.weight > 0) as receives,
           sum(case when ld.negative then -ld.part else ld.part end)::bigint as minor
      from landed ld
     group by ld.line_id, ld.kind, ld.rid
  )
  select dc.id, dc.purchase_id, dc.dated, dc.currency, dc.cost,
         row_number() over (partition by dc.id order by s.kind, s.rid) = 1,
         dc.outcome, r.id, r.rule_id, r.revision, r.basis,
         (count(*) filter (where s.receives) over (partition by dc.id))::integer,
         (select coalesce(sum((w ->> 'weight')::bigint), 0) from jsonb_array_elements(r.weights) w)::bigint,
         coalesce(s.kind, case dc.outcome when 'placed' then dc.place_kind when 'site' then 'site' end),
         coalesce(s.rid, case dc.outcome when 'placed' then dc.place_id::text
                                         when 'site' then dc.cost_site_id::text end),
         coalesce(s.minor, case when dc.outcome in ('placed', 'site') then dc.cost else 0 end)::bigint
    from decided dc
    left join public.bi_cost_allocation_rules r on r.id = dc.rule_row and dc.outcome = 'rule'
    left join shares s on s.line_id = dc.id;
$function$;
revoke execute on function public.cost_allocation_line_shares(uuid, date, date) from public, anon, authenticated;

do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    ('public.save_cost_allocation_rule_v1(uuid, uuid, integer, jsonb, uuid)', $a$not in ('level', 'office', 'desk', 'seat')
       or coalesce(v_w ->> 'weight', '') !~ '^[0-9]{1,7}$' then
      raise exception 'a weight names a level, office, desk or seat and a whole number from 0'$a$, $b$not in ('site', 'level', 'office', 'desk', 'seat')
       or coalesce(v_w ->> 'weight', '') !~ '^[0-9]{1,7}$' then
      raise exception 'a weight names a site, level, office, desk or seat and a whole number from 0'$b$),
    ('public.save_cost_allocation_rule_v1(uuid, uuid, integer, jsonb, uuid)', $a$    if not exists (
         select 1 from public.levels x$a$, $b$    if not exists (
         select 1 from public.sites x where v_w ->> 'resource_kind' = 'site'
            and x.id::text = v_w ->> 'resource_id' and x.workspace_id = p_workspace_id
         union all
         select 1 from public.levels x$b$),
    -- what a rule leaves on a site is no resource
    ('public.kpi_cost_allocation(uuid, text, text)', $a$from ls where ls.minor <> 0 and ls.outcome in ('rule', 'placed')
$a$, $b$from ls where ls.minor <> 0 and ls.outcome in ('rule', 'placed') and ls.resource_kind <> 'site'
$b$),
    ('public.kpi_cost_allocation(uuid, text, text)', $a$from (select case when ls.outcome = 'site' then ls.resource_id::uuid
                                      else (select rs.site_id from public.purchase_resource_site(
                                              p_workspace_id, ls.resource_kind, ls.resource_id::uuid) rs) end as site_id,
                                 ls.outcome = 'site' as on_site, ls.minor$a$, $b$from (select case when ls.resource_kind = 'site' then ls.resource_id::uuid
                                      else (select coalesce(rs.site_id, (public.default_site(p_workspace_id)).id)
                                              from public.purchase_resource_site(
                                              p_workspace_id, ls.resource_kind, ls.resource_id::uuid) rs) end as site_id,
                                 ls.resource_kind = 'site' as on_site, ls.minor$b$),
    ('public.kpi_cost_allocation_lines(uuid, text, text, text, uuid)', $a$and ls.outcome <> 'site'
                and (select rs.site_id from$a$, $b$and ls.resource_kind <> 'site'
                and (select coalesce(rs.site_id, (public.default_site(p_workspace_id)).id) from$b$)) x(fn, old_text, new_text)
  loop
    v := pg_temp.anchor_replace(pg_get_functiondef(k.fn::regprocedure), k.old_text, k.new_text);
    if v is null then raise exception '% is not as expected: %', k.fn, left(k.old_text, 60) using errcode = 'P0001'; end if;
    execute v;
  end loop;
end
$patch$;

-- What spreads the rent of a lease: how the operating lines of the newest approved bill linked to a period of its rent are
-- spread on the day of that bill, by the same function as the figures. state is one of
--   no_bill   the rent has no approved bill yet: nothing else is told, for the category of the next bill is not known
--   rule      one rule spreads it: rule_id, revision and basis name it
--   placed    it stands on the places the bill names        site      it stands on the site the bill names
--   conflict  two rules claim it                            none      nothing spreads it
--   mixed     the lines of the bill are spread in different ways
-- A link that was taken back does not count. A rule whose weights are all 0 spreads nothing. Read by whoever may read the
-- lease and the cost allocation.
create function public.lease_rent_spread_v1(p_workspace_id uuid, p_lease_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_bill record;
  v_ways jsonb;
begin
  perform public.lease_actor(p_workspace_id, false);
  if public.mcp_is_delegated() or not public.kpi_readable(p_workspace_id, 'finance.cost_allocation') then
    perform public.refuse('DKN01', '{"reason": "right"}'::jsonb, 'not allowed to read what spreads the rent');
  end if;
  if not public.feature_effective(p_workspace_id, 'purchaseAnalytics') then
    perform public.refuse('DKN01', null, 'the purchase figures are not enabled for this workspace');
  end if;
  if not exists (select 1 from public.premises_leases l where l.id = p_lease_id and l.workspace_id = p_workspace_id) then
    perform public.refuse('DKG11', '{"field": "lease", "reason": "unknown"}'::jsonb, 'unknown lease');
  end if;

  select d.id, coalesce(d.original_date, d.received_on) as billed_on, d.category into v_bill
    from public.lease_terms t
    join public.expense_occurrences o on o.schedule_id = t.schedule_id and o.workspace_id = p_workspace_id
    join public.purchase_commitment_matches m on m.occurrence_id = o.id and m.kind in ('match', 'variance')
    join public.purchase_documents d on d.id = m.purchase_id and d.workspace_id = p_workspace_id
   where t.lease_id = p_lease_id and t.kind = 'rent' and d.state = 'approved'
     and not exists (select 1 from public.purchase_commitment_matches r where r.original_match_id = m.id)
   order by coalesce(d.original_date, d.received_on) desc, d.created_datetime desc, d.id
   limit 1;
  if v_bill.id is null then return jsonb_build_object('state', 'no_bill'); end if;

  select jsonb_agg(distinct case when s.outcome = 'rule' and s.total_weight > 0
                                 then jsonb_build_object('state', 'rule', 'rule_id', s.rule_id, 'revision', s.revision, 'basis', s.basis)
                                 else jsonb_build_object('state', case s.outcome when 'rule' then 'none' else s.outcome end) end)
    into v_ways
    from public.cost_allocation_line_shares(p_workspace_id, v_bill.billed_on, v_bill.billed_on) s
   where s.purchase_id = v_bill.id and s.line_first;
  return jsonb_build_object('billed_on', v_bill.billed_on, 'category', v_bill.category)
      || case when v_ways is null then jsonb_build_object('state', 'none')
              when jsonb_array_length(v_ways) > 1 then jsonb_build_object('state', 'mixed')
              else v_ways -> 0 end;
end;
$fn$;
revoke execute on function public.lease_rent_spread_v1(uuid, uuid) from public, anon;
grant execute on function public.lease_rent_spread_v1(uuid, uuid) to authenticated;

select public.set_deskilo_schema_version(1449);
