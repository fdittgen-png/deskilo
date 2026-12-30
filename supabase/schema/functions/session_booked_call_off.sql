-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_booked_call_off(p_s sessions)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_b public.session_bookings;
  v_count int := 0;
  v_tell boolean := public.feature_effective(p_s.workspace_id, 'sessionNotices');
begin
  for v_b in select * from public.session_bookings b
              where b.workspace_id = p_s.workspace_id and b.session_id = p_s.id and b.state <> 'cancelled'
              order by b.id for update
  loop
    update public.session_bookings
       set state = 'cancelled', waiting_position = null, offered_until = null, held_until = null,
           cancelled_at = public.business_now(p_s.workspace_id), cancelled_late = false
     where id = v_b.id;
    perform public.session_entitlement_give_back(p_s.workspace_id, v_b.id);
    perform public.session_enrolment_follow(v_b.enrolment_id, 'business');
    if public.session_course_keeps_invoice(v_b.id) then
      v_b.paid_kind := null;
    end if;
    -- the booking as it was: the notice says whether what paid for it comes back; none with the notices off
    if v_tell then
      perform public.session_notice(v_b, 'session_called_off', p_s.id::text);
    end if;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$function$
