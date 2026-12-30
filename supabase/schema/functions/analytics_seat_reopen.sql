-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.analytics_seat_reopen(p_seat_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_business uuid := coalesce((select s.workspace_id from public.seats s where s.id = p_seat_id), (select h.workspace_id from public.seat_history h where h.seat_id = p_seat_id limit 1));
  v_now timestamptz := public.business_now(v_business);
  v_dated boolean := public.workspace_was_dated(v_business);
begin
  delete from public.seat_history
   where seat_id = p_seat_id and (upper_inf(valid) or v_dated) and lower(valid) >= v_now;
  update public.seat_history
     set valid = tstzrange(lower(valid), v_now, '[)')
   where seat_id = p_seat_id and (upper_inf(valid) or v_dated and upper(valid) > v_now);
  insert into public.seat_history (workspace_id, seat_id, desk_id, office_id,
                                   level_id, blocked_from, blocked_to, valid)
  select s.workspace_id, s.id, s.desk_id, d.office_id, o.level_id,
         s.blocked_from, s.blocked_to, tstzrange(v_now, null, '[)')
    from public.seats s
    join public.desks d on d.id = s.desk_id
    join public.offices o on o.id = d.office_id
   where s.id = p_seat_id and s.resource_kind = 'seat';
end
$function$
