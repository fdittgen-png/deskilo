-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_class_booked_at(p_me uuid, p_booking uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select b.workspace_id from public.me_class_members(p_me) own join public.session_bookings b on b.member_id = own.id where b.id = p_booking
$function$
