-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_generate_ahead()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e record;
  v_done int := 0;
begin
  for e in
    select t.id, t.workspace_id from public.session_timetable_entries t
     where t.retired_at is null and public.feature_effective(t.workspace_id, 'sessions')
  loop
    begin
      perform public.session_generate(e.id, public.session_horizon(e.workspace_id));
      v_done := v_done + 1;
    exception when sqlstate 'DKO02' or sqlstate 'DKO01' then
      raise notice 'timetable entry % not made ahead: %', e.id, sqlerrm;
    end;
  end loop;
  return v_done;
end;
$function$
