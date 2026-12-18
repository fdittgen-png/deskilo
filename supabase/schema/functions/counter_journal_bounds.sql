-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_bounds(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(b.stream, jsonb_build_object(
           'start', jsonb_build_object('position', coalesce(s.position, 0), 'hash', coalesce(s.hash, repeat('0', 64))),
           'end', jsonb_build_object('position', b.position, 'hash', b.hash))), '{}'::jsonb)
    from (select distinct on (e.stream) e.stream, e.position, e.hash from public.counter_journal_entries e
           where e.workspace_id = p_workspace_id and e.occurred_at < p_to order by e.stream, e.position desc) b
    left join lateral (select x.position, x.hash from public.counter_journal_entries x
                        where x.workspace_id = p_workspace_id and x.stream = b.stream and x.occurred_at < p_from
                        order by x.position desc limit 1) s on true
$function$
