-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_back_rest(p_departure uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_main uuid := (select b.business_id from public.businesses_back() b where b.departure_id = p_departure);
  v_rooms uuid[] := public.business_rest_rooms(v_main);
  v_asks timestamptz := public.business_old_records_after(now());
begin
  if v_main is null then return; end if;
  perform public.business_rest_lock(v_rooms);
  perform 1 from public.business_departures d where d.id = p_departure for update;
  insert into public.businesses_at_rest as x (workspace_id, reason) select w, 'moved_away' from unnest(v_rooms) w
  on conflict (workspace_id) do update set reason = 'moved_away' where x.reason <> 'moved_away';
  perform set_config('deskilo.at_rest', '', true);
  delete from public.business_old_records where departure_id = p_departure;
  insert into public.business_old_records (departure_id, asks_at, back_at) values (p_departure, v_asks, now());
  perform public.business_move_note('came_back', jsonb_build_object('business', v_main, 'departure', p_departure));
end
$function$
