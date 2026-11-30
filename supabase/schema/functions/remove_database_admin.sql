-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remove_database_admin(p_target uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.require_database_reviewer(true);
  if p_target = auth.uid() then raise exception 'nobody removes themselves here; ask another administrator'; end if;
  return public.revoke_database_admin_internal(p_target, 'admin:' || auth.uid());
end;
$function$
