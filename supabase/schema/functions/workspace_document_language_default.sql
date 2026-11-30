-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_document_language_default(p_workspace_id uuid, p_on date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
           (select p.preferred_locale from public.profiles p
             where p.id = w.created_by and public.document_language_supported(p.preferred_locale)),
           public.business_document_language('', w.country_code, p_on))
    from public.workspaces w where w.id = p_workspace_id;
$function$
