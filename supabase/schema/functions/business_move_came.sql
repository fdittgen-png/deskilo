-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_came(p_members uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('confirmed', true, 'workspace_id', w.id, 'name', w.name, 'confirmed_at', m.claimed_at, 'status', m.status)
    from public.members m join public.workspaces w on w.id = m.workspace_id
   where m.id = any (p_members) order by (m.status <> 'exited') desc, (w.environment = 'prod') desc, w.id limit 1
$function$
