-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_teachers_v1(p_workspace_id uuid)
 RETURNS TABLE(practitioner_id uuid, name text, agreed boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.id, p.display_name, p.public_consent
    from public.session_practitioners p
   where p.workspace_id = p_workspace_id
     and (p.public_consent or public.session_books_for_anyone(p_workspace_id))
     and p.retired_at is null
     and public.feature_effective(p_workspace_id, 'sessions')
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                   and m.status = 'active')
$function$
