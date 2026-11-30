-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setting_origin(p_workspace uuid, p_key text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when p_workspace is not null and exists (select 1 from public.setting_values s
           where s.scope = 'workspace' and s.workspace_id = p_workspace and s.key = p_key and s.valid_to is null)
      then 'workspace'
    when exists (select 1 from public.setting_values s
           where s.scope = 'platform' and s.key = p_key and s.valid_to is null)
      then 'platform'
    else 'default'
  end;
$function$
