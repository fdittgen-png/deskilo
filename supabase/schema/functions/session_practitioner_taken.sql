-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_taken(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange, p_except uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return exists (select 1 from public.sessions o
                  where o.workspace_id = p_workspace_id and o.practitioner_id = p_practitioner_id
                    and o.id is distinct from p_except
                    and public.session_state_occupies(o.state) and o.occupied && p_span)
      or exists (select 1 from public.session_leaders l join public.sessions o on o.id = l.session_id
                  where o.workspace_id = p_workspace_id and l.practitioner_id = p_practitioner_id and l.position > 0
                    and o.id is distinct from p_except
                    and public.session_state_occupies(o.state) and o.occupied && p_span);
end;
$function$
