-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.businesses_back()
 RETURNS TABLE(departure_id uuid, business_id uuid, name text, address text, at_rest boolean, gone boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select * from (
    select d.id as departure, w.id as business, w.name as named, d.to_address as lives,
           not exists (select 1 from unnest(public.business_rest_rooms(w.id)) x where not public.business_moved_away(x)) as at_rest, r.rows_gone_at is not null as gone
      from public.business_departures d join public.workspaces w on w.id = d.business_id left join public.business_old_records r on r.departure_id = d.id
     where d.released_at is not null and d.ended_at is null
       and (r.began_at is null or r.rows_gone_at is not null)
       and not exists (select 1 from public.businesses_at_rest a where a.workspace_id = w.id and a.reason = 'arrived')
       and not exists (select 1 from public.business_places p where p.business_id = w.id and p.arrived_at > d.released_at and p.handed_back_at is null)) b
   where b.gone or not b.at_rest or exists (select 1 from public.business_old_records r where r.departure_id = b.departure and r.back_at is not null)
$function$
