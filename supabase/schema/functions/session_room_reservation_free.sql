-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservation_free(p_workspace_id uuid, p_room_id uuid, p_occupied tstzrange, p_except uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hit jsonb;
begin
  if not public.session_room_taken(p_workspace_id, p_room_id, p_occupied, p_except) then
    return;
  end if;
  select jsonb_build_object('reason', 'room_taken', 'by', t.kind, 'starts_at', t.starts_at, 'ends_at', t.ends_at,
                            'from', to_char(t.starts_at at time zone w.timezone, 'HH24:MI'),
                            'until', to_char(t.ends_at at time zone w.timezone, 'HH24:MI'))
    into v_hit
    from public.session_room_takers(p_workspace_id, p_room_id, p_occupied, p_except) t
    join public.workspaces w on w.id = p_workspace_id
   order by t.starts_at, t.kind
   limit 1;
  perform public.refuse('DKO17', v_hit, 'the room is taken then');
end;
$function$
