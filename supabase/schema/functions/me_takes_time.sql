-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_takes_time(p_me uuid, p_item jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_item ->> 'kind'
    when 'booking' then p_item ->> 'state' in ('reserved', 'checked_in', 'completed')
    when 'class' then p_item ->> 'state' in ('booked', 'held', 'attended')
    when 'teaching' then public.session_state_occupies(p_item ->> 'state')
    when 'meeting' then p_item ->> 'state' in ('organiser', 'accepted')
    when 'project' then public.me_own_work(p_me, p_item ->> 'key')
    else false end
$function$
