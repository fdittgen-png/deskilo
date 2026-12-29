-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_place_problem(p_place uuid, p_server uuid, p_rooms uuid[])
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when p.id is null or p.server <> p_server then 'the copy was made for a place that is not on this server'
              when p.server <> public.installation_id() or p.address is distinct from public.instance_own_origin()
                then 'the place was made under another address: this is not the server it belongs to'
              when p.business_id <> all (p_rooms) then 'the place was made for another business'
              when p.started_at is not null then 'the place is used up: its business started'
              when p.handed_back_at is not null then 'the place is closed: its copy was handed back'
              when p.arrived_at is not null then 'another copy lies at this place' end
    from (select 1) one left join public.business_places p on p.id = p_place
$function$
