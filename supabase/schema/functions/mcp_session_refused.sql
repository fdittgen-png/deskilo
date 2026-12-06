-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_session_refused(p_state text, p_detail text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_reason text;
begin
  begin
    v_reason := nullif(p_detail, '')::jsonb ->> 'reason';
  exception when invalid_text_representation then
    v_reason := null;
  end;
  return public.mcp_outcome('conflict', jsonb_build_object('reason', coalesce(v_reason, p_state)), 'refused');
end;
$function$
