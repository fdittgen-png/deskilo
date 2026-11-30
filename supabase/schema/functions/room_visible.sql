-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.room_visible(p_office uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_kind text;
  v_rental public.room_rentals;
  v_me uuid;
begin
  select o.workspace_id, l.kind into v_ws, v_kind
    from public.offices o join public.levels l on l.id = o.level_id where o.id = p_office;
  if v_ws is null then return false; end if;
  select * into v_rental from public.room_rentals where office_id = p_office;
  if v_kind = 'own' and v_rental.id is null then return true; end if;
  if public.has_permission(v_ws, 'manageSites') then return true; end if;
  if v_rental.id is null or v_rental.status <> 'active' then return false; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = v_ws and m.user_id = auth.uid() and m.status = 'active';
  return v_me is not null and public.room_audience_has(v_rental.id, v_me);
end;
$function$
