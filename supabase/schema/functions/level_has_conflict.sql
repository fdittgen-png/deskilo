-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.level_has_conflict(p_level_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.reservations r
    left join public.seats s on s.id = r.seat_id
    left join public.desks d on d.id = coalesce(s.desk_id, r.desk_id)
    left join public.offices o on o.id = coalesce(r.office_id, d.office_id)
    where r.status in ('reserved','checked_in')
      and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
      and (r.level_id = p_level_id or o.level_id = p_level_id)
  );
$function$
