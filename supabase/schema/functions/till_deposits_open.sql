-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_deposits_open(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('session_id', s.id, 'till', t.name, 'day', c.business_date, 'left_cents', x.left_cents)
                            order by c.business_date, t.name collate "C", s.id), '[]'::jsonb)
    from public.counter_till_sessions s
    join public.counter_tills t on t.workspace_id = s.workspace_id and t.id = s.till_id
    join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
    cross join lateral (select public.till_deposit_left(s.id) as left_cents) x
   where s.workspace_id = p_workspace_id and s.banked_minor > 0 and x.left_cents > 0
     and not public.till_day_left_out(p_workspace_id, c.business_date);
$function$
