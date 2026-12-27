-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_site(r reservations)
 RETURNS sites
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when st.id is not null then st
              else jsonb_populate_record(null::public.sites, jsonb_build_object('id', f.site_id, 'workspace_id', l.workspace_id, 'name', f.name)) end
    from public.place_chain(case when r.level_id is not null then 'level' when r.office_id is not null then 'office'
                                 when r.desk_id is not null then 'desk' else 'seat' end,
                            coalesce(r.level_id, r.office_id, r.desk_id, r.seat_id)) c
    join public.levels l on l.id = c.id
    cross join lateral public.floor_site_on(l.workspace_id, l.id, public.business_day(l.workspace_id, r.starts_at)) f
    left join public.sites st on st.id = f.site_id and st.workspace_id = l.workspace_id
   where c.kind = 'level' and f.named
$function$
