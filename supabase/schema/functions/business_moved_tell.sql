-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_tell(p_rooms uuid[], p_address text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_lets text := public.business_moved_lets(p_rooms);
begin
  perform public.business_outbox_put(l.link_id, 'link.moved', jsonb_build_object('address', p_address))
     from public.remote_business_links l
    where l.workspace_id = any (p_rooms) and l.active_at is not null and l.ended_at is null and l.out_secret_id is not null;
  perform set_config('deskilo.rest_lets', v_lets, true);
end
$function$
