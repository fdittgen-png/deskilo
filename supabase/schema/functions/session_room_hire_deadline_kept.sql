-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_deadline_kept(p_r session_room_reservations, p_me uuid)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(p_r.hire_deadline_kept,
                  (select h.cancel_until from public.session_room_hires h
                    where h.reservation_id = p_r.id and h.superseded_at is null and h.cancel_until < public.business_now(h.workspace_id)
                      and p_r.state = 'reserved'))
   where public.session_room_hire_by_practitioner(p_r.workspace_id, p_r.practitioner_id, p_me)
$function$
