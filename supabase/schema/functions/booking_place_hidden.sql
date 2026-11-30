-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.booking_place_hidden(p_member uuid, p_seat uuid, p_desk uuid, p_office uuid, p_level uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_desk uuid;
  v_office uuid;
  v_level uuid;
begin
  v_desk := coalesce(p_desk, (select s.desk_id from public.seats s where s.id = p_seat));
  v_office := coalesce(p_office, (select d.office_id from public.desks d where d.id = v_desk));
  v_level := coalesce(p_level, (select o.level_id from public.offices o where o.id = v_office));
  if v_office is null and v_level is null then return false; end if;
  return not public.place_visible_to(p_member, v_office, case when v_office is null then v_level end);
end;
$function$
