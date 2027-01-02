-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_sessions_page_v1(p_from timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_workspace_id uuid DEFAULT NULL::uuid, p_direction text DEFAULT 'asc'::text, p_after_start timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then
    raise exception 'sign in to read your sessions' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not read the person''s sessions' using errcode = 'DKN01', detail = 'assistant';
  end if;
  return public.me_classes_page(auth.uid(), p_from, p_to, p_workspace_id, p_direction, p_after_start, p_after_id);
end;
$function$
