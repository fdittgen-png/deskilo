-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_booking_times(w uuid, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 r public.reservations;
 manages boolean := public.has_permission(w,'manageReservations');
 zone_name text := (select coalesce(nullif(x.timezone,''),'UTC') from public.workspaces x where x.id=w);
begin
 if data->>'kind' is distinct from 'Event' then perform public.refuse('DKG11', '{"field": "reservation", "reason": "unexpected"}'::jsonb, 'only an event names a booking'); end if;
 if not public.feature_effective(w,'placeBooking') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'places are not booked'); end if;
 if not manages and not public.has_permission(w,'makeReservations') then perform public.refuse('DKN01', '{"reason": "right"}'::jsonb, 'not allowed to book'); end if;
 select * into r from public.reservations x where x.workspace_id=w and x.id=(data->>'reservation')::uuid;
 if r.id is null then perform public.refuse('DKG11', '{"field": "reservation", "reason": "unknown"}'::jsonb, 'unknown booking'); end if;
 if not manages and not exists(select from public.members m where m.id=r.member_id and m.user_id=auth.uid()) then
  perform public.refuse('DKN01', '{"reason": "booking"}'::jsonb, 'not your booking');
 end if;
 if r.status in ('cancelled','released') then perform public.refuse('DKG11', '{"field": "reservation", "reason": "cancelled"}'::jsonb, 'the booking does not stand'); end if;
 if exists(select from public.events v where v.reservation_id=r.id and v.action='created' and v.status='pending') then
  perform public.refuse('DKG11', '{"field": "reservation", "reason": "undecided"}'::jsonb, 'the booking awaits a decision');
 end if;
 return jsonb_build_object('reservation',r.id,'member',r.member_id,'day',(r.starts_at at time zone zone_name)::date,'at_time',r.starts_at,
  'minutes',ceil(extract(epoch from r.ends_at-r.starts_at)/60)::int);
end $function$
