-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_promote_first(p_workspace_id uuid, p_session_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_rules jsonb;
  v_w public.session_bookings;
begin
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  v_rules := public.session_booking_rules(p_workspace_id, v_s.service_id);
  if v_s.state <> 'scheduled'
     or now() >= v_s.starts_at - make_interval(mins => (v_rules ->> 'promote_until_minutes')::int)
     or (select count(*) from public.session_bookings b where b.session_id = v_s.id and b.state in ('booked', 'held', 'offered'))
        >= v_s.capacity then
    return null;
  end if;
  select * into v_w from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state = 'waiting'
   order by b.waiting_position limit 1 for update;
  if v_w.id is null then
    return null;
  end if;
  begin
    update public.session_bookings
       set state = 'booked', waiting_position = null,
           cancel_deadline = v_s.starts_at - make_interval(hours => (v_rules ->> 'cancel_hours')::int)
     where id = v_w.id;
    if coalesce(v_s.offered_price_minor, 0) > 0 then
      perform public.session_entitlement_take(p_workspace_id, v_w.id);
    end if;
  exception when sqlstate 'DKO03' then
    -- nothing pays for this person now: the place is held for them, and they are told
    update public.session_bookings
       set state = 'offered', waiting_position = null,
           offered_until = least(now() + make_interval(mins => (v_rules ->> 'offer_hold_minutes')::int), v_s.starts_at),
           cancel_deadline = v_s.starts_at - make_interval(hours => (v_rules ->> 'cancel_hours')::int)
     where id = v_w.id
    returning * into v_w;
    perform public.session_notice(v_w, 'session_place_offered', v_w.offered_until::text);
  end;
  return v_w.id;
end;
$function$
