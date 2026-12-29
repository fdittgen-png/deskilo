-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_arrive(p_place uuid, p_server uuid, p_rooms uuid[], p_move uuid, p_copy_print text, p_release_print text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_problem text;
begin
  perform 1 from public.business_places p where p.id = p_place for update;
  v_problem := public.business_move_place_problem(p_place, p_server, p_rooms);
  if v_problem is null then
    update public.business_places set move_id = p_move, copy_print = p_copy_print, release_print = p_release_print, arrived_at = now() where id = p_place;
  end if;
  return v_problem;
end
$function$
