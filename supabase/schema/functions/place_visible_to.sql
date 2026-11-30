-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_visible_to(p_member uuid, p_office uuid, p_level uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_kind text;
  v_rental public.room_rentals;
begin
  if p_office is not null then
    select o.workspace_id, l.kind into v_ws, v_kind
      from public.offices o join public.levels l on l.id = o.level_id where o.id = p_office;
    if v_ws is null then return true; end if;
    select * into v_rental from public.room_rentals where office_id = p_office;
    if v_kind = 'own' and v_rental.id is null then return true; end if;
    if public.has_permission(v_ws, 'manageSites') then return true; end if;
    return v_rental.id is not null and v_rental.status = 'active'
       and public.room_audience_has(v_rental.id, p_member);
  end if;
  select workspace_id, kind into v_ws, v_kind from public.levels where id = p_level;
  if v_ws is null or v_kind = 'own' then return true; end if;
  return public.has_permission(v_ws, 'manageSites')
      or exists (select 1 from public.offices o
                  where o.level_id = p_level and public.place_visible_to(p_member, o.id, null));
end;
$function$
