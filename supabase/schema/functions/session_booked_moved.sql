-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_booked_moved(p_s sessions)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_b public.session_bookings;
  v_count int := 0;
begin
  if not public.feature_effective(p_s.workspace_id, 'sessionNotices') then
    return 0;
  end if;
  for v_b in select * from public.session_bookings b
              where b.workspace_id = p_s.workspace_id and b.session_id = p_s.id and b.state <> 'cancelled'
              order by b.id
  loop
    perform public.session_notice(v_b, 'session_moved', 'r' || p_s.revision);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$function$
