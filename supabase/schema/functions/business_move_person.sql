-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_person(p_rooms uuid[], p_old uuid, OUT account uuid, OUT last_move uuid, OUT last_old uuid)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.moved_people;
begin
  last_old := p_old;
  -- as many steps as there are moves, at most: a line that leads back to itself ends there
  for i in 1 .. (select count(distinct m.id) from public.business_moves m where m.workspace_id = any (p_rooms)) loop
    select p.* into v from public.moved_people p
     where p.workspace_id = any (p_rooms) and p.old_user_id = last_old order by p.confirmed_at nulls last, p.move_id limit 1;
    exit when v.move_id is null;
    last_move := v.move_id;
    exit when v.new_user_id is null;
    if exists (select 1 from auth.users u where u.id = v.new_user_id) then
      account := v.new_user_id;
      return;
    end if;
    last_old := v.new_user_id;
  end loop;
end
$function$
