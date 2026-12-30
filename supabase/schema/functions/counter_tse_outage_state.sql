-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_outage_state(p_workspace_id uuid, p_till_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'outage_id', o.id, 'till_id', o.till_id, 'started_at', o.started_at, 'reason', o.reason,
           'cutoff_at', o.started_at + c.cutoff, 'reopened_until', r.open_until,
           'blocked', now() >= o.started_at + c.cutoff and (r.open_until is null or r.open_until <= now())) -- real time: an outage lasts real hours
           order by o.started_at), '[]'::jsonb)
    from public.counter_tse_outages o
    cross join (select public.counter_tse_outage_cutoff(p_workspace_id) as cutoff) c
    left join lateral (select max(x.open_until) as open_until from public.counter_tse_reopenings x
                        where x.workspace_id = o.workspace_id and x.outage_id = o.id) r on true
   where o.workspace_id = p_workspace_id and o.ended_at is null and (p_till_id is null or o.till_id = p_till_id)
$function$
