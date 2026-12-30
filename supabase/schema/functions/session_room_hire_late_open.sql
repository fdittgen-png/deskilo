-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_late_open(p_reservation_id uuid, p_me uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform pg_advisory_xact_lock(hashtextextended('session-room-reservation:' || p_reservation_id::text, 4353));
  return exists (
    select 1 from public.session_room_hires h join public.session_practitioners p on p.id = h.practitioner_id
     where h.reservation_id = p_reservation_id and h.superseded_at is null and p.member_id = p_me
       and h.starts_at > public.business_now(h.workspace_id) and public.session_room_hire_on(h.workspace_id));
end;
$function$
