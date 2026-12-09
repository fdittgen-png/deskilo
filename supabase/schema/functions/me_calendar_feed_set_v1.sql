-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_calendar_feed_set_v1(p_detail text, p_busy_label text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_calendar_feed_caller();
begin
  if p_detail is null or p_detail not in ('busy', 'full') then
    raise exception 'a calendar address shows the busy times or the full dates' using errcode = 'DKN02',
      detail = 'feed_detail';
  end if;
  if p_busy_label is not null and char_length(btrim(p_busy_label)) not between 1 and 40 then
    raise exception 'the word for a busy time has 1 to 40 characters' using errcode = 'DKN02', detail = 'feed_label';
  end if;
  update public.me_calendar_feeds f
     set detail = p_detail, busy_label = coalesce(btrim(p_busy_label), f.busy_label)
   where f.user_id = v_me;
  return public.me_calendar_feed_v1();
end;
$function$
