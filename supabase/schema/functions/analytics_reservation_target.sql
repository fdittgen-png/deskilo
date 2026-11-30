-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.analytics_reservation_target()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- A detach (every target null) is not a new target: the last one stays.
  if num_nonnulls(new.seat_id, new.desk_id, new.office_id, new.level_id) = 1
     and (tg_op = 'INSERT'
          or (new.seat_id, new.desk_id, new.office_id, new.level_id)
             is distinct from (old.seat_id, old.desk_id, old.office_id, old.level_id)) then
    insert into public.reservation_target_history
      (workspace_id, reservation_id, seat_id, desk_id, office_id, level_id)
    values (new.workspace_id, new.id, new.seat_id, new.desk_id, new.office_id, new.level_id);
  end if;
  return null;
end
$function$
