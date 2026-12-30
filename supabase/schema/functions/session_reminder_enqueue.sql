-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_reminder_enqueue(p_b session_bookings)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_lead int := (public.setting_value(p_b.workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::int;
begin
  select * into v_s from public.sessions s where s.workspace_id = p_b.workspace_id and s.id = p_b.session_id;
  if v_lead > 0 and v_s.id is not null and coalesce(coalesce(p_b.happened_at, p_b.created_datetime), public.business_now(p_b.workspace_id)) < v_s.starts_at - make_interval(mins => v_lead) then
    perform public.session_notice(p_b, 'session_reminder', public.session_reminder_occasion(v_s));
  end if;
end;
$function$
