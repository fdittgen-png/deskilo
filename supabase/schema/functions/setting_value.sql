-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setting_value(p_workspace uuid, p_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb := public.setting_value_core(p_workspace, p_key);
begin
  if auth.uid() is not null and p_workspace is not null
     and not public.is_member_of(p_workspace) and not public.is_platform_owner() then
    raise exception 'not a member of the workspace';
  end if;
  return v;
end;
$function$
