-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_bookings_notices()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.state = 'booked' and (tg_op = 'INSERT' or old.state is distinct from 'booked')
     and public.feature_effective(new.workspace_id, 'sessionNotices') then
    perform public.session_notice(new, 'session_booked', 'booked');
    perform public.session_reminder_enqueue(new);
  end if;
  return null;
end;
$function$
