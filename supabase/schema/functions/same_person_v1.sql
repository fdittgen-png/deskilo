-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.same_person_v1(p_workspace uuid, p_facts jsonb, p_kind text DEFAULT NULL::text, p_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.same_person_guard(p_workspace);
  return public.same_person_hits(p_workspace, p_facts, p_kind, p_id);
end;
$function$
