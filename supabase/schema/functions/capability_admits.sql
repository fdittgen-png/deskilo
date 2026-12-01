-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.capability_admits(p_workspace_id uuid, p_key text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- shared: admissions together, a state change after the ones in flight
  perform pg_advisory_xact_lock_shared(public.capability_lock_key(p_workspace_id, p_key));
  return public.feature_effective(p_workspace_id, p_key)
     and not exists (select 1 from public.capability_states s
                      where s.workspace_id = p_workspace_id and s.capability_key = p_key
                        and s.state <> 'active');
end;
$function$
