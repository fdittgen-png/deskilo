-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_operation_allowed(p_workspace uuid, p_feature text, p_operation text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return case p_operation
    when 'accept_new' then public.feature_effective(p_workspace, p_feature)
    when 'service_existing' then true
    when 'suspended' then false
    else null
  end;
end;
$function$
