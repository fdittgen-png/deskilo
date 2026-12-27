-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
$function$
