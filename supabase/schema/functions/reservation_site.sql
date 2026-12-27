-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_site(r reservations)
 RETURNS sites
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select st
    from public.place_chain(case when r.level_id is not null then 'level' when r.office_id is not null then 'office'
                                 when r.desk_id is not null then 'desk' else 'seat' end,
                            coalesce(r.level_id, r.office_id, r.desk_id, r.seat_id)) c
    join public.levels l on l.id = c.id
    join public.sites st on st.id = l.site_id
   where c.kind = 'level'
$function$
