-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.booking_event_visible(p_workspace uuid, p_reservation uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_reservation is null
      or (exists (select 1 from public.members m
                   where m.workspace_id = p_workspace and m.user_id = auth.uid()
                     and m.status in ('active', 'paused'))
          and (not exists (select 1 from public.levels l
                            where l.workspace_id = p_workspace and l.kind = 'external')
               or exists (
            select 1 from public.reservations r
             where r.id = p_reservation and r.workspace_id = p_workspace
               and public.reservation_place_visible(r.workspace_id, r.member_id, r.seat_id,
                                                    r.desk_id, r.office_id, r.level_id,
                                                    r.removed_place_hidden))));
$function$
