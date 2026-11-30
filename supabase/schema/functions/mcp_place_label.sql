-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_place_label(p_seat_id uuid, p_desk_id uuid, p_office_id uuid, p_level_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_seat public.seats;
  v_desk public.desks;
  v_office public.offices;
  v_level public.levels;
  v_n bigint;
  v_parts text[] := '{}';
begin
  if p_seat_id is not null then
    select * into v_seat from public.seats where id = p_seat_id;
  end if;
  select * into v_desk from public.desks where id = coalesce(v_seat.desk_id, p_desk_id);
  select * into v_office from public.offices where id = coalesce(v_desk.office_id, p_office_id);
  select * into v_level from public.levels where id = coalesce(v_office.level_id, p_level_id);
  if v_level.id is not null then v_parts := v_parts || btrim(v_level.name); end if;
  if v_office.id is not null then v_parts := v_parts || btrim(v_office.name); end if;
  if v_desk.id is not null then
    if btrim(v_desk.name) <> '' then
      v_parts := v_parts || btrim(v_desk.name);
    else
      select count(*) into v_n from public.desks d
       where d.office_id = v_desk.office_id and (d.y, d.x, d.id) <= (v_desk.y, v_desk.x, v_desk.id);
      v_parts := v_parts || ('Desk ' || v_n);
    end if;
  end if;
  if v_seat.id is not null then
    -- Never the seat's own name: it may name a person (#1645).
    select count(*) into v_n from public.seats s
     where s.desk_id = v_seat.desk_id and (s.y, s.x, s.id) <= (v_seat.y, v_seat.x, v_seat.id);
    v_parts := v_parts || ('Seat ' || case when v_n between 1 and 26 then chr(64 + v_n::int) else v_n::text end);
  end if;
  return nullif(array_to_string(v_parts, ' · '), '');
end;
$function$
