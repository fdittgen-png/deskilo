-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_entry_booking(w uuid, booking uuid, at_time timestamp with time zone, minutes integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
 -- which booking it is, only to whose it is and to who manages the bookings: everybody else reads that a place is reserved
 select jsonb_build_object('booking',jsonb_build_object('state',r.status,'moved',r.starts_at<>at_time or r.ends_at<>at_time+make_interval(mins => minutes))
   ||case when public.has_permission(w,'manageReservations') or exists(select from public.members m where m.id=r.member_id and m.user_id=auth.uid())
     then jsonb_build_object('id',r.id) else '{}' end)
  from public.reservations r where r.workspace_id=w and r.id=booking
$function$
