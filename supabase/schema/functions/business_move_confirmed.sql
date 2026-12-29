-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_confirmed(p_print text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('confirmed', true, 'workspace_id', w.id, 'name', w.name, 'confirmed_at', p.confirmed_at,
                            'status', (select m.status from public.members m where m.workspace_id = w.id and m.user_id = p.new_user_id))
    from public.moved_people p join public.workspaces w on w.id = p.workspace_id
   where p.code_print = p_print order by (w.environment = 'prod') desc, w.id limit 1
$function$
