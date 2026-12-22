-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reserve_session_room_once(p_workspace_id uuid, p_request_id uuid, p_room_id uuid, p_purpose text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_practitioner_id uuid DEFAULT NULL::uuid, p_note text DEFAULT NULL::text, p_buffer_before_minutes integer DEFAULT 0, p_buffer_after_minutes integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'an assistant reserves through its own operation');
  end if;
  return public.session_room_reserve_core(p_workspace_id, p_request_id, p_room_id, p_purpose, p_starts_at, p_ends_at,
                                          p_practitioner_id, p_note, p_buffer_before_minutes, p_buffer_after_minutes);
end;
$function$
