-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_actor(p_practitioner_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('name', public.account_display_name(m.user_id),
                            'business', not public.session_room_hire_by_practitioner(m.workspace_id, p_practitioner_id, m.id))
    from public.members m where m.id = p_member_id
$function$
