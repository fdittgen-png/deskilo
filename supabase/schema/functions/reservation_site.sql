-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_site(r reservations)
 RETURNS sites
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select st from public.sites st
   where st.id = coalesce(
     (select l.site_id from public.levels l where l.id = r.level_id),
     (select l.site_id from public.offices o join public.levels l on l.id = o.level_id where o.id = r.office_id),
     (select l.site_id from public.desks d join public.offices o on o.id = d.office_id join public.levels l on l.id = o.level_id where d.id = r.desk_id),
     (select l.site_id from public.seats s join public.desks d on d.id = s.desk_id join public.offices o on o.id = d.office_id join public.levels l on l.id = o.level_id where s.id = r.seat_id));
$function$
