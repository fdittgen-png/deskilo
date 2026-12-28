-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_template_readable(p_template_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.workspace_templates t
     where t.id = p_template_id
       and auth.uid() is not null
       and (
         t.visibility in ('builtin', 'public')
         or (t.owner_workspace_id is not null
             and public.is_owner_of(t.owner_workspace_id))
         or (t.visibility = 'shared'
             and (public.holds_template_grant(t.id) or public.holds_template_audience(t.id)))
       ));
$function$
