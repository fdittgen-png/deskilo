-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_replay(p_done jsonb, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if (select a.kind from public.member_absences a where a.id = (p_done ->> 'absence_id')::uuid) is distinct from p_kind then
    perform public.refuse('DKG30', null, 'this request id already holds another request');
  end if;
  return p_done;
end;
$function$
