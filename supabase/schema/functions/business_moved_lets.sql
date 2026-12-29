-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_lets(p_rooms uuid[])
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_before text := coalesce(current_setting('deskilo.rest_lets', true), '');
begin
  perform set_config('deskilo.rest_lets', array_to_string(array(select r from unnest(p_rooms) r where public.business_moved_away(r)), ','), true);
  return v_before;
end
$function$
