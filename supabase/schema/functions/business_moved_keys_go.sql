-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_keys_go()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d record;
  v_lets text;
begin
  for d in select public.business_rest_rooms(x.business_id) as rooms from public.business_departures x
            where x.ended_at is null and public.business_moved_away(x.business_id)
              and x.released_at < now() - make_interval(days => (public.setting_value(null, 'instance.link_tell_after_days') #>> '{}')::integer)
  loop
    v_lets := public.business_moved_lets(d.rooms);
    update public.business_outbox set state = 'cancelled', settled_at = now(), lease_token = null, lease_until = null
     where workspace_id = any (d.rooms) and kind = 'link.moved' and state in ('pending', 'sending');
    perform public.remote_link_keys_go(array(select l.link_id from public.remote_business_links l where l.workspace_id = any (d.rooms)));
    perform set_config('deskilo.rest_lets', v_lets, true);
  end loop;
end
$function$
