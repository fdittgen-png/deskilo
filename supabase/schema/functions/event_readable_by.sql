-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.event_readable_by(p_member_id uuid, p_workspace_id uuid, p_type text, p_actor uuid, p_subject uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m
                  where m.id = p_member_id and m.workspace_id = p_workspace_id)
     and (public.event_type_restriction(p_type) is null
          or public.member_has_permission(p_member_id, public.event_type_restriction(p_type)))
     and (coalesce(p_member_id in (p_actor, p_subject), false)
          or exists (select 1 from unnest(public.event_type_view_permissions(p_type)) perm
                      where public.member_has_permission(p_member_id, perm))
          or public.may_validate_by(p_member_id, p_workspace_id, p_type));
$function$
