-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_calendar_v1(p_from timestamp with time zone, p_to timestamp with time zone, p_after_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_key text DEFAULT NULL::text, p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'sign in to read your calendar' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not read the person''s calendar' using errcode = 'DKN01', detail = 'assistant';
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 366) then
    raise exception 'a calendar period ends after it starts and spans at most 366 days' using errcode = 'DKN02',
      detail = 'calendar_period';
  end if;
  return public.me_calendar_page(v_me, p_from, p_to, p_after_at, p_after_key, p_limit);
end;
$function$
