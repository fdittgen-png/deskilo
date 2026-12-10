-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_availability_free_places(p_workspace uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_resource text, p_party_size integer)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with span as (select tstzrange(p_from, p_to) as r),
  busy as (
    select x.seat_id, x.desk_id, x.office_id, x.level_id
      from public.reservations x, span
     where x.workspace_id = p_workspace and x.status in ('reserved', 'checked_in')
       and tstzrange(x.starts_at, x.ends_at) && span.r),
  seat_places as (
    select s.id, d.id as desk_id, o.id as office_id, l.id as level_id
      from public.seats s
      join public.desks d on d.id = s.desk_id
      join public.offices o on o.id = d.office_id
      join public.levels l on l.id = o.level_id, span
     where s.workspace_id = p_workspace and public.place_visible_to(null, o.id, null)
       and s.resource_kind = case p_resource when 'desk' then 'seat' when 'meeting_room' then 'room' else 'parking' end
       and public.resource_kind_enabled(p_workspace, s.resource_kind)
       and (p_resource <> 'meeting_room' or coalesce(s.capacity, 0) >= p_party_size)
       and not ((s.blocked_from is not null or s.blocked_to is not null)
                and tstzrange(coalesce(s.blocked_from, '-infinity'::timestamptz),
                              coalesce(s.blocked_to, 'infinity'::timestamptz)) && span.r)
       and not exists (select 1 from busy b where b.seat_id = s.id or b.desk_id = d.id or b.office_id = o.id
                                                or b.level_id = l.id))
  select case
    when p_resource in ('desk', 'meeting_room', 'parking') then (select count(*)::integer from seat_places)
    when p_resource = 'office' then (
      select count(*)::integer
        from public.offices o
        join public.levels l on l.id = o.level_id
       where o.workspace_id = p_workspace and o.bookable_as_whole and public.place_visible_to(null, o.id, null)
         and (select count(*) from public.seats s join public.desks d on d.id = s.desk_id
               where d.office_id = o.id and s.resource_kind = 'seat') >= p_party_size
         and not exists (
           select 1 from busy b
            where b.office_id = o.id or b.level_id = l.id
               or b.desk_id in (select d.id from public.desks d where d.office_id = o.id)
               or b.seat_id in (select s.id from public.seats s join public.desks d on d.id = s.desk_id
                                 where d.office_id = o.id)))
    else 0
  end;
$function$
