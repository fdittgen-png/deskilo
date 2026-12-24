-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_kind_v1(p_workspace_id uuid, p_absence_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  a public.member_absences;
begin
  select * into a from public.member_absences x where x.workspace_id = p_workspace_id and x.id = p_absence_id;
  if a.id is null or (a.member_id <> v_me and not public.absence_decided_by(a, v_me)) then
    perform public.refuse('DKO19', '{"reason": "unknown"}'::jsonb, 'no such absence');
  end if;
  return jsonb_build_object('absence_id', a.id, 'kind', a.kind);
end;
$function$
