-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_ended(p_rooms uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(public.account_display_name(u.user_id), ''), 'ended_at', u.ended_at, 'reason', u.reason) order by u.ended_at desc, u.id), '[]')
    from public.business_move_undone u where u.workspace_id = any (p_rooms)
$function$
