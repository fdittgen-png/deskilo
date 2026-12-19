-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.assert_place_free(p_seat_id uuid, p_desk_id uuid, p_office_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_except_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_desk_id uuid;
  v_office_id uuid;
  v_level_id uuid;
begin
  if p_seat_id is not null then
    perform public.assert_seat_not_blocked(p_seat_id, p_starts_at, p_ends_at);
    select s.desk_id into v_desk_id from public.seats s where s.id = p_seat_id;
    -- 0059: the seat's desk reserved as a whole blocks the seat
    if exists (
      select 1 from public.reservations r
       where r.desk_id = v_desk_id and r.id is distinct from p_except_id
         and r.status in ('reserved','checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
    ) then
      raise exception 'desk is reserved as a whole in that period' using errcode = 'DKK26',
        detail = '{"taken": "parent"}';
    end if;
    select d.office_id into v_office_id from public.desks d where d.id = v_desk_id;
  elsif p_desk_id is not null then
    if exists (
      select 1 from public.reservations r
      join public.seats s on s.id = r.seat_id
       where s.desk_id = p_desk_id and r.id is distinct from p_except_id
         and r.status in ('reserved','checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
    ) then
      raise exception 'a seat on this desk is already reserved in that period' using errcode = 'DKK26',
        detail = '{"taken": "child"}';
    end if;
    select d.office_id into v_office_id from public.desks d where d.id = p_desk_id;
  elsif p_office_id is not null then
    if exists (
      select 1 from public.reservations r
      join public.seats s on s.id = r.seat_id
      join public.desks d on d.id = s.desk_id
       where d.office_id = p_office_id and r.id is distinct from p_except_id
         and r.status in ('reserved','checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
    ) then
      raise exception 'a seat in this office is already reserved in that period' using errcode = 'DKK26',
        detail = '{"taken": "child"}';
    end if;
    -- 0059: a desk inside reserved as a whole blocks the office too
    if exists (
      select 1 from public.reservations r
      join public.desks d on d.id = r.desk_id
       where d.office_id = p_office_id and r.id is distinct from p_except_id
         and r.status in ('reserved','checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
    ) then
      raise exception 'a desk in this office is already reserved in that period' using errcode = 'DKK26',
        detail = '{"taken": "child"}';
    end if;
    v_office_id := p_office_id;
  else
    -- a level's booking (or none): level_has_conflict and the hierarchy guard answer it
    return;
  end if;
  if p_office_id is null and exists (
    select 1 from public.reservations r
     where r.office_id = v_office_id and r.id is distinct from p_except_id
       and r.status in ('reserved','checked_in')
       and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
  ) then
    raise exception 'office is reserved as a whole in that period' using errcode = 'DKK26',
        detail = '{"taken": "parent"}';
  end if;
  select o.level_id into v_level_id from public.offices o where o.id = v_office_id;
  if exists (
    select 1 from public.reservations r
     where r.level_id = v_level_id and r.id is distinct from p_except_id
       and r.status in ('reserved','checked_in')
       and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
  ) then
    raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26',
        detail = '{"taken": "parent"}';
  end if;
end;
$function$
