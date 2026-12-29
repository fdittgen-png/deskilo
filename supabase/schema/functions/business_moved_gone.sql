-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_gone(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('moved', true, 'gone', true, 'name', d.to_label, 'business', d.business_name, 'address', d.to_address, 'country', d.to_country,
                            'key', d.to_key, 'server', d.to_server, 'moved_at', d.released_at)
    from public.business_old_records r join public.business_departures d on d.id = r.departure_id
   where r.began_at is not null and p_workspace_id = any (r.rooms) order by r.began_at desc limit 1
$function$
