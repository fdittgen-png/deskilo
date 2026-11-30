-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_definition_for_reader(p_workspace_id uuid, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.bi_definition_metrics(p) m
                  where not public.bi_metric_readable(p_workspace_id, m)) then
    return p;
  end if;
  if p -> 'v' = '1'::jsonb then
    return p
      || case when p ? 'cards' then jsonb_build_object('cards', coalesce((
             select jsonb_agg(c order by o)
               from jsonb_array_elements(p -> 'cards') with ordinality x(c, o)
              where public.bi_metric_readable(p_workspace_id, c #>> '{}')), '[]'::jsonb))
              else '{}'::jsonb end
      || case when p ? 'metrics' then jsonb_build_object('metrics', coalesce((
             select jsonb_object_agg(e.key, e.value)
               from jsonb_each(p -> 'metrics') e
              where public.bi_metric_readable(p_workspace_id, e.key)), '{}'::jsonb))
              else '{}'::jsonb end;
  end if;
  return p || jsonb_build_object('pages', (
    select jsonb_agg(pg || jsonb_build_object('visuals', coalesce((
             select jsonb_agg(v order by vo)
               from jsonb_array_elements(coalesce(pg -> 'visuals', '[]'::jsonb)) with ordinality y(v, vo)
              where coalesce(jsonb_typeof(v -> 'metricId'), 'null') <> 'string'
                 or public.bi_metric_readable(p_workspace_id, v ->> 'metricId')), '[]'::jsonb))
           order by po)
      from jsonb_array_elements(p -> 'pages') with ordinality x(pg, po)));
end;
$function$
