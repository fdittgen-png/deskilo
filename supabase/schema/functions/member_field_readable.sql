-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_field_readable(p_member_id uuid, p_definition_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.workspace_field_definitions d
      join public.members subject on subject.id = p_member_id
     where d.id = p_definition_id
       and d.workspace_id = subject.workspace_id
       and public.is_member_of(d.workspace_id)
       and (
         -- your own answer, always
         subject.user_id = auth.uid()
         -- or the definition says who else
         or (d.visibility = 'members')
         or (d.visibility = 'managers'
             and public.has_permission(d.workspace_id, 'viewPersonalData'))
       ));
$function$
