-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_late_due(p_r session_room_reservations, p_me uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select round(h.amount_minor * h.late_share_percent / 100.0)::bigint
      from public.session_room_hires h join public.session_practitioners p on p.id = h.practitioner_id
     where h.reservation_id = p_r.id and h.superseded_at is null and p.member_id = p_me
       -- a request costs nothing to withdraw, unless it stood before and its practitioner moved it after the deadline
       and (p_r.state = 'reserved' or p_r.hire_deadline_kept is not null) and now() > h.cancel_until
       and public.session_room_hire_on(p_r.workspace_id)
       and not public.session_room_hire_employed(p_r.workspace_id, h.practitioner_id, h.starts_at)), 0)
$function$
