-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_works(p_workspace_id uuid, p_practitioner_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_service_id uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_zone text;
begin
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  if v_zone is null or p_from is null or p_to is null or p_from >= p_to then
    return false;
  end if;
  return public.session_practitioner_open(p_workspace_id, p_practitioner_id, (p_from at time zone v_zone)::date, true, p_service_id)
         @> tstzrange(p_from, p_to, '[)');
end;
$function$
