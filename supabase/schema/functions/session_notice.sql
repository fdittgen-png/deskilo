-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_notice(p_b session_bookings, p_kind text, p_occasion text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion)
  values (p_b.workspace_id, p_kind, p_b.id, p_b.session_id, p_b.member_id, p_occasion)
  on conflict (workspace_id, booking_id, kind, occasion) do nothing
$function$
