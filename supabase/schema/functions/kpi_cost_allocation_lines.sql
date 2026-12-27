-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_cost_allocation_lines(p_workspace_id uuid, p_from text, p_to text, p_resource_kind text, p_resource_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_currency text; v_start date; v_cut date;
  v_lines jsonb; v_count bigint;
  -- the most shares one answer holds: a bounded read, the rest named by line_count
  v_limit constant integer := 200;
begin
  -- The figure's own refusals (its right, its feature, the months, the currency): the lines are read under them.
  v_currency := public.kpi_cost_allocation(p_workspace_id, p_from, p_to) ->> 'currency';
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + make_interval(months => 1))::date - 1;

  with ls as materialized (
    select * from public.cost_allocation_line_shares(p_workspace_id, v_start, v_cut)
  ), hit as (
    -- A resource's shares; a site's placed lines and the shares of the resources on it. A kind that is no level,
    -- office, desk, seat or site names nothing.
    select ls.* from ls
     where ls.minor <> 0 and ls.outcome in ('rule', 'placed', 'site')
       and ((ls.resource_kind = p_resource_kind and ls.resource_id = p_resource_id::text)
            or (p_resource_kind = 'site' and ls.resource_kind <> 'site'
                -- the day of the line, as in the figure
                and (select p.id from public.place_path(p_workspace_id, ls.resource_kind, ls.resource_id::uuid, ls.dated) p
                      where p.depth = 0) = p_resource_id))
  ), numbered as (
    select h.*, row_number() over (order by h.dated, h.line_id, h.resource_kind, h.resource_id) as n,
           count(*) over () as total
      from hit h
  )
  select coalesce(jsonb_agg(jsonb_build_object(
             'purchase_line_id', n.line_id, 'purchase_id', coalesce(n.purchase_id, n.line_id), 'line_no', coalesce(l.line_no, 1),
             'description', coalesce(l.description, nullif(e.note, ''), e.category), 'bank_line_id', e.line_id, 'reference', coalesce(d.original_reference, ''),
             'dated', n.dated, 'line_cost_minor', n.cost::text, 'share_minor', n.minor::text,
             'outcome', n.outcome, 'rule_id', n.rule_id, 'revision', n.revision, 'basis', n.basis,
             'resource_kind', n.resource_kind, 'resource_id', n.resource_id)
             order by n.n) filter (where n.n <= v_limit), '[]'::jsonb),
         coalesce(max(n.total), 0)
    into v_lines, v_count
    from numbered n
    left join public.purchase_lines l on l.id = n.line_id
    left join public.purchase_documents d on d.id = n.purchase_id
    left join public.bank_line_entries e on e.id = n.line_id and n.purchase_id is null;

  return jsonb_build_object(
    'kpi', 'finance.cost_allocation', 'version', 2,
    'from', p_from, 'to', p_to, 'currency', v_currency,
    'resource_kind', p_resource_kind, 'resource_id', p_resource_id,
    'lines', v_lines, 'line_count', v_count, 'limit', v_limit, 'truncated', v_count > v_limit);
end
$function$
