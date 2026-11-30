-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.analytics_seat_reopen(p_seat_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  delete from public.seat_history
   where seat_id = p_seat_id and upper_inf(valid) and lower(valid) >= now();
  update public.seat_history
     set valid = tstzrange(lower(valid), now(), '[)')
   where seat_id = p_seat_id and upper_inf(valid);
  insert into public.seat_history (workspace_id, seat_id, desk_id, office_id,
                                   level_id, blocked_from, blocked_to, valid)
  select s.workspace_id, s.id, s.desk_id, d.office_id, o.level_id,
         s.blocked_from, s.blocked_to, tstzrange(now(), null, '[)')
    from public.seats s
    join public.desks d on d.id = s.desk_id
    join public.offices o on o.id = d.office_id
   where s.id = p_seat_id and s.resource_kind = 'seat';
end
$function$
