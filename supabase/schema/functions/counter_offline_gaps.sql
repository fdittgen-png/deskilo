-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_offline_gaps(p_session_id uuid, p_devices uuid[] DEFAULT NULL::uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(distinct g.n order by g.n), '[]'::jsonb)
    from (select m.device_id, generate_series(1, m.top) as n
            from (select o.device_id, max(o.seq) as top from public.counter_offline_sales o
                   where o.till_session_id = p_session_id and (p_devices is null or o.device_id = any (p_devices)) group by o.device_id) m) g
   where not exists (select 1 from public.counter_offline_sales o where o.till_session_id = p_session_id and o.device_id = g.device_id and o.seq = g.n)
$function$
