-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_template_language(p_template workspace_templates, p_workspace_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when p_workspace_id is null then coalesce(public.account_auth_locale(auth.uid()), 'en') else coalesce(
    (select a.language from public.workspace_template_applications a
      where a.workspace_id = p_workspace_id and a.language is not null and (a.template_id = p_template.id or a.template_key = p_template.key)
      order by a.applied_at, a.id limit 1),
    (select w.default_locale from public.workspaces w where w.id = p_workspace_id and public.document_language_supported(w.default_locale)),
    (select l from (select current_setting('deskilo.creation_language', true) as l) s where public.document_language_supported(l)),
    public.workspace_document_language_default(p_workspace_id, public.workspace_today(p_workspace_id)), 'en') end;
$function$
