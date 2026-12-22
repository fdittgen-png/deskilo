-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservation_of(p_workspace_id uuid, p_id uuid, p_me uuid, p_any boolean)
 RETURNS session_room_reservations
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.session_room_reservations;
begin
  select * into v_r from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_id;
  if v_r.id is null
     or not (p_any or exists (select 1 from public.session_practitioners p
                               where p.workspace_id = p_workspace_id and p.id = v_r.practitioner_id and p.member_id = p_me)) then
    perform public.refuse('DKO17', '{"reason": "unknown"}'::jsonb, 'no such reservation');
  end if;
  return v_r;
end;
$function$
