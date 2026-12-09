-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_caller()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'sign in to arrange a meeting' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not arrange the person''s meetings' using errcode = 'DKN01', detail = 'assistant';
  end if;
  return v_me;
end;
$function$
