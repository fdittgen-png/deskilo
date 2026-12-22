-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_room_asked(p_workspace_id uuid, p_args jsonb)
 RETURNS session_rooms
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_room public.session_rooms;
begin
  perform public.mcp_setup_arguments(p_args, array['workspace_id', 'request_id', 'room', 'purpose', 'starts_at', 'ends_at', 'note']);
  -- the purpose is asked of the person, never assumed; a blocked room is not an assistant's to make
  if coalesce(p_args ->> 'purpose', '') not in ('business', 'own_work') then
    perform public.refuse('DKS02', '{"reason": "purpose"}'::jsonb, 'purpose');
  end if;
  if btrim(coalesce(p_args ->> 'room', '')) = '' then
    perform public.refuse('DKS02', '{"reason": "room"}'::jsonb, 'room');
  end if;
  select * into v_room from public.session_rooms r
   where r.workspace_id = p_workspace_id and r.retired_at is null and lower(btrim(r.name)) = lower(btrim(p_args ->> 'room'));
  return v_room;
end;
$function$
