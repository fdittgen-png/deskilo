-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_release(p_pass text, p_business uuid, p_place uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.business_departures;
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  select * into v from public.business_departures d
   where d.business_id = p_business and d.place_id = p_place and d.ended_at is null and d.released_at is not null;
  if v.id is null then return public.business_move_no('not_released', 'this server has not let go of the business'); end if;
  return jsonb_build_object('release', v.release, 'business', v.business_id, 'name', v.business_name, 'address', v.to_address, 'released_at', v.released_at);
end
$function$
