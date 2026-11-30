-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_workspace_setting_text(p_workspace uuid, p_key text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select s.value from public.setting_values s
      where s.scope = 'workspace' and s.workspace_id = p_workspace and s.key = p_key and s.valid_to is null),
    (select s.value from public.setting_values s
      where s.scope = 'platform' and s.key = p_key and s.valid_to is null),
    (select d.default_value from public.setting_definitions d where d.key = p_key)) #>> '{}';
$function$
