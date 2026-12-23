-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_offers_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_b public.session_bookings;
  v_rules jsonb;
  v_lapsed int := 0;
  v_called int := 0;
begin
  for v_s in select s.* from public.sessions s
              where s.state = 'scheduled'
                and exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state = 'offered'
                                                                      and b.offered_until <= now())
              order by s.id
  loop
    perform 1 from public.sessions s where s.id = v_s.id for update;
    for v_b in select * from public.session_bookings b
                where b.session_id = v_s.id and b.state = 'offered' and b.offered_until <= now() for update
    loop
      update public.session_bookings
         set state = 'cancelled', offered_until = null, cancelled_at = now(), cancelled_late = false
       where id = v_b.id;
      v_lapsed := v_lapsed + 1;
      perform public.session_promote_first(v_s.workspace_id, v_s.id);
    end loop;
  end loop;
  for v_s in select s.* from public.sessions s where s.state = 'scheduled' and s.starts_at > now() order by s.id
  loop
    v_rules := public.session_booking_rules(v_s.workspace_id, v_s.service_id);
    continue when (v_rules ->> 'min_participants')::int = 0
               or now() < v_s.starts_at - make_interval(hours => (v_rules ->> 'min_check_hours')::int);
    select * into v_s from public.sessions s where s.id = v_s.id for update;
    continue when v_s.state <> 'scheduled'
               or (select count(*) from public.session_bookings b where b.session_id = v_s.id
                                                                       and b.state in ('booked', 'held', 'attended'))
                  >= (v_rules ->> 'min_participants')::int;
    update public.sessions set state = 'cancelled', state_reason = 'below_minimum' where id = v_s.id;
    for v_b in select * from public.session_bookings b
                where b.session_id = v_s.id and b.state <> 'cancelled' for update
    loop
      update public.session_bookings
         set state = 'cancelled', waiting_position = null, offered_until = null, held_until = null,
             cancelled_at = now(), cancelled_late = false
       where id = v_b.id;
      perform public.session_entitlement_give_back(v_s.workspace_id, v_b.id);
      perform public.session_enrolment_follow(v_b.enrolment_id, 'business');
      if public.session_course_keeps_invoice(v_b.id) then
        v_b.paid_kind := null;
      end if;
      perform public.session_notice(v_b, 'session_called_off', v_s.id::text);
    end loop;
    v_called := v_called + 1;
  end loop;
  return jsonb_build_object('offers_lapsed', v_lapsed, 'sessions_called_off', v_called);
end;
$function$
