-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_place_bookable(p_workspace_id uuid, p_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.feature_effective(p_workspace_id, 'placeBooking') and exists (
    select 1
      from public.levels l
     cross join (select public.level_booking_enabled(p_workspace_id) as whole, (public.default_site(p_workspace_id)).id as site) w
     cross join lateral (select coalesce(l.site_id, w.site) as site) x
     where l.workspace_id = p_workspace_id
       and ((w.whole and l.bookable_as_whole and p_id in (l.id, x.site))
         or exists (select 1 from public.offices o where o.level_id = l.id
              and ((w.whole and o.bookable_as_whole and p_id in (o.id, l.id, x.site))
                or exists (select 1 from public.desks d where d.office_id = o.id
                     and ((w.whole and d.bookable_as_whole and p_id in (d.id, o.id, l.id, x.site))
                       or exists (select 1 from public.seats s where s.desk_id = d.id and p_id in (s.id, d.id, o.id, l.id, x.site)
                            and public.resource_kind_enabled(p_workspace_id, s.resource_kind))))))));
$function$
