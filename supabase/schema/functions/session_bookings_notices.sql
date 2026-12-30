-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_bookings_notices()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
begin
  if not public.feature_effective(new.workspace_id, 'sessionNotices') then
    return null;
  end if;
  if new.state = 'booked' and (tg_op = 'INSERT' or old.state is distinct from 'booked') then
    perform public.session_notice(new, 'session_booked', 'booked');
    perform public.session_reminder_enqueue(new);
    if new.cancel_deadline is not null and public.business_now(new.workspace_id) > new.cancel_deadline then
      select * into v_s from public.sessions s where s.workspace_id = new.workspace_id and s.id = new.session_id;
      perform public.session_practitioner_notice(v_s, new.id, 'session_booked_late', 'booked_late');
    end if;
  elsif tg_op = 'UPDATE' and new.state = 'cancelled' and old.state is distinct from 'cancelled'
        and coalesce(new.cancelled_late, false) then
    select * into v_s from public.sessions s where s.workspace_id = new.workspace_id and s.id = new.session_id;
    perform public.session_practitioner_notice(v_s, new.id, 'session_cancelled_late', 'cancelled_late');
  end if;
  return null;
end;
$function$
