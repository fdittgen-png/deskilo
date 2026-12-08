-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_trace_timings_v1(p_from timestamp with time zone, p_to timestamp with time zone, p_route text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  if p_route is null then
    return jsonb_build_object(
      'forms', coalesce((
        select jsonb_agg(f order by (f ->> 'p95_ms')::integer desc nulls last)
          from (select jsonb_build_object('route', t.route, 'opened', count(*),
                         'p50_ms', round(percentile_cont(0.5) within group (order by t.duration_ms))::integer,
                         'p95_ms', round(percentile_cont(0.95) within group (order by t.duration_ms))::integer) as f
                  from public.trace_timings t
                 where t.kind = 'screen' and t.reported_at >= p_from and t.reported_at < p_to
                 group by t.route
                 order by percentile_cont(0.95) within group (order by t.duration_ms) desc
                 limit 200) q), '[]'::jsonb),
      'longest_tasks', coalesce((
        select jsonb_agg(f order by (f ->> 'p95_ms')::integer desc)
          from (select jsonb_build_object('route', t.route, 'kind', t.kind, 'label', t.label, 'count', count(*),
                         'p95_ms', round(percentile_cont(0.95) within group (order by t.duration_ms))::integer,
                         'max_ms', max(t.duration_ms)) as f
                  from public.trace_timings t
                 where t.kind in ('task', 'rpc', 'provider') and t.reported_at >= p_from and t.reported_at < p_to
                 group by t.route, t.kind, t.label
                 order by percentile_cont(0.95) within group (order by t.duration_ms) desc
                 limit 50) q), '[]'::jsonb));
  end if;
  return jsonb_build_object(
    'route', p_route,
    'parts', coalesce((
      select jsonb_agg(f order by (f ->> 'total_ms')::bigint desc)
        from (select jsonb_build_object('kind', t.kind, 'label', t.label, 'count', count(*),
                       'total_ms', sum(t.duration_ms),
                       'p95_ms', round(percentile_cont(0.95) within group (order by t.duration_ms))::integer,
                       'max_ms', max(t.duration_ms),
                       'started_p50_ms', round(percentile_cont(0.5) within group (order by t.started_ms))::integer) as f
                from public.trace_timings t
               where t.route = p_route and t.reported_at >= p_from and t.reported_at < p_to
               group by t.kind, t.label) q), '[]'::jsonb),
    'longest', coalesce((
      select jsonb_agg(jsonb_build_object('kind', t.kind, 'label', t.label, 'started_ms', t.started_ms,
                         'duration_ms', t.duration_ms, 'reported_at', t.reported_at, 'platform', t.platform,
                         'app_version', t.app_version) order by t.duration_ms desc)
        from (select * from public.trace_timings x
               where x.route = p_route and x.kind <> 'screen' and x.reported_at >= p_from and x.reported_at < p_to
               order by x.duration_ms desc limit 20) t), '[]'::jsonb));
end;
$function$
