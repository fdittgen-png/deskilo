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
begin
  perform public.require_session_sales(p_workspace_id, p_from, p_to, null, p_filter_by, p_filter_value);
  if coalesce(p_measure, '') not in ('invoiced', 'received', 'value') then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'the rows are of what was invoiced, received or worth');
  end if;
  if p_filter_by is not distinct from 'practitioner' and public.session_sale_withheld(p_workspace_id, p_from, p_to, p_filter_value) then
    return '{"rows": [], "next": null, "withheld": true}'::jsonb;
  end if;
  return (
    with page as (
      select s.*, row_number() over (order by s.at, s.ref, s.kind) as n
        from public.session_sale_scope(p_workspace_id, p_from, p_to, p_filter_by) s
       where s.measure = p_measure and (p_filter_by is null or p_filter_value = any (s.keys))
       order by s.at, s.ref, s.kind offset v_after limit v_limit + 1
    )
    select jsonb_build_object('withheld', false, 'next', case when count(*) > v_limit then v_after + v_limit end,
      'rows', coalesce(jsonb_agg(jsonb_build_object('at', p.at, 'kind', p.kind, 'amount_minor', p.amount_minor, 'currency', p.currency,
                'number', p.number, 'open', p.open, 'session_id', x.id, 'service', coalesce(v.name, '')) order by p.n)
                filter (where p.n <= v_after + v_limit), '[]'::jsonb))
      from page p
      left join public.sessions x on x.workspace_id = p_workspace_id and cardinality(p.session_ids) = 1 and x.id = p.session_ids[1]
      left join public.services v on v.workspace_id = p_workspace_id and v.id = x.service_id);
end
$function$
