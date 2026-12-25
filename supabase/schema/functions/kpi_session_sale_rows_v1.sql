-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_session_sale_rows_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_measure text, p_filter_by text DEFAULT NULL::text, p_filter_value text DEFAULT NULL::text, p_after integer DEFAULT 0, p_limit integer DEFAULT 100)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit int := least(greatest(coalesce(p_limit, 100), 1), 200);
  v_after int := greatest(coalesce(p_after, 0), 0);
  v_people boolean;
  v_zone text := (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = p_workspace_id);
begin
  perform public.require_session_sales(p_workspace_id, p_from, p_to, null, p_filter_by, p_filter_value);
  if coalesce(p_measure, '') not in ('invoiced', 'received', 'value') then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'the rows are of what was invoiced, received or worth');
  end if;
  v_people := coalesce(public.has_permission(p_workspace_id, 'viewPersonalData'), false);
  if p_measure = 'value' and not v_people then
    perform public.refuse('DKN01', null, 'what each class was worth asks for the right to the people');
  end if;
  if (p_measure = 'value' or p_filter_by is not distinct from 'practitioner')
     and public.session_sale_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) then
    return '{"rows": [], "next": null, "withheld": true}'::jsonb;
  end if;
  return (
    with page as (
      select s.*, o.among, d.shown, row_number() over (order by d.sorted, o.among, d.shown, s.ref, s.kind, s.sale) as n
        from public.session_sale_scope(p_workspace_id, p_from, p_to, case when v_people then 'practitioner' end, p_filter_by, p_filter_value) s
        cross join lateral (select 'others' = any (coalesce(s.keys, '{}')) as among) o
        cross join lateral (select date_trunc('day', s.at at time zone v_zone) at time zone v_zone as day) l
        cross join lateral (select case when p_measure = 'value' then l.day else s.at end as sorted,
                                   case when p_measure = 'value' and o.among then l.day else s.at end as shown) d
       where s.measure = p_measure
       order by d.sorted, o.among, d.shown, s.ref, s.kind, s.sale offset v_after limit v_limit + 1
    )
    select jsonb_build_object('withheld', false, 'next', case when count(*) > v_limit then v_after + v_limit end,
      'rows', coalesce(jsonb_agg(jsonb_build_object('at', p.shown, 'kind', p.kind, 'amount_minor', p.amount_minor, 'currency', p.currency,
                'number', p.number, 'open', p.open, 'day_only', p_measure = 'value' and p.among, 'session_id', case when v_people and not p.among then x.id end, 'service', coalesce(v.name, '')) order by p.n)
                filter (where p.n <= v_after + v_limit), '[]'::jsonb))
      from page p
      left join public.sessions x on x.workspace_id = p_workspace_id and cardinality(p.session_ids) = 1 and x.id = p.session_ids[1]
      left join public.services v on v.workspace_id = p_workspace_id and v.id = x.service_id);
end
$function$
